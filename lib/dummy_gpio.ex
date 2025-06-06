defmodule Arclock.DummyGPIO do
  @moduledoc """
  For development on notebook instead Raspberry Pi
  """
  def open(_, _, _) do
    {:ok, 1}
  end

  def write(_, _) do
    :ok
  end
end
