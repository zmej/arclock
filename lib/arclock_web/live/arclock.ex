defmodule ArclockWeb.Arclock do

  use Phoenix.LiveView

  require Logger

  alias Arclock.Display

  @wa_seconds 30
  @cls_seconds 40
  @seconds_individual 40
  @seconds_team 20

  def mount(_params, _session, socket) do
    {:ok, assign(socket, %{
      shift: "--",
      timer: "---",
      arows: 0,
      seconds: 0
    })}
  end

  def handle_event("set_ab_shift", _, socket) do
    {:noreply, update(socket, :shift, &set_ab_shift/1)}
  end

  def handle_event("set_cd_shift", _, socket) do
    {:noreply, update(socket, :shift, &set_cd_shift/1)}
  end

  def handle_event("set_no_shift", _, socket) do
    {:noreply, update(socket, :shift, &set_no_shift/1)}
  end

  def handle_event("start", _, socket) do
    {:noreply, start(socket)}
  end

  def handle_event("stop", _, socket) do
    {:noreply, stop(socket)}
  end

  def handle_event("set_timer_individual_shootoff", _, socket) do
    seconds = socket.assigns.seconds
    {:noreply, update(socket, :timer, fn _ -> seconds end)}
  end

  def handle_event("set_timer_mix_team_shootoff", _, socket) do
    {:noreply, update(socket, :timer, fn _ -> @seconds_team * 2 end)}
  end

  def handle_event("set_timer_team_shootoff", _, socket) do
    {:noreply, update(socket, :timer, fn _ -> @seconds_team * 3 end)}
  end

  def handle_event("set_timer_mix_team", _, socket) do
    {:noreply, update(socket, :timer, fn _ -> @seconds_team * 4 end)}
  end

  def handle_event("set_timer_individual_3_arrows", _, socket) do
    seconds = socket.assigns.seconds
    {:noreply, update(socket, :timer, fn _ -> seconds * 3 end)}
  end

  def handle_event("set_timer_individual_6_arrows", _, socket) do
    seconds = socket.assigns.seconds
    {:noreply, update(socket, :timer, fn _ -> seconds * 6 end)}
  end

  def handle_event("set_timer_team", _, socket) do
    {:noreply, update(socket, :timer, fn _ -> @seconds_team * 6 end)}
  end

  def handle_event("set_wa", _, socket) do
    {:noreply, update(socket, :seconds, fn _ -> @wa_seconds end)}
  end

  def handle_event("set_cls", _, socket) do
    {:noreply, update(socket, :seconds, fn _ -> @cls_seconds end)}
  end

  def render(assigns) do
    ~L"""
    <div>
      <div><h1>ŘADA: <%= @shift %></h1></div>
      <div><h1>DÉLKA SADY: <%= @timer %> sekund</h1></div>

      <div>
         <h2>Nastavení řady</h2>
         <button phx-click="set_ab_shift">Ab</button>
         <button phx-click="set_cd_shift">Cd</button>
         <button phx-click="set_no_shift">--</button>
      </div>

      <div>
        <h2>Ovládání časomíry</h2>
        <button phx-click="start">Start</button>
        <button phx-click="stop">Stop</button>
      </div>

      <div>
        <h2>Délka sady</h2>
        <h3>Jednotlivci</h3>
        <button phx-click="set_timer_individual_3_arrows">Sada 3 šípy</button>
        <button phx-click="set_timer_individual_6_arrows">Sada 6 šípů</button>
        <button phx-click="set_timer_individual_shootoff">Rozstřel 1 šíp</button>
      </div>

      <div>
        <h3>Týmy</h3>
        <button phx-click="set_timer_team">Sada 6 šípů</button>
        <button phx-click="set_timer_team_shootoff">Rozstřel 3 šípy</button>
      </div>

      <div>
        <h3>Mix týmy</h3>
        <button phx-click="set_timer_mix_team">Sada 4 šípy</button>
        <button phx-click="set_timer_mix_team_shootoff">Rozstřel 2 šípy</button>
      </div>

      <div>
        <h3>Čas na šíp v kvalifikaci</h3>
        <button phx-click="set_wa">30 sekund (WA)</button>
        <button phx-click="set_cls">40 sekund (ČLS)</button>
      </div>
    </div>
    """
  end

  defp set_ab_shift(_value) do
    Display.set_ab_shift()
    "AB"
  end
    
  defp set_cd_shift(_value) do
    Display.set_cd_shift()
    "CD"
  end

  defp set_no_shift(_value) do
    Display.set_no_shift()
    "--"
  end

  defp start(socket) do
    time = socket.assigns.timer

    if is_integer(time) do
      Display.start_countdown(time)
    else
      Logger.warning("Timer value #{time} is not an integer")
    end
 
    socket
  end

  defp stop(socket) do
    Display.stop_countdown()
    socket
  end
end
