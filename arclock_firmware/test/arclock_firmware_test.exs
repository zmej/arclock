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
end
