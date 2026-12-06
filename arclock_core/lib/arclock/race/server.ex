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

  @doc """
  Povel z UI. Oprávnění (role ovládající) ověřuje volající vrstva podle `pin_version`.
  Vrací `:ok`, případně odpověď jádra (např. `{:ok, id}` po uložení předvolby).
  """
  def command(cmd), do: GenServer.call(__MODULE__, {:cmd, cmd})

  @doc "Délka tónu a mezery bzučáku (100–2000 ms po 50). Platí hned a uloží se."
  def set_beep(tone_ms, gap_ms), do: GenServer.call(__MODULE__, {:set_beep, tone_ms, gap_ms})

  def view_state, do: GenServer.call(__MODULE__, :view_state)

  def settings, do: GenServer.call(__MODULE__, :settings)

  @doc "Obnoví výchozí PIN a uloží nastavení. Ostatní ovládající relace ztratí oprávnění."
  def reset_pin, do: GenServer.call(__MODULE__, :reset_pin)

  @impl true
  def init(_opts) do
    settings = Settings.load()
    Buzzer.configure(settings.tone_ms, settings.gap_ms)
    core = Core.restore(load(:presets), load(:position))
    {core, effects} = Core.boot(core)
    st = %{core: core, settings: settings, epoch: 0}
    {st, _reply} = run_effects(st, effects)
    {:ok, st}
  end

  @files %{position: "position", presets: "presets"}
  @schema 1

  defp load(what) do
    case Arclock.Persist.read(@files[what], @schema) do
      {:ok, data} ->
        data

      {:error, :enoent} ->
        nil

      {:error, reason} ->
        Logger.warning(
          "#{@files[what]}.etf nelze načíst (#{inspect(reason)}), použijí se výchozí hodnoty"
        )

        nil
    end
  end

  @impl true
  def handle_call({:cmd, cmd}, _from, st) do
    {st, reply} = dispatch(st, {:cmd, cmd})
    {:reply, reply, st}
  end

  def handle_call({:set_beep, tone, gap}, _from, st) do
    case Settings.put_beep(st.settings, tone, gap) do
      {:ok, settings} ->
        Buzzer.configure(tone, gap)
        :ok = Settings.save(settings)
        {:reply, :ok, %{st | settings: settings}}

      err ->
        {:reply, err, st}
    end
  end

  def handle_call(:view_state, _from, st), do: {:reply, Core.view_state(st.core), st}
  def handle_call(:settings, _from, st), do: {:reply, st.settings, st}

  def handle_call(:reset_pin, _from, st) do
    {:ok, settings} = Settings.reset_pin(st.settings)
    :ok = Settings.save(settings)
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:pin_version, settings.pin_version})
    {:reply, :ok, %{st | settings: settings}}
  end

  @impl true
  def handle_info({:tick, epoch, at}, %{epoch: epoch} = st) do
    {st, _reply} = dispatch(st, {:tick, at})
    {:noreply, st}
  end

  def handle_info({:tick, _stale, _n}, st), do: {:noreply, st}

  defp dispatch(st, event) do
    {core, effects} = Core.handle(st.core, event, now())
    {st, reply} = run_effects(%{st | core: core}, effects)
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:race, Core.view_state(core)})
    {st, reply}
  end

  defp run_effects(st, effects) do
    Enum.reduce(effects, {st, :ok}, fn
      {:reply, r}, {st, _} -> {st, r}
      fx, {st, r} -> {effect(fx, st), r}
    end)
  end

  defp effect({:display, text}, st), do: tap(st, fn _ -> Display.show(text) end)
  defp effect({:beep, n}, st), do: tap(st, fn _ -> Buzzer.play(n) end)
  defp effect(:display_test, st), do: tap(st, fn _ -> Display.test() end)
  defp effect(:cancel_ticks, st), do: %{st | epoch: st.epoch + 1}

  defp effect({:schedule_tick, at}, st) do
    Process.send_after(self(), {:tick, st.epoch, at}, at, abs: true)
    st
  end

  defp effect({:persist, what, data}, st) do
    case Arclock.Persist.write(@files[what], @schema, data) do
      :ok -> :ok
      err -> Logger.error("Uložení #{@files[what]}.etf selhalo: #{inspect(err)}")
    end

    st
  end

  defp now, do: System.monotonic_time(:millisecond)
end
