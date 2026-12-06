defmodule BacklogWheelWeb.WheelLiveTest do
  use BacklogWheelWeb.ConnCase

  import Phoenix.LiveViewTest
  import BacklogWheel.BacklogFixtures
  import BacklogWheel.VotingFixtures

  alias BacklogWheel.Backlog
  alias BacklogWheel.Voting

  test "renders voting wheel with no sessions", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/wheel")

    assert has_element?(view, "#wheel-empty")
    assert has_element?(view, "#wheel-controls #spin-wheel-button[disabled]", "Spin wheel")
    assert has_element?(view, "#wheel-spin-hint", "Create a session")

    assert has_element?(
             view,
             "#wheel-audio-settings[commandfor='wheel-audio-dialog'][command='show-modal']"
           )

    assert has_element?(
             view,
             "dialog:not([open]) #wheel-volume-slider[type='range'][min='0'][max='100']"
           )

    assert has_element?(view, "dialog form[method='dialog'] #close-wheel-audio")
    assert has_element?(view, "nav #main-nav-wheel[href='/wheel']")
    assert has_element?(view, "nav #main-nav-voting[href='/voting']")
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

    assert has_element?(view, "#wheel-items li[value='1']", "#1 Small Slice")
    assert has_element?(view, "#wheel-items li[value='2']", "#2 Big Slice")

    assert has_element?(
             view,
             "#voting-wheel-rotor g[transform^='rotate(30.000 '] #wheel-option-title-#{first_pool_item.id}"
           )

    assert has_element?(view, "#wheel-option-number-#{second_pool_item.id}", "#2")
    refute has_element?(view, "#wheel-page aside :is(button, input, a, select, details, table)")
    assert has_element?(view, "#wheel-controls #spin-wheel-button:enabled", "Spin wheel")
    refute has_element?(view, "#roulette-wheel-hook #spin-wheel-button")
    refute has_element?(view, "#wheel-spin-hint")
    refute has_element?(view, "#spin-history, #wheel-total-weight")

    {:ok, _} = Voting.remove_game_from_session(first_pool_item)
    refute has_element?(view, "#wheel-candidate-#{first_pool_item.id}")
    assert has_element?(view, "#wheel-items li:only-child[value='2']", "#2 Big Slice")
  end

  test "a display URL selects only a session in its own community", %{conn: conn} do
    community = Process.get(:test_community)
    first = voting_session_fixture()
    latest = voting_session_fixture()
    foreign = voting_session_fixture(%{community: community_fixture()})
    Process.put(:test_community, community)

    for {path, expected} <- [
          {~p"/wheel?voting_session_id=#{first.id}", first},
          {~p"/wheel?voting_session_id=#{foreign.id}", latest},
          {~p"/wheel", latest}
        ] do
      {:ok, view, _} = live(conn, path)
      assert has_element?(view, "#roulette-wheel-hook[data-voting-session-id='#{expected.id}']")
    end
  end

  test "renders the complete bulk addition at the top of an empty session sidebar", %{
    conn: conn
  } do
    session = voting_session_fixture()
    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{session.id}")

    assert has_element?(view, "#wheel-empty")
    assert has_element?(view, "#spin-wheel-button[disabled]")
    assert has_element?(view, "#wheel-spin-hint", "Add items")

    games = for n <- 1..369, do: %{appid: n, name: "Game #{n}"}
    {:ok, %{imported: 369}} = Backlog.import_steam_games(Process.get(:test_community), games)
    {:ok, items} = Voting.populate_session_from_wheel_candidates(session)
    last_item = List.last(items)

    html = view |> render() |> LazyHTML.from_fragment()
    rows = LazyHTML.query(html, "aside #wheel-items > li")
    assert Enum.count(rows) == 369
    assert LazyHTML.attribute(rows, "id") == Enum.map(items, &"wheel-candidate-#{&1.id}")

    assert has_element?(view, "#wheel-candidate-#{last_item.id}[value='369']", "#369")
    assert has_element?(view, "#spin-wheel-button:enabled")
  end

  test "spins a voting session, records, and reveals a selected game after animation", %{
    conn: conn
  } do
    community = Process.get(:test_community)
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Voting Wheel Game", include_in_wheel: false})
    item = voting_session_game_fixture(voting_session, game)

    {:ok, view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    {:ok, operator, _} = live(conn, ~p"/voting?session_id=#{voting_session.id}")
    operator |> element("#spin-selected-voting-session") |> render_click()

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
    refute has_element?(view, "#wheel-winner")
    refute has_element?(view, "#wheel-winner-modal")

    [spin] = Backlog.list_recent_spins(community)
    assert spin.source == "voting_session"

    render_hook(view, "spin_finished", %{"spinId" => -1})
    refute has_element?(view, "#wheel-winner")
    refute has_element?(view, "#wheel-winner-modal")
    render_hook(view, "spin_finished", %{"spinId" => spin.id})

    assert has_element?(
             view,
             "#roulette-wheel-hook[data-initial-rotation='#{360 - landing_degrees}']"
           )

    assert has_element?(view, "#wheel-candidate-#{item.id} #wheel-winner")
    assert has_element?(view, "dialog#wheel-winner-modal #wheel-winner-title", game.title)
    assert has_element?(view, "#wheel-winner-modal img[src='#{game.image_url}']")
    assert has_element?(view, "#wheel-winner-modal form[method='dialog'] #dismiss-winner-modal")
    assert has_element?(view, "#winner-modal-recap-link[href='/history/#{spin.id}']")
    assert has_element?(operator, "#view-session-recap[href='/history']")
  end

  test "spinning from the wheel starts one spin across its displays and updates Voting", %{
    conn: conn
  } do
    voting_session = voting_session_fixture()
    game = game_fixture(%{title: "Shared Spin Game", image_url: nil})
    voting_session_game_fixture(voting_session, game)

    {:ok, first_view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")
    {:ok, second_view, _html} = live(conn, ~p"/wheel?voting_session_id=#{voting_session.id}")

    other_session = voting_session_fixture()
    {:ok, other_view, _} = live(conn, ~p"/wheel?voting_session_id=#{other_session.id}")
    {:ok, operator, _} = live(conn, ~p"/voting?session_id=#{voting_session.id}")
    first_view |> element("#spin-wheel-button") |> render_click()

    assert_push_event(first_view, "roulette:spin", first_payload)
    assert_push_event(second_view, "roulette:spin", second_payload)
    assert first_payload == second_payload
    refute_push_event(other_view, "roulette:spin", _)
    assert has_element?(operator, "#view-session-recap")
    assert has_element?(first_view, "#spin-wheel-button[disabled]")
    assert has_element?(second_view, "#spin-wheel-button[disabled]")
    assert has_element?(first_view, "#wheel-spin-hint", "Wheel is spinning")

    render_click(second_view, "spin")
    [spin] = Backlog.list_recent_spins(Process.get(:test_community))
    assert spin.id == first_payload["spinId"]
    render_hook(first_view, "spin_finished", %{"spinId" => spin.id})
    assert has_element?(first_view, "#wheel-winner-modal .hero-trophy")
    refute has_element?(second_view, "#wheel-winner-modal")
    assert has_element?(first_view, "#spin-wheel-button[disabled]")
    assert has_element?(first_view, "#wheel-spin-hint", "This round has ended")

    {:ok, _} = Voting.update_voting_session_status(voting_session, "draft")
    assert has_element?(first_view, "#spin-wheel-button:enabled")
    refute has_element?(first_view, "#wheel-winner-modal")
    assert has_element?(second_view, "#spin-wheel-button[disabled]")
    render_hook(second_view, "spin_finished", %{"spinId" => spin.id})
    assert has_element?(second_view, "#spin-wheel-button:enabled")
    assert has_element?(second_view, "#wheel-winner-modal #wheel-winner-title", game.title)
  end

  test "announces the recorded winner even if the pool item is removed during the animation", %{
    conn: conn
  } do
    session = voting_session_fixture()
    game = game_fixture(%{title: "Original winner"})
    item = voting_session_game_fixture(session, game)
    {:ok, view, _} = live(conn, ~p"/wheel?voting_session_id=#{session.id}")

    view |> element("#spin-wheel-button") |> render_click()
    assert_push_event(view, "roulette:spin", %{"spinId" => spin_id})
    {:ok, _} = Voting.remove_game_from_session(item)
    assert has_element?(view, "#wheel-empty")
    refute has_element?(view, "#wheel-winner-modal")

    render_hook(view, "spin_finished", %{"spinId" => spin_id})
    assert has_element?(view, "#wheel-winner-modal #wheel-winner-title", game.title)
    assert has_element?(view, "#winner-modal-recap-link[href='/history/#{spin_id}']")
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

    {:ok, operator, _} = live(conn, ~p"/voting?session_id=#{voting_session.id}")
    operator |> element("#spin-selected-voting-session") |> render_click()
    assert_push_event(view, "roulette:spin", %{})

    channel_point_vote_fixture(pool_item, nil, %{strength: 1})

    refute has_element?(view, "#wheel-winner")

    assert has_element?(
             view,
             "#voting-wheel-rotor g[transform^='rotate(120.000 50 50)'] > #wheel-option-title-#{pool_item.id}"
           )

    assert has_element?(
             view,
             ~s(#voting-wheel-rotor[phx-mounted*='"ignore_attrs"'][phx-mounted*='"style"'])
           )
  end
end
