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
end
