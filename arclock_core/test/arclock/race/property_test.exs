defmodule Arclock.Race.PropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties
  alias Arclock.RaceSim
  alias Arclock.Race.Core

  @allowed Arclock.HW.Encoding.chars()

  @custom %{
    id: nil,
    name: "Dvě řady",
    kind: :q,
    shifts: 2,
    spa: 5,
    apset: 2,
    t_sets: 1,
    q_sets: 3,
    brk: 2,
    prep: 5
  }

  defp action do
    one_of([
      constant(:tick),
      constant(:tick),
      constant(:tick),
      map(integer(1..1500), &{:wait, &1}),
      member_of(
        [
          :start_qual,
          :qual_shootoff,
          :next_qual,
          :skip_break,
          :take_break,
          :qual_toggle_phase,
          {:qual_step, 1},
          {:qual_step, -1},
          {:qual_shift, "AB"},
          {:qual_shift, "CD"},
          :pause,
          :resume,
          :end,
          :switch,
          :dost_again,
          {:start_dost, 7},
          {:start_brk, 1},
          {:start_brk, 3},
          {:brk_add, -1},
          {:brk_add, 1},
          :start_elim,
          :elim_shootoff,
          :elim_new_round,
          :elim_toggle_phase,
          {:elim_step, 1},
          {:elim_step, -1},
          :start_fin,
          :fin_shootoff,
          {:fin_starter, 1},
          {:fin_starter, 0},
          :fin_new_match,
          {:go, :zavod},
          {:go, :eliminace},
          {:go, :finale},
          {:go, :prestavka},
          {:go, :dostrel, :zavod},
          {:go, :dostrel, :eliminace},
          {:load_preset, "u1"},
          {:load_preset, "terc"},
          {:load_preset, "hala"},
          {:load_preset, "e-team"},
          {:load_preset, "e-mix"},
          {:load_preset, "f-ind"},
          {:load_preset, "f-team"},
          {:delete_preset, "u1"},
          :restart_continue,
          :restart_fresh,
          {:test_beep, 1}
        ]
        |> Enum.map(&{:cmd, &1})
      )
    ])
  end

  defp apply_action(sim, :tick), do: if(sim.next, do: RaceSim.ticks(sim, 1), else: sim)

  defp apply_action(sim, {:wait, ms}) do
    ms = if sim.next, do: min(ms, sim.next - sim.now - 1), else: ms
    if ms > 0, do: RaceSim.wait(sim, ms), else: sim
  end

  defp apply_action(sim, {:cmd, c}), do: RaceSim.cmd(sim, c)

  defp start do
    sim =
      RaceSim.new() |> RaceSim.cmd({:save_preset, @custom}) |> RaceSim.cmd({:load_preset, "u1"})

    sim
  end

  property "invarianty: displej, 3 pípnutí na každém konci sady, pozice v rozsahu" do
    check all(actions <- list_of(action(), max_length: 400), max_runs: 300) do
      Enum.reduce(actions, start(), fn a, sim ->
        new = apply_action(sim, a)
        check_invariants(sim, new)
        new
      end)
    end
  end

  property "po restartu z libovolného uloženého stavu platí stejné invarianty" do
    check all(
            actions <- list_of(action(), max_length: 200),
            more <- list_of(action(), max_length: 200),
            max_runs: 100
          ) do
      sim = Enum.reduce(actions, start(), &apply_action(&2, &1))
      core = Core.restore(Core.presets_snapshot(sim.core), Core.position_snapshot(sim.core))
      assert core.run == nil

      Enum.reduce(more, RaceSim.from(core), fn a, sim ->
        new = apply_action(sim, a)
        check_invariants(sim, new)
        new
      end)
    end
  end

  defp check_invariants(old, new) do
    d = RaceSim.display(new)
    assert String.length(d) == 3
    assert d |> String.to_charlist() |> Enum.all?(&(&1 in @allowed))

    or_ = old.core.run
    nr = new.core.run
    beep3 = {:beep, 3} in new.fx

    # Každý konec sady (i zrušení) = 3 pípnutí – při ukončení, nebo už při 0.
    if or_ && or_.stage != :end && nr == nil,
      do: assert(beep3, "konec bez 3 pípnutí: #{inspect(new.fx)}")

    if nr && nr.stage == :end && (or_ == nil || or_.stage != :end), do: assert(beep3)

    # Displej se mění jen s efektem {:display, …}
    if d != RaceSim.display(old), do: assert({:display, d} in new.fx)

    q = new.core.qual
    p = Core.active_preset(new.core, :q)

    unless q.done do
      max = if q.phase == :training, do: p.t_sets, else: p.q_sets
      assert q.set in 1..max
      assert q.period < p.shifts
    end

    assert new.core.elim.set >= 1
    assert new.core.fin.set >= 1
    if nr && nr.owner != :brk, do: assert(nr.rem >= 0)
    if nr && nr.owner == :brk, do: assert(nr.rem >= 0)
  end
end
