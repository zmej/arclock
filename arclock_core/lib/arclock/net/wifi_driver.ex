defmodule Arclock.Net.Wifi.Driver do
  @moduledoc """
  Ovladač Wi-Fi pro `Arclock.Net.Wifi`. Na hostu `Arclock.Net.Wifi.Sim`,
  na Pi `ArclockFirmware.WifiVintageNet` (VintageNet).
  """

  @doc "Wi-Fi rozhraní, která jsou teď v systému (`usb: true` = USB adaptér)."
  @callback interfaces() :: [Arclock.Net.ApChoice.iface()]

  @doc "Spustí na rozhraní přístupový bod ArcheryClock (192.168.4.1, DHCP, DNS)."
  @callback start_ap(ifname :: String.t()) :: :ok | {:error, term}

  @doc "Zastaví přístupový bod na rozhraní."
  @callback stop_ap(ifname :: String.t()) :: :ok | {:error, term}
end

defmodule Arclock.Net.Wifi.Sim do
  @moduledoc """
  Simulace pro vývoj a testy: rozhraní se nastaví
  `Application.put_env(:arclock_core, :wifi_sim_ifaces, [...])`,
  výchozí je jen vestavěná `wlan0`. AP se jen zaloguje.
  """
  @behaviour Arclock.Net.Wifi.Driver
  require Logger

  @impl true
  def interfaces,
    do: Application.get_env(:arclock_core, :wifi_sim_ifaces, [%{ifname: "wlan0", usb: false}])

  @impl true
  def start_ap(ifname) do
    Logger.debug("Wi-Fi (simulace): AP na #{ifname}")
    :ok
  end

  @impl true
  def stop_ap(ifname) do
    Logger.debug("Wi-Fi (simulace): AP vypnut na #{ifname}")
    :ok
  end
end
