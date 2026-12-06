defmodule Arclock.HW.Buzzer.Driver do
  @moduledoc "Ovladač bzučáku: zapnout / vypnout."
  @callback init(opts :: keyword) :: {:ok, state :: term}
  @callback set(state :: term, on :: boolean) :: state :: term
end

defmodule Arclock.HW.Buzzer.Sim do
  @moduledoc "Simulovaný bzučák. Volitelně posílá `{:buzzer, on?, monotonic_ms}` procesu z `notify:`."
  @behaviour Arclock.HW.Buzzer.Driver

  @impl true
  def init(opts), do: {:ok, %{notify: Keyword.get(opts, :notify)}}

  @impl true
  def set(st, on) do
    if st.notify, do: send(st.notify, {:buzzer, on, System.monotonic_time(:millisecond)})
    st
  end
end
