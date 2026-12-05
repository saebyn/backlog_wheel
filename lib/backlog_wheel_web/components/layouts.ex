defmodule BacklogWheelWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use BacklogWheelWeb, :html

  alias BacklogWheel.Communities

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :current_user, :map, default: nil, doc: "the signed-in streamer/admin user"
  attr :current_community, :map, default: nil, doc: "the scoped owner/admin community"

  attr :wide, :boolean, default: false, doc: "use the full viewport width for the content"

  attr :navigation, :boolean, default: true, doc: "show the application navigation"

  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign_new(assigns, :theme_style, fn -> theme_style(assigns.current_community) end)

    ~H"""
    <div id="app-theme" class="theme-scope" style={@theme_style}>
      <div class="atmospheric-shell" aria-hidden="true" />

      <header
        :if={@navigation}
        class="navbar sticky top-0 z-30 border-b border-base-content/10 bg-base-100/70 px-4 shadow-sm backdrop-blur-xl sm:px-6 lg:px-8"
      >
        <div class="flex-1">
          <.link
            navigate={if(@current_user, do: ~p"/dashboard", else: ~p"/")}
            class="flex-1 flex w-fit items-center gap-2"
          >
            <span class="wheel-ring flex size-10 items-center justify-center rounded-full p-[2px] shadow-sm">
              <span class="flex size-full items-center justify-center rounded-full bg-base-100 text-sm font-black text-primary">
                BW
              </span>
            </span>
            <span class="text-sm font-black tracking-tight">Backlog Wheel</span>
          </.link>
        </div>
        <div class="flex-none">
          <ul class="flex flex-column items-center gap-2 px-1">
            <li :if={@current_user}>
              <.link
                id="main-nav-dashboard"
                navigate={~p"/dashboard"}
                class="btn btn-ghost hover-lift"
              >
                Dashboard
              </.link>
            </li>
            <li :if={@current_user}>
              <.link id="main-nav-wheel" navigate={~p"/wheel"} class="btn btn-ghost hover-lift">
                Wheel
              </.link>
            </li>
            <li :if={@current_user}>
              <.link
                id="main-nav-quick-wheel"
                navigate={~p"/quick-wheel"}
                class="btn border-primary/20 bg-primary/10 text-primary shadow-sm transition hover:-translate-y-0.5 hover:border-primary/30 hover:bg-primary/15 hover:shadow-md"
              >
                <.icon name="hero-bolt" class="size-4" /> Quick Wheel
              </.link>
            </li>
            <li :if={@current_user}>
              <.link id="main-nav-games" navigate={~p"/games"} class="btn btn-ghost hover-lift">
                Games
              </.link>
            </li>
            <li :if={@current_user}>
              <.link id="main-nav-voting" navigate={~p"/voting"} class="btn btn-ghost hover-lift">
                Voting
              </.link>
            </li>
            <li :if={@current_user}>
              <.link id="main-nav-history" navigate={~p"/history"} class="btn btn-ghost hover-lift">
                History
              </.link>
            </li>
            <li :if={@current_user}>
              <.link
                id="main-nav-settings"
                navigate={~p"/settings"}
                class="btn btn-ghost hover-lift"
              >
                Settings
              </.link>
            </li>
            <li :if={@current_user && @current_user.site_admin}>
              <.link
                id="main-nav-site-admin"
                navigate={~p"/admin"}
                class="btn btn-ghost border-warning/20 text-warning hover-lift"
                title="Site Admin"
              >
                <.icon name="hero-shield-check" class="size-5" />
                <span class="sr-only sm:not-sr-only">Site Admin</span>
              </.link>
            </li>
            <li :if={@current_user}>
              <span id="current-user-role" class="badge badge-ghost capitalize">
                {@current_user.role}
              </span>
            </li>
            <li>
              <.theme_toggle />
            </li>
            <li :if={@current_user}>
              <.link
                id="main-nav-add-game"
                navigate={~p"/games/new"}
                class="btn btn-primary hover-lift"
              >
                Add Game
              </.link>
            </li>
            <li :if={@current_user}>
              <.link href={~p"/logout"} method="delete" class="btn btn-ghost hover-lift">
                Sign out
              </.link>
            </li>
            <li :if={!@current_user}>
              <.link navigate={~p"/login"} class="btn btn-primary hover-lift">Sign in</.link>
            </li>
          </ul>
        </div>
      </header>

      <main class={if(@wide, do: "px-4 py-6 sm:px-6 lg:px-8", else: "px-4 py-20 sm:px-6 lg:px-8")}>
        <div class={if(@wide, do: "mx-auto w-full space-y-4", else: "mx-auto max-w-5xl space-y-4")}>
          {render_slot(@inner_block)}
        </div>
      </main>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  defp theme_style(nil) do
    Communities.default_theme_style()
  end

  defp theme_style(community), do: Communities.theme_style(community)

  attr :active, :atom,
    required: true,
    values: [:general, :theme, :formats, :twitch],
    doc: "the active settings section"

  def settings_nav(assigns) do
    ~H"""
    <aside
      id="settings-nav"
      class="h-fit rounded-2xl border border-base-300 bg-base-100/85 p-3 shadow-sm backdrop-blur"
    >
      <p class="px-3 py-2 text-xs font-black uppercase tracking-[0.22em] text-base-content/50">
        Settings
      </p>
      <.link
        id="settings-nav-general"
        navigate={~p"/settings"}
        class={settings_nav_class(@active == :general)}
      >
        <.icon name="hero-cog-6-tooth" class="size-4" /> General
      </.link>
      <.link
        id="settings-nav-theme"
        navigate={~p"/settings/theme"}
        class={settings_nav_class(@active == :theme)}
      >
        <.icon name="hero-swatch" class="size-4" /> Theme
      </.link>
      <.link
        id="settings-nav-formats"
        navigate={~p"/settings/formats"}
        class={settings_nav_class(@active == :formats)}
      >
        <.icon name="hero-adjustments-horizontal" class="size-4" /> Wheel Formats
      </.link>
      <.link
        id="settings-nav-twitch"
        navigate={~p"/settings/twitch"}
        class={settings_nav_class(@active == :twitch)}
      >
        <.icon name="hero-signal" class="size-4" /> Twitch
      </.link>
    </aside>
    """
  end

  defp settings_nav_class(true) do
    "mt-1 flex items-center gap-2 rounded-xl bg-primary/10 px-3 py-2 text-sm font-bold text-primary"
  end

  defp settings_nav_class(false) do
    "mt-1 flex items-center gap-2 rounded-xl px-3 py-2 text-sm font-bold text-base-content/70 transition hover:bg-base-200 hover:text-base-content"
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
