defmodule ArclockFirmware.WifiVintageNet do
  @moduledoc """
  Ovladač Wi-Fi pro `Arclock.Net.Wifi` na Pi: přístupový bod přes VintageNet.
  Konfigurace se neukládá (`persist: false`) – po startu vždy rozhoduje
  `Arclock.Net.Wifi` podle toho, co je právě připojené.
  """
  @behaviour Arclock.Net.Wifi.Driver
  alias ArclockFirmware.WifiAp

  @impl true
  def interfaces, do: WifiAp.interfaces()

  @impl true
  def start_ap(ifname), do: VintageNet.configure(ifname, WifiAp.config(), persist: false)

  @impl true
  def stop_ap(ifname), do: VintageNet.deconfigure(ifname, persist: false)
end
