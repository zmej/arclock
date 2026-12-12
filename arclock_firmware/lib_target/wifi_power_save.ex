defmodule ArclockFirmware.WifiPowerSave do
  @moduledoc """
  Drží vypnutý úsporný režim (power save) na všech Wi-Fi rozhraních a při
  startu zapne `tcp_thin_linear_timeouts`: ztracený paket malých zpráv LiveView
  („tenký“ proud) se pak opakuje v pravidelných krátkých intervalech, ne
  s exponenciálně rostoucím čekáním až na desítky sekund. Jádro sysctl čte až
  při opakování, takže platí i pro spojení otevřená dřív.

  Linux ho zapíná při každém zapnutí rozhraní. Na Pi 3 B+ (BCM4345/6) v roli
  přístupového bodu pak data pro klienta, který je sám v úsporném režimu
  (notebook, telefon), uvíznou až na desítky sekund – zrcadlo displeje
  v prohlížeči zamrzá. Vypnutí to zmírní (měření v `docs/firmware.md`, kap. 9); zbytek řeší
  prohlížeč, který klienta udržuje vzhůru (`assets/js/app.js`).

  Systém Nerves nemá `iw`, proto stav čte a mění vlastní program
  `priv/wifi_ps` (`c_src/wifi_ps.c`, nl80211). Kontroluje se chvíli po každé
  změně stavu rozhraní ve VintageNet a pro jistotu každých 30 s.
  """
  use GenServer
  require Logger
  alias ArclockFirmware.WifiAp

  @check_ms 30_000
  @after_change_ms 2_000

  def start_link(opts \\ []), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    case File.write("/proc/sys/net/ipv4/tcp_thin_linear_timeouts", "1") do
      :ok -> :ok
      {:error, reason} -> Logger.warning("tcp_thin_linear_timeouts nenastaveno: #{inspect(reason)}")
    end

    VintageNet.subscribe(["interface", :_, "state"])
    send(self(), :check)
    # stav posledního výsledku pro každé rozhraní – loguje se jen změna
    {:ok, %{}}
  end

  @impl true
  def handle_info(:check, st) do
    Process.send_after(self(), :check, @check_ms)
    {:noreply, check(st)}
  end

  def handle_info(:check_once, st), do: {:noreply, check(st)}

  def handle_info({VintageNet, ["interface", _, "state"], _old, _new, _meta}, st) do
    Process.send_after(self(), :check_once, @after_change_ms)
    {:noreply, st}
  end

  def handle_info(_other, st), do: {:noreply, st}

  defp check(st) do
    Map.new(WifiAp.interfaces(), fn %{ifname: ifname} ->
      result = ensure_off(ifname)
      if result != st[ifname], do: log(ifname, result)
      {ifname, result}
    end)
  end

  defp ensure_off(ifname) do
    case run([ifname]) do
      {"off\n", 0} ->
        :off

      {"on\n", 0} ->
        case run([ifname, "off"]) do
          {_, 0} -> :turned_off
          {out, code} -> {:error, code, out}
        end

      {out, code} ->
        {:error, code, out}
    end
  end

  defp run(args) do
    System.cmd(Application.app_dir(:arclock_firmware, "priv/wifi_ps"), args, stderr_to_stdout: true)
  rescue
    e -> {Exception.message(e), -1}
  end

  defp log(ifname, :turned_off), do: Logger.info("Wi-Fi: úsporný režim na #{ifname} vypnut")
  defp log(_ifname, :off), do: :ok

  defp log(ifname, {:error, code, out}),
    do: Logger.warning("Wi-Fi: úsporný režim na #{ifname} nelze vypnout (#{code}): #{String.trim(out)}")
end
