defmodule BacklogWheelWeb.WheelLiveTest do
  use BacklogWheelWeb.ConnCase

  import Phoenix.LiveViewTest
  import BacklogWheel.BacklogFixtures
  import BacklogWheel.VotingFixtures

  alias BacklogWheel.Backlog
  alias BacklogWheel.Voting

  test "renders voting wheel with no sessions", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/wheel")

    assert has_element?(view, "#wheel-volume[phx-update='ignore']")
    assert has_element?(view, "#wheel-volume-slider[type='range'][min='0'][max='100']")

    assert has_element?(
             view,
             "aside > #wheel-weight-summary:first-child",
             "Create a voting session"
           )

    assert has_element?(view, "#spin-wheel-button[disabled]")
    assert has_element?(view, "#wheel-session-selector a[href='/voting']", "Manage voting")
    assert has_element?(view, "#spin-history", "No spins yet")
    refute has_element?(view, "#wheel-session-form")
  end

  test "renders weighted voting session candidates", %{conn: conn} do
    voting_session = voting_session_fixture()
    first_game = game_fixture(%{title: "Small Slice"})
    second_game = game_fixture(%{title: "Big Slice", external_id: "big-slice"})
    first_pool_item = voting_session_game_fixture(voting_session, first_game, %{base_weight: 1})
    second_pool_item = voting_session_game_fixture(voting_session, second_game, %{base_weight: 2})

    channel_point_vote_fixture(second_pool_item, nil, %{strength: 3})

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    assert has_element?(
             view,
             "#roulette-wheel-hook[data-voting-session-id='#{voting_session.id}']"
           )

    assert has_element?(view, "#roulette-wheel-hook[data-initial-rotation='0']")

    assert has_element?(view, "#wheel-show-breakdown[type='checkbox']:not([checked])")
    assert has_element?(view, "#wheel-weight-summary + #spin-wheel-button:not([disabled])")
    assert has_element?(view, "#spin-wheel-button ~ #wheel-session-selector select")
    assert has_element?(view, "#spin-wheel-button ~ details:not([open]) #wheel-volume")
    assert has_element?(view, "#spin-wheel-button ~ details:not([open]) #spin-history")

    assert has_element?(view, "#wheel-candidate-count", "2")
    assert has_element?(view, "#wheel-total-weight", "Total weight: 6")
    assert has_element?(view, "#wheel-candidate-#{first_pool_item.id} td:last-child", "1")
    assert has_element?(view, "#wheel-candidate-#{second_pool_item.id} td:last-child", "5")
    assert has_element?(view, "#wheel-option-number-#{first_pool_item.id}", "#1")
    assert has_element?(view, "#wheel-option-title-#{first_pool_item.id}", "Small Slice")
    assert has_element?(view, "#wheel-option-number-#{second_pool_item.id}", "#2")
    assert has_element?(view, "#wheel-option-title-#{second_pool_item.id}", "Big Slice")
    assert has_element?(view, "#wheel-candidate-option-#{first_pool_item.id}", "#1")
    assert has_element?(view, "#wheel-candidate-option-#{second_pool_item.id}", "#2")

    assert has_element?(
             view,
             "#wheel-candidate-#{second_pool_item.id} th",
             "Starting votes 2 + channel point votes 3"
           )

    {:ok, _} = Voting.remove_game_from_session(first_pool_item)
    refute has_element?(view, "#wheel-candidate-#{first_pool_item.id}")
    assert has_element?(view, "#wheel-candidate-option-#{second_pool_item.id}", "#2")
  end

  test "renders the complete bulk addition at the top of an empty session sidebar", %{
    conn: conn
  } do
    session = voting_session_fixture()
    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{session.id}")

    assert has_element?(view, "#wheel-weight-summary", "No eligible candidates")
    assert has_element?(view, "#spin-wheel-button[disabled]")

    games = for n <- 1..369, do: %{appid: n, name: "Game #{n}"}
    {:ok, %{imported: 369}} = Backlog.import_steam_games(Process.get(:test_community), games)
    {:ok, items} = Voting.populate_session_from_wheel_candidates(session)
    last_item = List.last(items)

    html = view |> render() |> LazyHTML.from_fragment()
    rows = LazyHTML.query(html, "aside > :first-child #wheel-weighted-candidates tbody > tr")
    assert Enum.count(rows) == 369
    assert LazyHTML.attribute(rows, "id") == Enum.map(items, &"wheel-candidate-#{&1.id}")

    assert has_element?(view, "#wheel-candidate-option-#{last_item.id}", "#369")
    refute has_element?(view, "#spin-wheel-button[disabled]")
  end

  test "spins a voting session, records, and reveals a selected game after animation", %{
    conn: conn
  } do
    community = Process.get(:test_community)
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Voting Wheel Game", include_in_wheel: false})
    voting_session_game_fixture(voting_session, game)

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    assert has_element?(view, "#wheel-candidate-count", "1")
    assert view |> element("#spin-wheel-button") |> render_click()

    voting_session_id = voting_session.id
    expected_game_id = game.id

    assert_push_event(view, "roulette:spin", %{
      "votingSessionId" => ^voting_session_id,
      "gameId" => ^expected_game_id,
      "landingDegrees" => landing_degrees,
      "durationMs" => 30_000,
      "fullTurns" => 12,
      "segments" => [%{"game_id" => game_id} = segment]
    })

    assert game_id == expected_game_id
    assert landing_degrees > 18.0
    assert landing_degrees < 342.0
    assert segment["start_degrees"] == 0.0
    assert segment["end_degrees"] == 360.0
    assert has_element?(view, "#wheel-spinning")
    refute has_element?(view, "#spin-history", game.title)

    [spin] = Backlog.list_recent_spins(community)
    assert spin.source == "voting_session"

    assert render_hook(view, "spin_finished", %{"spinId" => spin.id})

    assert has_element?(
             view,
             "#roulette-wheel-hook[data-initial-rotation='#{360 - landing_degrees}']"
           )

    assert has_element?(view, "#wheel-result", game.title)
    assert has_element?(view, "#wheel-winner-modal", game.title)
    assert has_element?(view, "#winner-modal-recap-link")
    assert has_element?(view, "#spin-history", game.title)

    assert view |> element("#dismiss-winner-modal") |> render_click()
    refute has_element?(view, "#wheel-winner-modal")
  end

  test "selects voting session from wheel page", %{conn: conn} do
    first_session = voting_session_fixture()
    first_game = game_fixture(%{title: "First Session Game"})
    voting_session_game_fixture(first_session, first_game)

    second_session = voting_session_fixture(%{title: "Stream picks"})
    second_game = game_fixture(%{title: "Second Session Game", external_id: "second-session"})
    voting_session_game_fixture(second_session, second_game)

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{first_session.id}")

    assert has_element?(view, "#wheel-weighted-candidates", first_game.title)
    refute has_element?(view, "#wheel-weighted-candidates", second_game.title)

    assert has_element?(view, "#wheel-session option[value='#{first_session.id}'][selected]")
    view |> form("#wheel-session-form", %{"id" => second_session.id}) |> render_change()

    assert has_element?(
             view,
             "#wheel-session option[value='#{second_session.id}'][selected]",
             "Stream picks ##{second_session.id} · draft · 1 game"
           )

    assert has_element?(view, "#wheel-weighted-candidates", second_game.title)
    refute has_element?(view, "#wheel-weighted-candidates", first_game.title)
  end

  test "broadcasts the same spin payload to multiple wheel windows", %{conn: conn} do
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Shared Spin Game"})
    voting_session_game_fixture(voting_session, game)

    {:ok, first_view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")
    {:ok, second_view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    assert first_view |> element("#spin-wheel-button") |> render_click()

    assert_push_event(first_view, "roulette:spin", first_payload)
    assert_push_event(second_view, "roulette:spin", second_payload)
    assert first_payload == second_payload
  end

  test "a vote update during a spin leaves the wheel rotation under client control", %{
    conn: conn
  } do
    voting_session = voting_session_fixture()
    first_game = game_fixture(%{title: "First wedge"})
    second_game = game_fixture(%{title: "Second wedge", external_id: "second-wedge"})
    pool_item = voting_session_game_fixture(voting_session, first_game, %{base_weight: 1})
    voting_session_game_fixture(voting_session, second_game, %{base_weight: 1})

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    view |> element("#spin-wheel-button") |> render_click()
    assert_push_event(view, "roulette:spin", %{})

    channel_point_vote_fixture(pool_item, nil, %{strength: 1})

    assert has_element?(view, "#wheel-total-weight", "Total weight: 3")
    assert has_element?(view, "#wheel-spinning")

    assert has_element?(
             view,
             "#voting-wheel-rotor g[transform^='rotate(120.000 50 50)'] > #wheel-option-title-#{pool_item.id}"
           )

    assert has_element?(
             view,
             ~s(#voting-wheel-rotor[phx-mounted*='"ignore_attrs"'][phx-mounted*='"style"'])
           )
  end

  test "refreshes selected voting session weights from pubsub", %{conn: conn} do
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Live Vote Game"})
    pool_item = voting_session_game_fixture(voting_session, game, %{base_weight: 1})

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    assert has_element?(view, "#wheel-candidate-#{pool_item.id} td:last-child", "1")

    channel_point_vote_fixture(pool_item, nil, %{strength: 3})

    assert has_element?(view, "#wheel-candidate-#{pool_item.id} td:last-child", "4")

    assert has_element?(
             view,
             "#wheel-candidate-#{pool_item.id} th",
             "Starting votes 1 + channel point votes 3"
           )

    assert has_element?(view, "#wheel-total-weight", "Total weight: 4")
  end
end
