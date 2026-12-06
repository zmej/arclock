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

  describe "config.txt" do
    test "SPI vypnuté, vestavěná Wi-Fi nevypnutá; fwup.conf ho použije" do
      txt = File.read!("config/rpi3/config.txt")
      assert txt =~ ~r/^dtparam=spi=off$/m
      refute txt =~ ~r/^dtparam=spi=on/m
      refute txt =~ ~r/^dtoverlay=disable-wifi/m

      conf = File.read!("config/rpi3/fwup.conf")

      assert conf =~
               ~s(file-resource config.txt { host-path = "${NERVES_APP}/config/rpi3/config.txt" })

      {cfg, _} = Config.Reader.read_imports!("config/target.exs", env: :prod, target: :rpi3)
      assert cfg[:nerves][:firmware][:fwup_conf] == "config/rpi3/fwup.conf"
    end

    # Po povýšení nerves_system_rpi3 musí být kopie fwup.conf aktuální.
    test "fwup.conf se od systému liší jen cestou ke config.txt" do
      version_file = "deps/nerves_system_rpi3/VERSION"

      with true <- File.exists?(version_file),
           version = version_file |> File.read!() |> String.trim(),
           sys =
             Path.expand(
               "~/.nerves/artifacts/nerves_system_rpi3-portable-#{version}/images/fwup.conf"
             ),
           true <- File.exists?(sys) do
        strip = fn text ->
          text
          |> String.split("\n")
          |> Enum.reject(&(String.starts_with?(&1, "#") or &1 =~ "config.txt { host-path"))
        end

        assert strip.(File.read!("config/rpi3/fwup.conf")) == strip.(File.read!(sys)),
               "config/rpi3/fwup.conf je zastaralý – zkopírujte #{sys} a zopakujte změnu cesty ke config.txt"
      else
        # Systém pro Pi není stažený (MIX_TARGET=rpi3 mix deps.get) – nelze porovnat.
        _ -> :ok
      end
    end
  end

  describe "obnovení PINu z USB disku" do
    alias ArclockFirmware.PinReset

    @tag :tmp_dir
    test "najde oddíly USB disků, SD kartu vynechá", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join([dir, "mmcblk0", "mmcblk0p1"]))
      File.mkdir_p!(Path.join([dir, "sda", "sda1"]))
      File.mkdir_p!(Path.join([dir, "sda", "sda2"]))
      File.mkdir_p!(Path.join([dir, "sdb", "queue"]))
      assert PinReset.devices(dir) == ["/dev/sda1", "/dev/sda2", "/dev/sdb"]
    end

    @tag :tmp_dir
    test "soubor arclock-reset-pin → obnova; bez souboru nic", %{tmp_dir: dir} do
      File.mkdir_p!(Path.join([dir, "sys", "sda", "sda1"]))
      usb = Path.join(dir, "usb")
      File.mkdir_p!(usb)
      mount = fn "/dev/sda1", fun -> fun.(usb) end
      me = self()

      opts = [
        sys_block: Path.join(dir, "sys"),
        mount: mount,
        on_reset: fn -> send(me, :reset) end
      ]

      assert PinReset.run(opts) == :no_file
      refute_received :reset

      File.write!(Path.join(usb, "arclock-reset-pin"), "")
      assert PinReset.run(opts) == :reset
      assert_received :reset
    end

    @tag :tmp_dir
    test "bez disku čeká nejvýš daný čas", %{tmp_dir: dir} do
      opts = [sys_block: dir, wait_ms: 30, step_ms: 10, on_reset: fn -> flunk("reset") end]
      assert PinReset.run(opts) == :no_disk
    end

    test "nepřipojitelný oddíl (např. exFAT) PIN nezmění" do
      # mount vrátí false jako mount_ro/2 při chybě
      dir = System.tmp_dir!() |> Path.join("pr#{System.unique_integer([:positive])}")
      File.mkdir_p!(Path.join([dir, "sda", "sda1"]))
      opts = [sys_block: dir, mount: fn _, _ -> false end, on_reset: fn -> flunk("reset") end]
      assert PinReset.run(opts) == :no_file
      File.rm_rf!(dir)
    end
  end
end
