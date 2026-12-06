defmodule Arclock.Race.Server do
  @moduledoc """
  Jediné místo, kde se mění stav závodu. Předává události `Arclock.Race.Core`,
  provádí efekty (displej, bzučák, ukládání, tiky) a rozesílá `view_state`
  na téma `"race"` v `Arclock.PubSub`.

  Tiky se plánují na absolutní monotónní čas (`Process.send_after/4` s `abs: true`),
  takže se zpoždění nekumuluje. Tik s jinou epochou (po `:cancel_ticks`) se zahodí.
  """
  use GenServer
  require Logger
  alias Arclock.HW.{Buzzer, Display}
  alias Arclock.Race.Core
  alias Arclock.Settings

  @topic "race"

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def topic, do: @topic

  def subscribe, do: Phoenix.PubSub.subscribe(Arclock.PubSub, @topic)

  @doc "Povel z UI. Oprávnění (role ovládající) ověřuje volající vrstva podle `pin_version`."
  def command(cmd), do: GenServer.call(__MODULE__, {:cmd, cmd})

  def view_state, do: GenServer.call(__MODULE__, :view_state)

  def settings, do: GenServer.call(__MODULE__, :settings)

  @doc "Obnoví výchozí PIN a uloží nastavení. Ostatní ovládající relace ztratí oprávnění."
  def reset_pin, do: GenServer.call(__MODULE__, :reset_pin)

  @impl true
  def init(_opts) do
    settings = Settings.load()
    Buzzer.configure(settings.tone_ms, settings.gap_ms)
    {core, effects} = Core.boot(Core.new())
    st = %{core: core, settings: settings, epoch: 0}
    {:ok, run_effects(st, effects)}
  end

  @impl true
  def handle_call({:cmd, cmd}, _from, st), do: {:reply, :ok, dispatch(st, {:cmd, cmd})}
  def handle_call(:view_state, _from, st), do: {:reply, Core.view_state(st.core), st}
  def handle_call(:settings, _from, st), do: {:reply, st.settings, st}

  def handle_call(:reset_pin, _from, st) do
    {:ok, settings} = Settings.reset_pin(st.settings)
    :ok = Settings.save(settings)
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:pin_version, settings.pin_version})
    {:reply, :ok, %{st | settings: settings}}
  end

  @impl true
  def handle_info({:tick, epoch, n}, %{epoch: epoch} = st),
    do: {:noreply, dispatch(st, {:tick, n})}

  def handle_info({:tick, _stale, _n}, st), do: {:noreply, st}

  defp dispatch(st, event) do
    {core, effects} = Core.handle(st.core, event, now())
    st = run_effects(%{st | core: core}, effects)
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:race, Core.view_state(core)})
    st
  end

  defp run_effects(st, effects), do: Enum.reduce(effects, st, &effect/2)

  defp effect({:display, text}, st), do: tap(st, fn _ -> Display.show(text) end)
  defp effect({:beep, n}, st), do: tap(st, fn _ -> Buzzer.play(n) end)
  defp effect(:display_test, st), do: tap(st, fn _ -> Display.test() end)
  defp effect(:cancel_ticks, st), do: %{st | epoch: st.epoch + 1}

  defp effect({:schedule_tick, at}, st) do
    Process.send_after(self(), {:tick, st.epoch, at}, at, abs: true)
    st
  end

  defp effect({:persist, snapshot}, st) do
    case Arclock.Persist.write("position", 1, snapshot) do
      :ok -> :ok
      err -> Logger.error("Uložení pozice selhalo: #{inspect(err)}")
    end

    st
  end

  defp now, do: System.monotonic_time(:millisecond)
end
