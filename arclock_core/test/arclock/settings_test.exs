defmodule Arclock.SettingsTest do
  use ExUnit.Case
  alias Arclock.Settings

  test "výchozí hodnoty" do
    s = Settings.default()
    assert %{tone_ms: 600, gap_ms: 400, pin_version: 1} = s
    assert Settings.check_pin(s, "5678")
    refute Settings.check_pin(s, "1234")
  end

  test "délka tónu a mezery: 100–2000 ms po 50" do
    s = Settings.default()
    assert {:ok, %{tone_ms: 100, gap_ms: 2000}} = Settings.put_beep(s, 100, 2000)
    assert {:error, :range} = Settings.put_beep(s, 125, 400)
    assert {:error, :range} = Settings.put_beep(s, 600, 2050)
  end

  test "změna PINu zvýší verzi" do
    {:ok, s} = Settings.put_pin(Settings.default(), "12345678")
    assert s.pin_version == 2
    assert Settings.check_pin(s, "12345678")
    refute Settings.check_pin(s, "5678")
    assert {:error, :pin_format} = Settings.put_pin(s, "123")
    assert {:error, :pin_format} = Settings.put_pin(s, "12a4")
    {:ok, r} = Settings.reset_pin(s)
    assert Settings.check_pin(r, "5678") and r.pin_version == 3
  end

  test "uložení a načtení; poškozený soubor → výchozí" do
    {:ok, s} = Settings.put_beep(Settings.default(), 300, 150)
    :ok = Settings.save(s)
    assert %{tone_ms: 300, gap_ms: 150} = Settings.load()
    File.write!(Arclock.Persist.path("settings"), "x")
    assert %{tone_ms: 600, gap_ms: 400} = Settings.load()
  after
    File.rm(Arclock.Persist.path("settings"))
  end

  test "soubor ze starší verze bez volby Wi-Fi → wifi_mode :auto, ostatní zůstane" do
    {:ok, s} = Settings.put_beep(Settings.default(), 700, 300)
    old = s |> Map.from_struct() |> Map.delete(:wifi_mode) |> Map.put(:__struct__, Settings)
    :ok = Arclock.Persist.write("settings", 1, old)
    assert %{wifi_mode: :auto, tone_ms: 700} = Settings.load()
  after
    File.rm(Arclock.Persist.path("settings"))
  end
end
