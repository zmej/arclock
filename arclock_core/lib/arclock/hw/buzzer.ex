defmodule Arclock.HW.Buzzer do
  @moduledoc """
  Přehrávač pípání. Neblokující (časovače místo `Process.sleep`), nový signál
  přeruší právě hrající. Délka tónu a mezery se nastavuje `configure/2`
  (z Nastavení, výchozí 600 / 400 ms). `mute/2` bzučák ztiší (testování doma);
  časování signálů běží dál, jen se nezapne výstup.
  """
  use GenServer

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc "Zahraje `n` pípnutí. Přeruší případný probíhající signál."
  def play(server \\ __MODULE__, n) when is_integer(n) and n >= 0,
    do: GenServer.cast(server, {:play, n})

  def stop(server \\ __MODULE__), do: play(server, 0)

  def mute(server \\ __MODULE__, muted) when is_boolean(muted),
    do: GenServer.cast(server, {:mute, muted})

  def configure(server \\ __MODULE__, tone_ms, gap_ms),
    do: GenServer.cast(server, {:configure, tone_ms, gap_ms})

  @impl true
  def init(opts) do
    driver =
      Keyword.get(
        opts,
        :driver,
        Application.get_env(:arclock_core, :buzzer_driver, Arclock.HW.Buzzer.Sim)
      )

    {:ok, drv} = driver.init(Keyword.get(opts, :driver_opts, []))
    drv = driver.set(drv, false)

    {:ok,
     %{
       driver: driver,
       drv: drv,
       on: false,
       out: false,
       muted: false,
       tone: 600,
       gap: 400,
       left: 0,
       gen: 0
     }}
  end

  @impl true
  def handle_cast({:configure, tone, gap}, st), do: {:noreply, %{st | tone: tone, gap: gap}}
  def handle_cast({:mute, muted}, st), do: {:noreply, output(%{st | muted: muted})}

  def handle_cast({:play, n}, st) do
    # Nová generace zneplatní časovače předchozího signálu.
    st = %{st | gen: st.gen + 1, left: n} |> set(false)
    {:noreply, step(st)}
  end

  @impl true
  def handle_info({:step, gen}, %{gen: gen} = st), do: {:noreply, step(st)}
  def handle_info({:step, _old}, st), do: {:noreply, st}

  # Tón skončil → mezera (i po posledním tónu, aby šla pípnutí řetězit bez slití).
  defp step(%{on: true} = st) do
    Process.send_after(self(), {:step, st.gen}, st.gap)
    set(st, false)
  end

  defp step(%{left: 0} = st), do: st

  defp step(st) do
    Process.send_after(self(), {:step, st.gen}, st.tone)
    set(%{st | left: st.left - 1}, true)
  end

  defp set(%{on: on} = st, on), do: st
  defp set(st, on), do: output(%{st | on: on})

  # Výstup na ovladač: zní jen tón, který není ztlumený.
  defp output(st) do
    out = st.on and not st.muted
    if out == st.out, do: st, else: %{st | out: out, drv: st.driver.set(st.drv, out)}
  end
end
