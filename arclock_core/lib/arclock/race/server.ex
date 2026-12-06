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

  @doc "Volba Wi-Fi (`:auto` / `:builtin`). Uloží se a rozešle jako `{:wifi_mode, mode}`."
  def set_wifi_mode(mode), do: GenServer.call(__MODULE__, {:set_wifi_mode, mode})

  @doc """
  Ztlumí / zapne bzučák. Záměrně se **neukládá**: po restartu je bzučák vždy
  zapnutý, aby závod nezačal potichu. Rozešle `{:buzzer_muted, bool}`.
  """
  def set_buzzer_muted(muted) when is_boolean(muted),
    do: GenServer.call(__MODULE__, {:set_buzzer_muted, muted})

  def buzzer_muted?, do: GenServer.call(__MODULE__, :buzzer_muted)

  def view_state, do: GenServer.call(__MODULE__, :view_state)

  def settings, do: GenServer.call(__MODULE__, :settings)

  @pin_max_fails 5
  @pin_lock_ms 30_000

  @doc """
  Ověří PIN. Po #{@pin_max_fails} chybných pokusech se zadávání na 30 s zablokuje pro celou
  časomíru. Vrací `{:ok, pin_version}`, `{:error, :wrong}` nebo `{:error, {:locked, ms}}`.
  Hash se počítá v procesu volajícího, odpočet tím není zdržen.
  """
  def verify_pin(pin) do
    case GenServer.call(__MODULE__, :pin_check_data) do
      {:locked, ms} ->
        {:error, {:locked, ms}}

      {:ok, settings} ->
        ok = Settings.check_pin(settings, pin)
        GenServer.call(__MODULE__, {:pin_attempt, ok, settings.pin_version})
    end
  end

  @doc "Zbývající doba blokace zadávání PINu v ms (0 = neblokováno)."
  def pin_locked_ms do
    case GenServer.call(__MODULE__, :pin_check_data) do
      {:locked, ms} -> ms
      {:ok, _} -> 0
    end
  end

  @doc """
  Nastaví nový PIN, uloží ho a zvýší `pin_version`. Ostatní ovládající relace
  dostanou `{:pin_version, v}` a přepnou se na sledující. Vrací `{:ok, pin_version}`.
  """
  def change_pin(pin) do
    with {:ok, salt, hash} <- Settings.hash_new_pin(pin) do
      GenServer.call(__MODULE__, {:store_pin, salt, hash})
    end
  end

  def pin_version, do: settings().pin_version

  @doc "Obnoví výchozí PIN a uloží nastavení. Ostatní ovládající relace ztratí oprávnění."
  def reset_pin, do: GenServer.call(__MODULE__, :reset_pin)

  @impl true
  def init(_opts) do
    # Persist dekóduje s :safe – přijme jen atomy, které už existují. Definují je
    # moduly jádra; při vývoji (líné načítání modulů) by se jinak uložená pozice
    # zahodila jako poškozená.
    Enum.each([Core, Arclock.Presets, Settings], &Code.ensure_loaded!/1)
    settings = Settings.load()
    Buzzer.configure(settings.tone_ms, settings.gap_ms)
    core = Core.restore(load(:presets), load(:position))
    {core, effects} = Core.boot(core)
    # Bzučák po startu vždy zapnutý (ztlumení se neukládá).
    Buzzer.mute(false)

    st = %{
      core: core,
      settings: settings,
      epoch: 0,
      pin_fails: 0,
      pin_lock_until: nil,
      buzzer_muted: false
    }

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
        {:reply, :ok, store_settings(st, settings, :beep)}

      err ->
        {:reply, err, st}
    end
  end

  def handle_call({:set_wifi_mode, mode}, _from, st) do
    case Settings.put_wifi_mode(st.settings, mode) do
      {:ok, settings} -> {:reply, :ok, store_settings(st, settings, :wifi)}
      err -> {:reply, err, st}
    end
  end

  def handle_call({:set_buzzer_muted, muted}, _from, st) do
    Buzzer.mute(muted)
    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:buzzer_muted, muted})
    {:reply, :ok, %{st | buzzer_muted: muted}}
  end

  def handle_call(:buzzer_muted, _from, st), do: {:reply, st.buzzer_muted, st}

  def handle_call(:view_state, _from, st), do: {:reply, Core.view_state(st.core), st}
  def handle_call(:settings, _from, st), do: {:reply, st.settings, st}

  def handle_call(:reset_pin, _from, st) do
    {:ok, settings} = Settings.reset_pin(st.settings)
    {:reply, :ok, store_settings(st, settings, :pin)}
  end

  def handle_call(:pin_check_data, _from, st) do
    now = now()

    if st.pin_lock_until && now < st.pin_lock_until,
      do: {:reply, {:locked, st.pin_lock_until - now}, st},
      else: {:reply, {:ok, st.settings}, %{st | pin_lock_until: nil}}
  end

  # Výsledek ověření PINu; verze chrání před změnou PINu mezi ověřením a zápisem.
  def handle_call(
        {:pin_attempt, true, version},
        _from,
        %{settings: %{pin_version: version}} = st
      ),
      do: {:reply, {:ok, version}, %{st | pin_fails: 0}}

  def handle_call({:pin_attempt, _ok, _version}, _from, st) do
    fails = st.pin_fails + 1

    if fails >= @pin_max_fails,
      do:
        {:reply, {:error, {:locked, @pin_lock_ms}},
         %{st | pin_fails: 0, pin_lock_until: now() + @pin_lock_ms}},
      else: {:reply, {:error, :wrong}, %{st | pin_fails: fails}}
  end

  def handle_call({:store_pin, salt, hash}, _from, st) do
    s = st.settings
    settings = %{s | pin_salt: salt, pin_hash: hash, pin_version: s.pin_version + 1}
    {:reply, {:ok, settings.pin_version}, store_settings(st, settings, :pin)}
  end

  @impl true
  def handle_info({:tick, epoch, at}, %{epoch: epoch} = st) do
    {st, _reply} = dispatch(st, {:tick, at})
    {:noreply, st}
  end

  def handle_info({:tick, _stale, _n}, st), do: {:noreply, st}

  defp store_settings(st, settings, what) do
    case Settings.save(settings) do
      :ok -> :ok
      err -> Logger.error("Uložení settings.etf selhalo: #{inspect(err)}")
    end

    msg =
      case what do
        :pin -> {:pin_version, settings.pin_version}
        :beep -> {:beep_settings, settings.tone_ms, settings.gap_ms}
        :wifi -> {:wifi_mode, settings.wifi_mode}
      end

    Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, msg)
    %{st | settings: settings}
  end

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

  defp effect({:beep, n}, st) do
    Buzzer.play(n)
    # Zrcadlo v prohlížeči ukáže „♪×n“, případně zahraje zvuk.
    Phoenix.PubSub.broadcast(
      Arclock.PubSub,
      @topic,
      {:beep, n, st.settings.tone_ms, st.settings.gap_ms}
    )

    st
  end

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
