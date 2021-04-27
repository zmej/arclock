defmodule Arclock.Buzzer do

  use GenServer

  alias Circuits.GPIO
  require Logger

  @buzzer_on 1
  @buzzer_off 0
  @loud_time 1000
  @quiet_time 1000

  @one_beep 1
  @two_beeps 2
  @three_beeps 3

  #================================
  # API

  def start_link do
    GenServer.start_link(__MODULE__, nil, name: :buzzer)
  end

  def start_preparation do
    GenServer.cast(:buzzer, {:beep, @two_beeps})
  end

  def start_end do
    GenServer.cast(:buzzer, {:beep, @one_beep})
  end

  def stop_end do
    GenServer.cast(:buzzer, {:beep, @three_beeps})
  end

  #================================
  # Callbacks

  @impl true
  def init(_) do
    buzzer_pin = Application.get_env(:arclock, :buzzer_pin)
    case GPIO.open(buzzer_pin, :output, initial_value: @buzzer_off) do
      {:ok, pin} -> 
        Logger.info("buzzer initialized")
        {:ok, pin}
      {:error, reason} ->
        Logger.error("buzzer pin was not initialized due to #{inspect(reason)}")
        {:ok, nil}
    end
  end

  @impl true
  def handle_cast({:beep, _}, nil) do
    {:noreply, nil}
  end

  def handle_cast({:beep, count}, pin) do
    beep(count, pin)
    {:noreply, pin}
  end 

  defp beep(0, _) do
    :ok
  end

  defp beep(count, pin) do
    Logger.info("beep")

    GPIO.write(pin, @buzzer_on)
    Process.sleep(@loud_time)
    GPIO.write(pin, @buzzer_off)
    Process.sleep(@quiet_time)

    beep(count - 1, pin)
  end
end
