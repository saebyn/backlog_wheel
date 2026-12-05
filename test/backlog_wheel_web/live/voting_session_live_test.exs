defmodule BacklogWheelWeb.VotingSessionLiveTest do
  use BacklogWheelWeb.ConnCase

  import Phoenix.LiveViewTest
  import BacklogWheel.BacklogFixtures
  import BacklogWheel.VotingFixtures

  alias BacklogWheel.Backlog
  alias BacklogWheel.Twitch
  alias BacklogWheel.Voting

  test "creates a voting session", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/voting")

    assert html =~ "Voting Sessions"
    assert has_element?(view, "#voting-page-jump-nav a[href='#voting-creation-section']")
    assert has_element?(view, "#voting-page-jump-nav a[href='#session-admin-section']")
    assert has_element?(view, "#voting-page-jump-nav a[href='#voting-games-section']")
    assert has_element?(view, "#voting-page-jump-nav a[href='#add-games-section']")
    assert has_element?(view, "#voting-creation-section")
    assert has_element?(view, "#empty-voting-sessions")

    assert view |> element("#create-voting-session") |> render_click()

    assert has_element?(view, "#session-admin-section")
    assert has_element?(view, "#voting-games-section")
    assert has_element?(view, "#add-games-section")
    assert has_element?(view, "#voting-session-detail")
    assert has_element?(view, "#selected-session-status", "Draft")
    assert has_element?(view, "#selected-session-pool-size", "0 games in this vote")
    assert has_element?(view, "#voting-session-state-label", "Draft")
    assert has_element?(view, "#voting-session-next-action-copy", "Add games to this vote.")
  end

  test "updates the URL when selecting a different voting session", %{conn: conn} do
    first_session = voting_session_fixture(%{title: "First Linked Session"})
    second_session = voting_session_fixture(%{title: "Second Linked Session"})

    {:ok, view, _html} = live(conn, ~p"/voting?#{[session_id: first_session.id]}")

    assert has_element?(view, "#selected-session-title", "First Linked Session")

    assert view
           |> element("#voting_sessions-#{second_session.id}")
           |> render_click()

    assert_patch(view, ~p"/voting?#{[session_id: second_session.id]}")
    assert has_element?(view, "#selected-session-title", "Second Linked Session")
  end

  test "creates a voting session from a Wheel Format", %{conn: conn} do
    fresh_game =
      game_fixture(%{
        title: "Unplayed Format Game",
        include_in_wheel: true,
        played_on_stream: false,
        external_id: "unplayed-format-game"
      })

    game_fixture(%{
      title: "Played Format Game",
      include_in_wheel: true,
      played_on_stream: true,
      external_id: "played-format-game"
    })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#create-session-from-format-form", "Wheel Format")

    fresh_format =
      Process.get(:test_community)
      |> Voting.list_wheel_formats()
      |> Enum.find(&(&1.name == "Fresh backlog"))

    view
    |> form("#create-session-from-format-form", wheel_format: %{wheel_format_id: fresh_format.id})
    |> render_change()

    assert has_element?(view, "#selected-wheel-format-preview", "Preview pool: 1 games")

    view
    |> form("#create-session-from-format-form", wheel_format: %{wheel_format_id: fresh_format.id})
    |> render_submit()

    assert has_element?(view, "#selected-session-title", "Fresh Backlog Vote")
    assert has_element?(view, "#selected-session-description")
    assert has_element?(view, "#voting-session-pool", fresh_game.title)
    refute has_element?(view, "#voting-session-pool", "Played Format Game")
    assert has_element?(view, "#selected-session-pool-size", "1 games in this vote")
  end

  test "updates Wheel Format preview for playtime filters", %{conn: conn} do
    community = Process.get(:test_community)

    game_fixture(%{
      title: "Unknown Playtime Game",
      external_id: "unknown-playtime-game",
      include_in_wheel: true,
      playtime_minutes: nil
    })

    game_fixture(%{
      title: "Short Preview Game",
      external_id: "short-preview-game",
      include_in_wheel: true,
      playtime_minutes: 45
    })

    game_fixture(%{
      title: "Long Preview Game",
      external_id: "long-preview-game",
      include_in_wheel: true,
      playtime_minutes: 120
    })

    format =
      wheel_format_fixture(%{
        community: community,
        name: "Under Hour Preview",
        candidate_rules: %{"include_in_wheel" => true, "max_playtime_minutes" => 59}
      })

    {:ok, view, _html} = live(conn, ~p"/voting?#{[wheel_format_id: format.id]}")

    assert has_element?(view, "#selected-wheel-format-preview", "Preview pool: 2 games")
  end

  test "preselects a Wheel Format from the URL", %{conn: conn} do
    format = wheel_format_fixture(%{name: "Dashboard Choice"})

    {:ok, view, _html} = live(conn, ~p"/voting?#{[wheel_format_id: format.id]}")

    assert has_element?(view, "#create-session-from-format-panel.wheel-format-attention")

    assert has_element?(
             view,
             "#create-session-from-format-form select option[selected][value='#{format.id}']",
             "Dashboard Choice"
           )
  end

  test "populates pool from wheel-eligible games", %{conn: conn} do
    wheel_game = game_fixture(%{title: "Wheel Candidate", include_in_wheel: true})

    excluded_game =
      game_fixture(%{
        title: "Excluded Candidate",
        include_in_wheel: false,
        external_id: "excluded-candidate"
      })

    voting_session_fixture()

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert view |> element("#populate-session-pool") |> render_click()

    assert has_element?(view, "#voting-session-pool", wheel_game.title)
    refute has_element?(view, "#voting-session-pool", excluded_game.title)
    assert has_element?(view, "#selected-session-pool-size", "1 games in this vote")
  end

  test "adds and removes games without changing wheel eligibility", %{conn: conn} do
    voting_session = voting_session_fixture()

    excluded_game =
      game_fixture(%{
        title: "Manual Pool Game",
        include_in_wheel: false,
        external_id: "manual-pool-game"
      })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#available-voting-games", excluded_game.title)
    assert view |> element("#add-session-game-#{excluded_game.id}") |> render_click()
    assert has_element?(view, "#voting-session-pool", excluded_game.title)

    voting_session = Voting.get_voting_session!(Process.get(:test_community), voting_session.id)

    [pool_item] = voting_session.voting_session_games

    assert view |> element("#remove-pool-game-#{pool_item.id}") |> render_click()
    refute has_element?(view, "#voting-session-pool", excluded_game.title)
    assert Backlog.get_game!(excluded_game.id).include_in_wheel == false
  end

  test "filters available games by title", %{conn: conn} do
    voting_session_fixture()
    alpha_game = game_fixture(%{title: "Alpha Adventure"})
    beta_game = game_fixture(%{title: "Beta Quest", external_id: "beta-quest"})

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#available-voting-games", alpha_game.title)
    assert has_element?(view, "#available-voting-games", beta_game.title)

    view
    |> form("#available-games-filter-form", available_games_filter: %{query: "alpha"})
    |> render_change()

    assert has_element?(view, "#available-voting-games", alpha_game.title)
    refute has_element?(view, "#available-voting-games", beta_game.title)
  end

  test "shows an empty message when available game filter has no matches", %{conn: conn} do
    voting_session_fixture()
    game_fixture(%{title: "Visible Game"})

    {:ok, view, _html} = live(conn, ~p"/voting")

    view
    |> form("#available-games-filter-form", available_games_filter: %{query: "missing"})
    |> render_change()

    assert has_element?(
             view,
             "#empty-available-voting-games",
             "No available games match this search."
           )
  end

  test "moves a voting session through user-facing lifecycle actions", %{conn: conn} do
    voting_session = voting_session_fixture()
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Lifecycle Game"}))

    voting_session_game_fixture(
      voting_session,
      game_fixture(%{title: "Lifecycle Game 2", external_id: "lifecycle-game-2"})
    )

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert view |> element("#set-session-open") |> render_click()
    assert has_element?(view, "#selected-session-status", "Open")
    assert has_element?(view, "#voting-session-state-label", "Open")
    assert has_element?(view, "#set-session-locked", "Freeze voting")

    assert view |> element("#set-session-locked") |> render_click()
    assert has_element?(view, "#selected-session-status", "Ready to Spin")
    assert has_element?(view, "#voting-session-state-label", "Ready to Spin")

    assert view |> element("#set-session-cancelled") |> render_click()
    assert has_element?(view, "#selected-session-status", "Cancelled")
    assert has_element?(view, "#voting-session-state-label", "Cancelled")

    assert view |> element("#set-session-draft") |> render_click()
    assert has_element?(view, "#selected-session-status", "Draft")
    assert has_element?(view, "#voting-session-state-label", "Draft")
  end

  test "shows draft next action for sessions with games", %{conn: conn} do
    voting_session = voting_session_fixture()
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Ready Draft"}))

    voting_session_game_fixture(
      voting_session,
      game_fixture(%{title: "Ready Draft 2", external_id: "ready-draft-2"})
    )

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#voting-session-state-label", "Draft")

    assert has_element?(
             view,
             "#voting-session-next-action-copy",
             "Open voting when the pool is ready."
           )

    assert has_element?(view, "#set-session-open", "Open voting")
  end

  test "blocks opening voting when the pool has only one game", %{conn: conn} do
    voting_session = voting_session_fixture()
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Lonely Pool Game"}))

    {:ok, view, _html} = live(conn, ~p"/voting")

    refute has_element?(view, "#set-session-open")

    assert has_element?(
             view,
             "#voting-session-blocking-issue",
             "Add at least 2 games before opening voting"
           )
  end

  test "allows opening voting with more than fifty games", %{conn: conn} do
    voting_session = voting_session_fixture()

    for index <- 1..51 do
      game =
        game_fixture(%{
          title: "Too Many Live Game #{index}",
          external_id: "too-many-live-game-#{index}"
        })

      voting_session_game_fixture(voting_session, game)
    end

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#set-session-open")
  end

  test "shows ready-to-spin next action", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "locked"})
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Ready Spin"}))

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#voting-session-state-label", "Ready to Spin")
    assert has_element?(view, "#voting-session-next-action-copy", "Spin the wheel.")
    assert has_element?(view, "#spin-selected-voting-session", "Spin these games")
    assert has_element?(view, "#set-session-draft", "Back to draft")
    refute has_element?(view, "#set-session-closed")
  end

  test "shows completed next action", %{conn: conn} do
    voting_session_fixture(%{status: "completed"})

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#voting-session-state-label", "Completed")

    assert has_element?(
             view,
             "#voting-session-next-action-copy",
             "View the recap or create another session."
           )

    assert has_element?(view, "#view-session-recap", "View recap")
    assert has_element?(view, "#set-session-draft", "Back to draft")

    assert has_element?(
             view,
             "#voting-session-secondary-actions",
             "previous votes will be cleared"
           )

    refute has_element?(view, "#set-session-cancelled")
  end

  test "shows cancelled next action", %{conn: conn} do
    voting_session_fixture(%{status: "cancelled"})

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#voting-session-state-label", "Cancelled")

    assert has_element?(
             view,
             "#voting-session-next-action-copy",
             "Create a new session when ready."
           )

    assert has_element?(view, "#create-next-voting-session", "Create new session")
    assert has_element?(view, "#set-session-draft", "Back to draft")
    refute has_element?(view, "#set-session-cancelled")
  end

  test "records local admin votes and shows final weight", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "open"})
    game = game_fixture(%{title: "Voteable Game"})
    pool_item = voting_session_game_fixture(voting_session, game, %{base_weight: 2})

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#pool-game-base-weight-#{pool_item.id}", "2")
    assert has_element?(view, "#voting-session-pool", "#1 · Voteable Game")
    assert has_element?(view, "#pool-game-channel-point-vote-total-#{pool_item.id}", "+0")
    assert has_element?(view, "#pool-game-final-weight-#{pool_item.id}", "2")
    refute has_element?(view, "#remove-pool-game-#{pool_item.id}")

    assert view |> element("#vote-pool-game-#{pool_item.id}") |> render_click()
    assert has_element?(view, "#pool-game-channel-point-vote-total-#{pool_item.id}", "+1")
    assert has_element?(view, "#pool-game-final-weight-#{pool_item.id}", "3")

    assert view |> element("#vote-pool-game-#{pool_item.id}") |> render_click()
    assert has_element?(view, "#pool-game-channel-point-vote-total-#{pool_item.id}", "+2")
    assert has_element?(view, "#pool-game-final-weight-#{pool_item.id}", "4")
  end

  test "shows Twitch connection and start prerequisites", %{conn: conn} do
    voting_session_fixture()

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#twitch-connection-status", "Twitch not connected")
    assert has_element?(view, "#manage-twitch", "Manage Twitch")
    refute has_element?(view, "#start-twitch-voting")
    refute has_element?(view, "#remove-twitch-rewards")

    assert has_element?(
             view,
             "#voting-session-next-action-copy",
             "Add games to this vote."
           )
  end

  test "shows empty pool prerequisite after Twitch is connected", %{conn: conn} do
    voting_session_fixture()

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#twitch-connection-status", "Twitch connected")
    assert has_element?(view, "#manage-twitch", "Manage Twitch")
    refute has_element?(view, "#start-twitch-voting")
    refute has_element?(view, "#remove-twitch-rewards")

    assert has_element?(
             view,
             "#voting-session-next-action-copy",
             "Add games to this vote."
           )
  end

  test "enables starting Twitch voting when connected with a non-empty pool", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "open"})
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Twitch Ready"}))

    voting_session_game_fixture(
      voting_session,
      game_fixture(%{title: "Twitch Ready 2", external_id: "twitch-ready-2"})
    )

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#twitch-connection-status", "Twitch connected")
    refute has_element?(view, "#start-twitch-voting[disabled]")
    refute has_element?(view, "#remove-twitch-rewards")
    refute has_element?(view, "#voting-session-blocking-issue")
  end

  test "allows starting Twitch voting with more than fifty games", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "open"})

    for index <- 1..51 do
      game =
        game_fixture(%{
          title: "Oversized Pool Game #{index}",
          external_id: "oversized-pool-game-#{index}"
        })

      voting_session_game_fixture(voting_session, game)
    end

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#start-twitch-voting")
    refute has_element?(view, "#voting-session-blocking-issue")
  end

  test "keeps start Twitch voting enabled for open sessions without rewards", %{conn: conn} do
    voting_session = voting_session_fixture()
    voting_session_game_fixture(voting_session, game_fixture(%{title: "Open But No Reward"}))

    voting_session_game_fixture(
      voting_session,
      game_fixture(%{title: "Open But No Reward 2", external_id: "open-but-no-reward-2"})
    )

    {:ok, _session} = Voting.update_voting_session_status(voting_session, "open")

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#selected-session-status", "Open")
    refute has_element?(view, "#start-twitch-voting[disabled]")
    assert has_element?(view, "#set-session-locked", "Freeze voting")
    assert has_element?(view, "#spin-selected-voting-session", "Spin now")
    refute has_element?(view, "#voting-session-blocking-issue")
  end

  test "enables removing Twitch rewards after rewards exist", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "open"})
    game = game_fixture(%{title: "Rewarded Game"})
    voting_session_game_fixture(voting_session, game)

    voting_session_game_fixture(
      voting_session,
      game_fixture(%{title: "Rewarded Game 2", external_id: "rewarded-game-2"})
    )

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    %BacklogWheel.Voting.TwitchVotingReward{voting_session_id: voting_session.id}
    |> BacklogWheel.Voting.TwitchVotingReward.changeset(%{
      reward_id: "reward-#{voting_session.id}",
      title: "Vote",
      cost: 100,
      status: "enabled"
    })
    |> BacklogWheel.Repo.insert!()

    {:ok, view, _html} = live(conn, ~p"/voting")

    refute has_element?(view, "#start-twitch-voting")
    refute has_element?(view, "#remove-twitch-rewards[disabled]")
    assert has_element?(view, "#set-session-locked", "Freeze voting")

    assert has_element?(
             view,
             "#voting-session-blocking-issue",
             "The Twitch voting reward is already active"
           )
  end

  test "shows failed Twitch reward cleanup as retryable", %{conn: conn} do
    voting_session = voting_session_fixture(%{status: "closed"})
    game = game_fixture(%{title: "Failed Cleanup Game"})
    voting_session_game_fixture(voting_session, game)

    {:ok, _credential} =
      Twitch.save_credential(Process.get(:test_community), %{
        access_token: "access-token",
        refresh_token: "refresh-token",
        scopes: "channel:manage:redemptions"
      })

    %BacklogWheel.Voting.TwitchVotingReward{voting_session_id: voting_session.id}
    |> BacklogWheel.Voting.TwitchVotingReward.changeset(%{
      reward_id: "reward-#{voting_session.id}",
      title: "Vote",
      cost: 100,
      status: "enabled",
      cleanup_error: ":disable_failed"
    })
    |> BacklogWheel.Repo.insert!()

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#failed-twitch-reward-deletions", "1 reward cleanup failed")
    assert has_element?(view, "#remove-twitch-rewards", "Retry reward cleanup")
    refute has_element?(view, "#remove-twitch-rewards[disabled]")

    assert has_element?(
             view,
             "#session-twitch-reward",
             "Reward cleanup failed: :disable_failed"
           )
  end

  test "opens the selected display separately and spins from Voting", %{conn: conn} do
    session = voting_session_fixture(%{status: "locked"})
    voting_session_game_fixture(session, game_fixture())
    other = voting_session_fixture()

    {:ok, view, _} = live(conn, ~p"/voting?session_id=#{other.id}")
    {:ok, observer, _} = live(conn, ~p"/voting?session_id=#{session.id}")

    assert has_element?(view, "#open-session-wheel[href='/wheel?voting_session_id=#{other.id}']")
    view |> element("#voting_sessions-#{session.id}") |> render_click()

    assert has_element?(
             view,
             "#open-session-wheel[target='_blank'][href='/wheel?voting_session_id=#{session.id}']"
           )

    view |> element("#spin-selected-voting-session") |> render_click()
    assert has_element?(view, "#selected-session-status", "Completed")
    assert has_element?(observer, "#selected-session-status", "Completed")
    refute has_element?(view, "#spin-selected-voting-session")
  end

  test "refreshes selected session weights from pubsub", %{conn: conn} do
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Externally Voted Game"})
    pool_item = voting_session_game_fixture(voting_session, game, %{base_weight: 2})

    {:ok, view, _html} = live(conn, ~p"/voting")

    assert has_element?(view, "#pool-game-final-weight-#{pool_item.id}", "2")

    channel_point_vote_fixture(pool_item, nil, %{strength: 5})

    assert has_element?(view, "#pool-game-channel-point-vote-total-#{pool_item.id}", "+5")
    assert has_element?(view, "#pool-game-final-weight-#{pool_item.id}", "7")
  end
end
