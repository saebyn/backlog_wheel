defmodule BacklogWheelWeb.WheelLive do
  use BacklogWheelWeb, :live_view

  alias BacklogWheel.Backlog
  alias BacklogWheel.Voting
  alias BacklogWheelWeb.VotingSessionLive.Spin

  @wheel_colors [
    "#f97316",
    "#7c3aed",
    "#06b6d4",
    "#f43f5e",
    "#22c55e",
    "#eab308",
    "#3b82f6",
    "#d946ef"
  ]

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :spin_hint, spin_hint(assigns))

    ~H"""
    <Layouts.app
      flash={@flash}
      current_user={@current_user}
      current_community={@current_community}
      wide
    >
      <section
        id="wheel-page"
        aria-label="Voting wheel"
        class="flex flex-col gap-3 lg:h-[calc(100dvh-7rem)] lg:min-h-80"
      >
        <div id="wheel-controls" class="flex items-center gap-3">
          <.button
            id="spin-wheel-button"
            type="button"
            phx-click="spin"
            phx-disable-with=""
            disabled={@spin_hint != nil}
            aria-describedby={@spin_hint && "wheel-spin-hint"}
            class="btn btn-primary btn-lg shrink-0 disabled:border-base-300 disabled:bg-base-200 disabled:text-base-content/75"
          >
            <.icon name="hero-play-solid" class="size-5" /> Spin wheel
          </.button>
          <p :if={@spin_hint} id="wheel-spin-hint" class="text-sm text-base-content/75">
            {@spin_hint}
          </p>
          <button
            id="wheel-audio-settings"
            type="button"
            commandfor="wheel-audio-dialog"
            command="show-modal"
            aria-label="Audio settings"
            aria-haspopup="dialog"
            title="Audio settings"
            class="btn btn-square btn-ghost ml-auto shrink-0"
          >
            <.icon name="hero-cog-6-tooth" class="size-5" />
          </button>
        </div>
        <div class="grid gap-4 lg:min-h-0 lg:flex-1 lg:grid-cols-[minmax(0,1fr)_22rem] lg:grid-rows-1">
          <div
            id="roulette-wheel-hook"
            phx-hook="RouletteWheel"
            data-voting-session-id={@selected_session && @selected_session.id}
            data-initial-rotation={@initial_rotation}
            class="relative flex min-w-0 items-center justify-center overflow-hidden rounded-[2rem] border border-base-300 bg-radial-[at_50%_50%] from-base-100 via-base-200 to-base-300 p-5 shadow-2xl lg:p-6 lg:[container-type:size]"
          >
            <div class="relative aspect-square w-full max-w-[78rem] rounded-full lg:w-[min(100cqw,100cqh)]">
              <div class="pointer-events-none absolute left-1/2 top-0 z-20 -translate-x-1/2 -translate-y-5">
                <div
                  data-wheel-pointer
                  class="h-0 w-0 border-x-[1.05rem] border-t-[3.25rem] border-x-transparent border-t-primary drop-shadow-[0_0.6rem_0.45rem_rgba(0,0,0,0.38)]"
                >
                </div>
              </div>

              <svg
                id="voting-wheel-rotor"
                data-wheel-rotor
                phx-mounted={JS.ignore_attributes("style")}
                viewBox="0 0 100 100"
                class="h-full w-full drop-shadow-2xl will-change-transform"
              >
                <defs>
                  <filter id="wheel-shadow" x="-20%" y="-20%" width="140%" height="140%">
                    <feDropShadow dx="0" dy="1" stdDeviation="1" flood-opacity="0.25" />
                  </filter>
                </defs>
                <g filter="url(#wheel-shadow)">
                  <%= for {candidate, index} <- Enum.with_index(@candidates) do %>
                    <path
                      d={wedge_path(candidate)}
                      fill={wheel_color(index)}
                      stroke="rgba(255,255,255,0.72)"
                      stroke-width="0.35"
                    />
                    <g transform={label_transform(candidate)} class="select-none">
                      <rect
                        x="33"
                        y="47.9"
                        width="8.4"
                        height="4.2"
                        rx="1.6"
                        fill="rgba(0,0,0,0.78)"
                        stroke="rgba(255,255,255,0.8)"
                        stroke-width="0.25"
                      />
                      <text
                        id={"wheel-option-number-#{candidate.pool_item.id}"}
                        x="37.2"
                        y="50"
                        fill="white"
                        font-size={label_size(@candidate_count)}
                        font-weight="900"
                        text-anchor="middle"
                        dominant-baseline="middle"
                        textLength={
                          if String.length(Integer.to_string(candidate.pool_item.option_number)) > 3,
                            do: "7",
                            else: nil
                        }
                        lengthAdjust="spacingAndGlyphs"
                      >
                        #{candidate.pool_item.option_number}
                      </text>
                      <text
                        id={"wheel-option-title-#{candidate.pool_item.id}"}
                        x="42.5"
                        y="50"
                        fill="white"
                        font-size={label_size(@candidate_count)}
                        font-weight="800"
                        text-anchor="start"
                        dominant-baseline="middle"
                        class="[paint-order:stroke] [stroke:rgba(0,0,0,0.55)] [stroke-width:0.45px]"
                      >
                        {truncate_title(candidate.title)}
                      </text>
                    </g>
                  <% end %>
                </g>
                <circle cx="50" cy="50" r="4" fill="#18181b" stroke="white" stroke-width="0.8" />
              </svg>
            </div>
          </div>

          <aside
            aria-label="Wheel items"
            class="flex min-w-0 flex-col self-start rounded-2xl border border-base-300 bg-base-100 px-3 shadow-sm lg:max-h-full"
          >
            <p :if={@candidates == []} id="wheel-empty" class="px-2 py-4 text-base-content/70">
              No items on this wheel.
            </p>
            <ol
              :if={@candidates != []}
              id="wheel-items"
              aria-label="Wheel items"
              tabindex="0"
              class="max-h-[50dvh] divide-y divide-base-content/10 overflow-y-auto py-1 focus-visible:outline-2 focus-visible:outline-primary lg:max-h-none"
            >
              <li
                :for={{candidate, index} <- Enum.with_index(@candidates)}
                :key={candidate.pool_item.id}
                id={"wheel-candidate-#{candidate.pool_item.id}"}
                value={candidate.pool_item.option_number}
                class={[
                  "flex items-baseline gap-3 px-2 py-2 font-semibold",
                  @winner && @winner.item_id == candidate.pool_item.id && "rounded-md bg-primary/15"
                ]}
              >
                <span
                  aria-hidden="true"
                  style={"background-color: #{wheel_color(index)}"}
                  class="size-2 shrink-0 self-center rounded-full"
                />
                <span class="shrink-0 tabular-nums text-base-content/75">
                  #{candidate.pool_item.option_number}
                </span>
                <span class="min-w-0 grow [overflow-wrap:anywhere]">{candidate.title}</span>
                <span
                  :if={@winner && @winner.item_id == candidate.pool_item.id}
                  id="wheel-winner"
                  phx-hook=".WheelWinner"
                  class="shrink-0 self-center"
                >
                  <.icon name="hero-trophy" class="size-5" />
                  <span class="sr-only">Winner</span>
                </span>
              </li>
            </ol>
          </aside>
        </div>

        <dialog
          id="wheel-audio-dialog"
          aria-labelledby="wheel-audio-title"
          phx-mounted={JS.ignore_attributes("open")}
          class="fixed inset-0 m-auto w-[min(22rem,90vw)] space-y-4 rounded-2xl border border-base-300 bg-base-100 p-5 text-base-content shadow-xl backdrop:bg-black/55"
        >
          <h1 id="wheel-audio-title" class="text-lg font-semibold">Audio settings</h1>
          <.wheel_volume id="wheel-volume" />
          <form method="dialog" class="text-right">
            <button id="close-wheel-audio" class="btn">Done</button>
          </form>
        </dialog>
        <dialog
          :if={@winner}
          id="wheel-winner-modal"
          phx-hook=".WinnerDialog"
          phx-mounted={JS.ignore_attributes("open")}
          aria-labelledby="wheel-winner-label wheel-winner-title"
          class="fixed inset-0 m-auto max-h-[90dvh] w-[min(36rem,90vw)] overflow-y-auto rounded-[2rem] border border-base-300 bg-base-100 p-6 text-center text-base-content shadow-2xl backdrop:bg-black/60 backdrop:backdrop-blur-md sm:p-8"
        >
          <div class="absolute inset-x-0 top-0 h-2 bg-gradient-to-r from-orange-500 via-fuchsia-500 to-cyan-400" />
          <p
            id="wheel-winner-label"
            class="text-sm font-black uppercase tracking-[0.35em] text-primary"
          >
            Winner
          </p>
          <div class="mx-auto mt-5 grid size-28 place-items-center overflow-hidden rounded-3xl border border-base-300 bg-base-200 shadow-lg">
            <img
              :if={@winner.image_url}
              src={@winner.image_url}
              alt=""
              class="size-full object-cover"
            />
            <.icon :if={!@winner.image_url} name="hero-trophy" class="size-14 text-primary" />
          </div>
          <h2
            id="wheel-winner-title"
            class="mt-5 text-balance text-4xl font-black tracking-tight [overflow-wrap:anywhere] sm:text-5xl"
          >
            {@winner.title}
          </h2>
          <.link
            id="winner-modal-recap-link"
            navigate={~p"/history/#{@winner.id}"}
            class="btn btn-primary mt-6"
          >
            View spin recap
          </.link>
          <form method="dialog">
            <button
              id="dismiss-winner-modal"
              aria-label="Dismiss winner"
              class="btn btn-circle btn-ghost absolute right-3 top-3"
              autofocus
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </form>
        </dialog>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".WinnerDialog">
          export default {
            mounted() { this.el.showModal() }
          }
        </script>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".WheelWinner">
          export default {
            mounted() {
              this.el.closest("li").scrollIntoView({block: "nearest", container: "nearest"})
            }
          }
        </script>
      </section>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    community = socket.assigns.current_community

    session = Voting.session_for_wheel(community, selected_session_id_from_params(params))

    if connected?(socket) && session, do: Voting.subscribe_to_voting_session(session)

    {:ok,
     socket
     |> assign(:page_title, "Wheel")
     |> assign(:selected_session, session)
     |> assign(:initial_rotation, initial_rotation(community, session))
     |> assign(:pending_spin, nil)
     |> assign(:winner, nil)
     |> refresh_candidates()}
  end

  @impl true
  def handle_event("spin", _params, socket) do
    if is_nil(spin_hint(socket.assigns)) do
      case Spin.start(socket.assigns.selected_session) do
        :ok ->
          {:noreply, socket}

        {:error, message} ->
          {:noreply, socket |> put_flash(:error, message) |> refresh_candidates()}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("spin_finished", %{"spinId" => id}, socket) do
    case socket.assigns.pending_spin do
      %{id: ^id} = spin ->
        {:noreply,
         assign(socket,
           pending_spin: nil,
           winner: spin,
           initial_rotation: normalize_degrees(360 - spin.landing_degrees)
         )}

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:voting_session_changed, _id}, socket) do
    socket = refresh_candidates(socket)

    if socket.assigns.selected_session.status == "completed",
      do: {:noreply, socket},
      else: {:noreply, assign(socket, :winner, nil)}
  end

  def handle_info({:voting_session_spin_started, payload}, socket) do
    item_id = payload["votingSessionGameId"]
    entry = Enum.find(payload["segments"], &(&1["voting_session_game_id"] == item_id))

    pending_spin = %{
      id: payload["spinId"],
      item_id: item_id,
      title: entry["title"],
      image_url: payload["winnerImageUrl"],
      landing_degrees: payload["landingDegrees"]
    }

    {:noreply,
     socket
     |> refresh_candidates()
     |> assign(winner: nil, pending_spin: pending_spin)
     |> push_event("roulette:spin", payload)}
  end

  defp spin_hint(%{pending_spin: spin}) when not is_nil(spin), do: "Wheel is spinning."
  defp spin_hint(%{selected_session: nil}), do: "Create a session on the Voting page to spin."

  defp spin_hint(%{selected_session: %{status: status}})
       when status not in ["draft", "open", "locked"],
       do: "This round has ended. Start a new round on the Voting page."

  defp spin_hint(%{candidate_count: 0}), do: "Add items on the Voting page to spin."
  defp spin_hint(_assigns), do: nil

  defp refresh_candidates(%{assigns: %{selected_session: nil}} = socket),
    do: assign(socket, candidates: [], candidate_count: 0)

  defp refresh_candidates(socket) do
    session =
      Voting.get_voting_session!(
        socket.assigns.current_community,
        socket.assigns.selected_session.id
      )

    candidates = session |> Voting.weighted_wheel_entries() |> with_wheel_geometry()

    assign(socket,
      selected_session: session,
      candidates: candidates,
      candidate_count: length(candidates)
    )
  end

  defp initial_rotation(_community, nil), do: 0

  defp initial_rotation(community, selected_session) do
    case Backlog.latest_voting_session_spin(community, selected_session.id) do
      %{snapshot: %{"landing_degrees" => landing_degrees}} when is_number(landing_degrees) ->
        normalize_degrees(360 - landing_degrees)

      _spin ->
        0
    end
  end

  defp normalize_degrees(degrees), do: degrees - Float.floor(degrees / 360) * 360

  defp selected_session_id_from_params(%{"voting_session_id" => id}) do
    case Integer.parse(id) do
      {id, ""} when id in 1..9_223_372_036_854_775_807 -> id
      _invalid -> nil
    end
  end

  defp selected_session_id_from_params(_params), do: nil

  defp with_wheel_geometry(candidates) do
    total_weight = total_weight(candidates)

    candidates
    |> Enum.reduce({[], 0}, fn candidate, {candidates, accumulated_weight} ->
      start_degrees = accumulated_weight / total_weight * 360
      end_degrees = (accumulated_weight + candidate.weight) / total_weight * 360

      candidate =
        candidate
        |> Map.put(:start_degrees, start_degrees)
        |> Map.put(:end_degrees, end_degrees)

      {[candidate | candidates], accumulated_weight + candidate.weight}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp total_weight(candidates), do: Enum.reduce(candidates, 0, &(&1.weight + &2))

  defp wedge_path(%{start_degrees: start_degrees, end_degrees: end_degrees}) do
    segment = end_degrees - start_degrees

    if segment == 360 do
      "M 50 2 A 48 48 0 1 1 50 98 A 48 48 0 1 1 50 2 Z"
    else
      start_angle = -90 + start_degrees
      end_angle = -90 + end_degrees
      {start_x, start_y} = polar_to_cartesian(50, 50, 48, start_angle)
      {end_x, end_y} = polar_to_cartesian(50, 50, 48, end_angle)
      large_arc = if segment > 180, do: 1, else: 0

      "M 50 50 L #{point(start_x)} #{point(start_y)} A 48 48 0 #{large_arc} 1 #{point(end_x)} #{point(end_y)} Z"
    end
  end

  defp polar_to_cartesian(center_x, center_y, radius, angle_degrees) do
    angle_radians = angle_degrees * :math.pi() / 180
    {center_x + radius * :math.cos(angle_radians), center_y + radius * :math.sin(angle_radians)}
  end

  defp point(value), do: :erlang.float_to_binary(value, decimals: 3)

  defp label_transform(candidate) do
    angle = winner_center_degrees(candidate)
    "rotate(#{point(angle)} 50 50) translate(0 -31) rotate(90 50 50)"
  end

  defp winner_center_degrees(nil), do: 0
  defp winner_center_degrees(candidate), do: (candidate.start_degrees + candidate.end_degrees) / 2

  defp label_size(count) when count <= 8, do: "3.2"
  defp label_size(count) when count <= 16, do: "2.4"
  defp label_size(_count), do: "1.8"

  defp wheel_color(index), do: Enum.at(@wheel_colors, rem(index, length(@wheel_colors)))

  defp truncate_title(title) when byte_size(title) <= 24, do: title
  defp truncate_title(title), do: String.slice(title, 0, 23) <> "..."
end
