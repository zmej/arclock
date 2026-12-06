defmodule Arclock.Net.WifiTest do
  # Sdílí Race.Server a Wi-Fi proces aplikace.
  use ExUnit.Case
  alias Arclock.Net.Wifi
  alias Arclock.Race.Server

  @b %{ifname: "wlan0", usb: false}
  @u %{ifname: "wlan1", usb: true}

  setup do
    on_exit(fn ->
      Application.delete_env(:arclock_core, :wifi_sim_ifaces)
      Server.command(:end)
      Server.set_wifi_mode(:auto)
      Wifi.poll()
      File.rm(Arclock.Persist.path("position"))
    end)
  end

  defp ifaces(list) do
    Application.put_env(:arclock_core, :wifi_sim_ifaces, list)
    Wifi.poll()
  end

  test "výpadek adaptéru a návrat po skončení odpočtu" do
    Wifi.subscribe()
    assert %{active: "wlan1", active_usb: true} = ifaces([@b, @u])
    assert_receive {:wifi, %{active: "wlan1"}}

    :ok = Server.command(:start_qual)
    assert %{active: "wlan0", active_usb: false, usb_present: false} = ifaces([@b])

    # Adaptér znovu zapojen během odpočtu → čeká.
    assert %{active: "wlan0", pending: true, usb_present: true} = ifaces([@b, @u])

    :ok = Server.command(:end)
    assert %{active: "wlan1", pending: false} = Wifi.poll()
  end

  test "volba jen vestavěná platí hned a uloží se" do
    ifaces([@b, @u])
    :ok = Server.command(:start_qual)
    :ok = Server.set_wifi_mode(:builtin)
    assert %{active: "wlan0", mode: :builtin} = Wifi.poll()
    assert Arclock.Settings.load().wifi_mode == :builtin
    assert {:error, :wifi_mode} = Server.set_wifi_mode(:nesmysl)
  end
end
