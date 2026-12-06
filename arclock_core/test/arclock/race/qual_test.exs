defmodule Arclock.Race.QualTest do
  use ExUnit.Case, async: true
  import Arclock.RaceSim
  alias Arclock.Race.Core

  @two %{
    id: "u1",
    name: "Dvě řady",
    kind: :q,
    shifts: 2,
    spa: 30,
    apset: 6,
    t_sets: 1,
    q_sets: 3,
    brk: 2,
    prep: 10
  }

  defp two, do: new(presets: [@two], active: %{q: "u1"})
  defp set(sim), do: sim |> cmd(:start_qual) |> run_out()

  test "výchozí stav: terčová kvalifikace, trénink sada 1" do
    sim = new()
    assert sim.core.qual.phase == :training
    assert display(sim) == "A 1"
    assert {_, [{:display, "A 1"}]} = Core.boot(sim.core)
  end

  test "dvě řady: A 1 → C 1 → (kvalifikace) A 1 → C 1 → C 2 → A 2 → A 3 → C 3 → ---" do
    sim = two()

    {_, seq} =
      Enum.reduce(1..8, {sim, [display(sim)]}, fn _, {s, acc} ->
        s = set(s)
        {s, acc ++ [display(s)]}
      end)

    assert seq == ["A 1", "C 1", "A 1", "C 1", "C 2", "A 2", "A 3", "C 3", "---"]
  end

  test "trénink přejde do kvalifikace číslované od 1" do
    sim = two() |> set() |> set()
    assert %{phase: :qual, set: 1, period: 0} = sim.core.qual
  end

  test "nabídka přestávky po zadané sadě" do
    sim = two() |> set() |> set() |> set() |> set()
    refute sim.core.qual.offer_break
    sim = sim |> set() |> set()
    assert %{set: 3, offer_break: true} = sim.core.qual
    assert (sim |> cmd(:skip_break)).core.qual.offer_break == false
    # START nabídku také zavře
    refute (sim |> cmd(:start_qual)).core.qual.offer_break
  end

  test "průběh sady: nástup 2 pípnutí, střelba 1, při 1 → 0 displej 0 a 3 pípnutí v jednom kroku" do
    sim = new() |> cmd(:start_qual)
    assert beeps(sim) == [2]
    assert display(sim) == " 10"
    sim = ticks(sim, 9)
    assert display(sim) == "  1"
    sim = ticks(sim, 1)
    assert beeps(sim) == [1]
    assert display(sim) == "180"
    sim = ticks(sim, 179)
    assert display(sim) == "  1"
    sim = ticks(sim, 1)
    assert [{:display, "  0"}, {:beep, 3} | _] = sim.fx
    sim = ticks(sim, 1)
    assert sim.core.run == nil
    assert display(sim) == "A 2"
  end

  test "tiky jsou na absolutní čas od startu (bez kumulace)" do
    sim = new()
    t0 = sim.now
    sim = sim |> cmd(:start_qual) |> ticks(50)
    assert sim.now == t0 + 50_000
  end

  test "ukončení během nástupu: 3 pípnutí, pozice beze změny, START = celý nástup" do
    sim = new() |> cmd(:start_qual) |> ticks(4) |> cmd(:end)
    assert beeps(sim) == [3]
    assert sim.core.run == nil
    assert display(sim) == "A 1"
    sim = cmd(sim, :start_qual)
    assert display(sim) == " 10"
  end

  test "ukončení ve střelbě: 3 pípnutí a posun pozice" do
    sim = new() |> cmd(:start_qual) |> ticks(30) |> cmd(:end)
    assert beeps(sim) == [3]
    assert display(sim) == "A 2"
  end

  test "pauza ve střelbě: 3 pípnutí, čas stojí, pokračování 1 pípnutí od zastavené hodnoty i se zlomkem" do
    sim = new() |> cmd(:start_qual) |> ticks(20) |> wait(300)
    assert display(sim) == "170"
    sim = cmd(sim, :pause)
    assert beeps(sim) == [3]
    assert sim.next == nil
    sim = wait(sim, 60_000) |> cmd(:resume)
    assert beeps(sim) == [1]
    assert display(sim) == "170"
    # zbývalo 700 ms do dalšího tiku
    assert sim.next == sim.now + 700
    assert display(ticks(sim, 1)) == "169"
  end

  test "pauza v nástupu: pokračování spustí celý nástup znovu, 2 pípnutí" do
    sim = new() |> cmd(:start_qual) |> ticks(6) |> cmd(:pause) |> cmd(:resume)
    assert beeps(sim) == [2]
    assert display(sim) == " 10"
  end

  test "dvojitá pauza / pokračování bez pauzy se ignorují" do
    sim = new() |> cmd(:start_qual) |> ticks(12) |> cmd(:pause) |> cmd(:pause)
    assert beeps(sim) == []
    assert beeps(cmd(new() |> cmd(:start_qual), :resume)) == []
  end

  test "během odpočtu se START ani úprava pozice neprovede" do
    sim = new() |> cmd(:start_qual) |> ticks(3)
    core = sim.core
    assert cmd(sim, :start_qual).core == core
    assert cmd(sim, {:qual_step, 1}).core == core
  end

  describe "rozstřel po kvalifikaci" do
    defp done, do: new() |> cmd({:qual_step, -1}) |> cmd(:qual_toggle_phase) |> then(&put_done/1)

    defp put_done(sim) do
      sim =
        Enum.reduce(1..11, sim, fn _, s -> cmd(s, {:qual_step, 1}) end) |> cmd({:qual_step, 1})

      assert sim.core.qual.done
      sim
    end

    test "jen po dokončení kvalifikace, 1 šíp = čas na šíp, kola bez omezení, mezi koly prázdný displej" do
      assert cmd(new(), :qual_shootoff).core.run == nil
      sim = done()
      assert display(sim) == "---"
      sim = cmd(sim, :qual_shootoff) |> ticks(10)
      assert display(sim) == " 30"
      sim = run_out(sim)
      assert sim.core.qual.qso == 1
      assert display(sim) == "   "
      sim = sim |> cmd(:qual_shootoff) |> run_out()
      assert sim.core.qual.qso == 2
    end

    test "krok zpět v Upravit pozici rozstřel zruší" do
      sim = done() |> cmd(:qual_shootoff) |> run_out() |> cmd({:qual_step, -1})
      assert %{done: false, qso: 0, set: 12, phase: :qual} = sim.core.qual
      assert display(sim) == "A12"
    end
  end

  test "další kvalifikace: program od začátku s tréninkem" do
    sim = two() |> set() |> set() |> set() |> cmd(:next_qual)
    assert %{phase: :training, set: 1, period: 0, done: false} = sim.core.qual
  end

  describe "Upravit pozici" do
    test "sada přes hranici trénink ↔ kvalifikace" do
      sim = new() |> cmd({:qual_step, 1}) |> cmd({:qual_step, 1})
      assert %{phase: :training, set: 3} = sim.core.qual
      sim = cmd(sim, {:qual_step, 1})
      assert %{phase: :qual, set: 1} = sim.core.qual
      sim = cmd(sim, {:qual_step, -1})
      assert %{phase: :training, set: 3} = sim.core.qual
      assert cmd(new(), {:qual_step, -1}).core.qual.set == 1
    end

    test "řada se zachová i po změně sady" do
      sim = two() |> cmd({:qual_shift, "CD"})
      assert display(sim) == "C 1"
      sim = cmd(sim, :qual_toggle_phase)
      assert {sim.core.qual.phase, display(sim)} == {:qual, "C 1"}
      sim = cmd(sim, {:qual_step, 1})
      assert display(sim) == "C 2"
      assert sim.core.qual.period == 0
    end
  end
end
