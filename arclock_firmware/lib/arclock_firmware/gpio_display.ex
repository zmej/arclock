defmodule ArclockFirmware.GPIODisplay do
  @moduledoc """
  Displej přes GPIO: 3 řadiče číslic, každý 4 vodiče a–d (kód viz
  `Arclock.HW.Encoding`). Piny z `config :arclock_firmware, :digit_pins`.
  """
  @behaviour Arclock.HW.Display.Driver
  alias Circuits.GPIO

  @impl true
  def init(_opts) do
    digits =
      for pins <- Application.fetch_env!(:arclock_firmware, :digit_pins) do
        for pin <- pins do
          {:ok, ref} = GPIO.open(pin, :output, initial_value: 1)
          ref
        end
      end

    {:ok, %{digits: digits}}
  end

  @impl true
  def write(st, codes) do
    for {refs, code} <- Enum.zip(st.digits, codes),
        {ref, bit} <- Enum.zip(refs, Arclock.HW.Encoding.bits(code)),
        do: GPIO.write(ref, bit)

    st
  end
end
