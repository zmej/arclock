defmodule ArclockFirmwareTest do
  use ExUnit.Case

  # Na hostu běží simulace; GPIO ovladače se ověřují na Pi (krok 6).
  test "na hostu se používají simulované ovladače" do
    assert Application.get_env(:arclock_core, :display_driver, Arclock.HW.Display.Sim) ==
             Arclock.HW.Display.Sim
  end

  test "zapojení pinů z v2 je v konfiguraci cíle" do
    {cfg, _} = Config.Reader.read_imports!("config/target.exs", env: :prod, target: :rpi3)
    fw = cfg[:arclock_firmware]
    assert fw[:digit_pins] == [[4, 17, 27, 22], [10, 9, 11, 5], [6, 13, 19, 26]]
    assert fw[:buzzer_pin] == 21
  end

  test "web na Pi: port 80, bez přesměrování na HTTPS i s konfigurací prod z arclock_ui" do
    # Stejné pořadí jako config.exs při MIX_TARGET=rpi3: nejdřív arclock_ui (prod), pak target.exs.
    {ui, _} =
      Config.Reader.read_imports!("../arclock_ui/config/config.exs", env: :prod, target: :rpi3)

    {target, _} = Config.Reader.read_imports!("config/target.exs", env: :prod, target: :rpi3)
    ep = Config.Reader.merge(ui, target)[:arclock_ui][ArclockWeb.Endpoint]
    assert ep[:force_ssl] == false
    assert ep[:http][:port] == 80
    assert ep[:server] == true
  end

  describe "Wi-Fi" do
    @tag :tmp_dir
    test "rozliší USB adaptér od vestavěné Wi-Fi podle sběrnice", %{tmp_dir: dir} do
      net = Path.join(dir, "net")

      wifi = fn name, bus ->
        File.mkdir_p!(Path.join([net, name, "wireless"]))
        File.mkdir_p!(Path.join([dir, "bus", bus]))
        File.mkdir_p!(Path.join([net, name, "device"]))
        File.ln_s!(Path.join([dir, "bus", bus]), Path.join([net, name, "device", "subsystem"]))
      end

      wifi.("wlan1", "sdio")
      wifi.("wlan0", "usb")
      # Ethernet nemá adresář wireless → není Wi-Fi.
      File.mkdir_p!(Path.join(net, "eth0"))

      assert ArclockFirmware.WifiAp.interfaces(net) == [
               %{ifname: "wlan0", usb: true},
               %{ifname: "wlan1", usb: false}
             ]

      assert ArclockFirmware.WifiAp.interfaces(Path.join(dir, "nic")) == []
    end

    test "na Pi vybírá rozhraní ovladač VintageNet, Wi-Fi není pevně v konfiguraci" do
      {cfg, _} = Config.Reader.read_imports!("config/target.exs", env: :prod, target: :rpi3)
      assert cfg[:arclock_core][:wifi_driver] == ArclockFirmware.WifiVintageNet
      ifnames = Enum.map(cfg[:vintage_net][:config], &elem(&1, 0))
      refute Enum.any?(ifnames, &String.starts_with?(&1, "wlan"))
      assert cfg[:arclock_firmware][:wifi_psk] == "whiteblinkingdot"
    end

    test "přístupový bod: síť, adresa, DHCP a DNS" do
      c = ArclockFirmware.WifiAp.config()

      assert [%{mode: :ap, ssid: "ArcheryClock", key_mgmt: :wpa_psk}] =
               c.vintage_net_wifi.networks

      assert c.ipv4.address == "192.168.4.1"
      assert c.dnsd.records == [{"casomira", "192.168.4.1"}]
    end
  end
end
