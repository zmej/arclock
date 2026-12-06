defmodule Arclock.RaceSim do
  @moduledoc """
  Simulace času pro testy `Arclock.Race.Core`: drží stav, „hodiny“ a naplánovaný
  tik a zaznamenává efekty. Bez čekání.
  """
  alias Arclock.Race.Core

  defstruct core: nil, now: 1_000_000, next: nil, fx: [], log: []

  def new(opts \\ []), do: %__MODULE__{core: Core.new(opts)}
  def from(core), do: %__MODULE__{core: core}

  @doc "Povel v aktuálním čase."
  def cmd(sim, c), do: step(sim, {:cmd, c})

  @doc "Posune hodiny o `ms` (nesmí přeskočit naplánovaný tik)."
  def wait(%{next: next, now: now} = sim, ms) when is_nil(next) or now + ms < next,
    do: %{sim | now: now + ms}

  @doc "Provede `n` naplánovaných tiků."
  def ticks(sim, 0), do: sim
  def ticks(%{next: nil} = sim, _n), do: sim
  def ticks(sim, n), do: ticks(step(%{sim | now: sim.next}, {:tick, sim.next}), n - 1)

  @doc "Tiky, dokud neskončí odpočet."
  def run_out(sim, limit \\ 100_000)
  def run_out(%{core: %{run: nil}} = sim, _), do: sim
  def run_out(sim, limit) when limit > 0, do: run_out(ticks(sim, 1), limit - 1)

  def display(sim), do: Core.display_text(sim.core)

  @doc "Počty pípnutí v posledním kroku."
  def beeps(sim), do: for({:beep, n} <- sim.fx, do: n)

  @doc "Všechna pípnutí od začátku jako `[{čas, n}]`."
  def beep_log(sim), do: for({t, {:beep, n}} <- Enum.reverse(sim.log), do: {t, n})

  @doc "Posloupnost textů na displeji od začátku."
  def display_log(sim), do: for({_t, {:display, d}} <- Enum.reverse(sim.log), do: d)

  def reply(sim),
    do:
      Enum.find_value(sim.fx, :ok, fn
        {:reply, r} -> r
        _ -> nil
      end)

  def step(sim, event) do
    {core, fx} = Core.handle(sim.core, event, sim.now)

    next =
      Enum.reduce(fx, sim.next, fn
        :cancel_ticks, _ -> nil
        {:schedule_tick, at}, _ -> at
        _, n -> n
      end)

    log = Enum.reduce(fx, sim.log, &[{sim.now, &1} | &2])
    %{sim | core: core, fx: fx, next: next, log: log}
  end
end
