defmodule ArclockWeb.ClockLive do
  @moduledoc """
  Kostra hlavní obrazovky: zrcadlo displeje a servisní povely.
  Obrazovky z prototypu (Závod, Přestávka, Eliminace, Finále, Předvolby,
  Nastavení) přibudou v kroku 4 postupu implementace.
  """
  use ArclockWeb, :live_view
  alias Arclock.Race.Server

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Server.subscribe()
    {:ok, assign(socket, page_title: "Časomíra", view: Server.view_state())}
  end

  @impl true
  def handle_info({:race, view}, socket), do: {:noreply, assign(socket, view: view)}

  @impl true
  def handle_event("test_beep", %{"n" => n}, socket) do
    Server.command({:test_beep, String.to_integer(n)})
    {:noreply, socket}
  end

  def handle_event("test_display", _params, socket) do
    Server.command(:test_display)
    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <style>
      .mirror { font: 700 64px/1.2 monospace; background: #111; color: #ff3; text-align: center;
                border-radius: 10px; margin: 1rem 0; white-space: pre; }
    </style>
    <main style="font-family: system-ui, sans-serif; max-width: 420px; margin: 2rem auto; padding: 0 1rem">
      <h1 style="font-size: 1.4rem; font-weight: 700">Archery Clock gen3</h1>
      <div id="mirror" class="mirror" phx-no-format>{@view.display || "   "}</div>
      <p style="color: #666">Kostra projektu – plné rozhraní přijde podle prototypu.</p>
      <div style="display: flex; gap: .5rem; margin-top: 1rem">
        <button :for={n <- 1..3} class="btn" phx-click="test_beep" phx-value-n={n}>Pípnout {n}×</button>
        <button class="btn" phx-click="test_display">Test displeje</button>
      </div>
    </main>
    """
  end
end
