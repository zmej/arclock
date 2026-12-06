defmodule ArclockFirmware.WifiAp do
  @moduledoc """
  Části ovladače Wi-Fi, které nepotřebují VintageNet (testují se na hostu):
  zjištění Wi-Fi rozhraní ze `/sys/class/net` a konfigurace přístupového bodu.
  """

  @doc """
  Wi-Fi rozhraní v systému. USB adaptér se pozná podle sběrnice (`usb`);
  vestavěná Wi-Fi Pi 3 je na sběrnici `sdio`. Jména `wlan0`/`wlan1` nestačí:
  pořadí závisí na tom, který ovladač se načte dřív.
  """
  def interfaces(root \\ "/sys/class/net") do
    case File.ls(root) do
      {:ok, names} ->
        for name <- Enum.sort(names), File.dir?(Path.join([root, name, "wireless"])) do
          bus =
            case File.read_link(Path.join([root, name, "device", "subsystem"])) do
              {:ok, link} -> Path.basename(link)
              _ -> nil
            end

          %{ifname: name, usb: bus == "usb"}
        end

      _ ->
        []
    end
  end

  @doc "Konfigurace VintageNet pro přístupový bod ArcheryClock."
  def config do
    %{
      type: VintageNetWiFi,
      vintage_net_wifi: %{
        networks: [
          %{
            mode: :ap,
            ssid: Application.get_env(:arclock_firmware, :wifi_ssid, "ArcheryClock"),
            key_mgmt: :wpa_psk,
            psk: Application.get_env(:arclock_firmware, :wifi_psk, "whiteblinkingdot")
          }
        ]
      },
      ipv4: %{method: :static, address: "192.168.4.1", prefix_length: 24},
      dhcpd: %{start: "192.168.4.10", end: "192.168.4.250"},
      dnsd: %{records: [{"casomira", "192.168.4.1"}]}
    }
  end
end
