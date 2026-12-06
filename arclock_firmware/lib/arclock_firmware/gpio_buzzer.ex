defmodule ArclockFirmware.GPIOBuzzer do
  @moduledoc "Bzučák na GPIO (`config :arclock_firmware, :buzzer_pin`), log. 1 = zní."
  @behaviour Arclock.HW.Buzzer.Driver
  require Logger
  alias Circuits.GPIO

  @impl true
  def init(_opts) do
    pin = Application.fetch_env!(:arclock_firmware, :buzzer_pin)

    case GPIO.open(pin, :output, initial_value: 0) do
      {:ok, ref} ->
        {:ok, ref}

      {:error, reason} ->
        # Časomíra musí běžet i s vadným bzučákem.
        Logger.error("Bzučák (GPIO #{pin}) nelze otevřít: #{inspect(reason)}")
        {:ok, nil}
    end
  end

  @impl true
  def set(nil, _on), do: nil

  def set(ref, on) do
    GPIO.write(ref, if(on, do: 1, else: 0))
    ref
  end
end
