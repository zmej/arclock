defmodule Arclock.Race.OtherTest do
  use ExUnit.Case, async: true
  import Arclock.RaceSim
  alias Arclock.Race.Core

  describe "dostřel" do
    test "maximum = délka sady části závodu, návrat bez posunu pozice" do
      sim = new() |> cmd({:go, :dostrel, :zavod})
      assert display(sim) == "---"
      assert Core.view_state(sim.core).dost.max == 180
      assert cmd(sim, {:start_dost, 181}).core.run == nil
      sim = cmd(sim, {:start_dost, 60})
      assert beeps(sim) == [2]
      sim = ticks(sim, 10)
      assert display(sim) == " 60"
      sim = run_out(sim)
      assert sim.core.dost.ended
      assert display(sim) == "---"
      assert sim.core.qual == new().core.qual
      sim = sim |> cmd(:dost_again)
      refute sim.core.dost.ended
      assert display(cmd(sim, {:go, :zavod})) == "A 1"
    end

    test "z eliminace: maximum a nástup podle předvolby eliminace" do
      sim = new() |> cmd({:go, :dostrel, :eliminace})
      assert Core.view_state(sim.core).dost.max == 90
      assert cmd(sim, {:start_dost, 91}).core.run == nil
      assert cmd(sim, {:start_dost, 90}).core.run.secs == 90
    end

    test "během odpočtu nelze přejít na jinou obrazovku" do
      sim = new() |> cmd({:go, :dostrel, :zavod}) |> cmd({:start_dost, 30}) |> cmd({:go, :zavod})
      assert reply(sim) == {:error, :running}
    end
  end

  describe "přestávka" do
    test "minuty, od 120 s sekundy; 120 s 1 pípnutí, 60 s 2, 0 3 pípnutí" do
      sim = new() |> cmd({:start_brk, 3})
      assert beeps(sim) == []
      assert display(sim) == "  3"
      sim = ticks(sim, 1)
      assert display(sim) == "  3"
      sim = ticks(sim, 59)
      assert {display(sim), beeps(sim)} == {"120", [1]}
      sim = ticks(sim, 60)
      assert {display(sim), beeps(sim)} == {" 60", [2]}
      sim = ticks(sim, 60)
      assert {display(sim), beeps(sim)} == {"  0", [3]}
      sim = ticks(sim, 1)
      assert sim.core.run == nil
      assert sim.core.brk.ended
      assert display(sim) == "A 1"
    end

    test "přidat/ubrat minutu, ukončit = 3 pípnutí" do
      sim = new() |> cmd({:start_brk, 10}) |> cmd({:brk_add, 1})
      assert sim.core.run.rem == 660
      sim = cmd(sim, {:brk_add, -20})
      assert sim.core.run.rem == 1
      sim = cmd(sim, :end)
      assert beeps(sim) == [3]
      assert sim.core.brk.ended
    end

    test "rozsah 1–999 minut" do
      assert cmd(new(), {:start_brk, 0}).core.run == nil
      assert cmd(new(), {:start_brk, 1000}).core.run == nil
      assert display(cmd(new(), {:start_brk, 999})) == "999"
    end

    test "nabídnutá přestávka: přejít na přestávku nabídku zavře" do
      sim = new() |> put_offer() |> cmd(:take_break)
      refute sim.core.qual.offer_break
    end

    defp put_offer(sim), do: put_in(sim.core.qual.offer_break, true)
  end

  describe "eliminace" do
    test "trénink → zápasy, displej v klidu prázdný" do
      sim = new() |> cmd({:load_preset, "e-team"})
      assert display(sim) == "   "
      assert sim.core.elim == %{phase: :training, set: 1}
      sim = sim |> cmd(:start_elim) |> ticks(10)
      assert display(sim) == "120"
      sim = run_out(sim)
      assert sim.core.elim == %{phase: :training, set: 2}
      sim = sim |> cmd(:start_elim) |> run_out()
      assert sim.core.elim == %{phase: :match, set: 1}
      assert display(sim) == "   "
    end

    test "rozstřel podle kategorie: jednotlivci 1 šíp, týmy 3, mix 2" do
      for {id, secs} <- [{"e-ind", 30}, {"e-team", 60}, {"e-mix", 40}] do
        sim = new() |> cmd({:load_preset, id}) |> cmd(:elim_shootoff) |> ticks(10)
        assert sim.core.run.rem == secs
        sim = run_out(sim)
        assert sim.core.elim.set == 1
      end
    end

    test "nové kolo, úprava pozice" do
      sim = new() |> cmd({:go, :eliminace}) |> cmd({:elim_step, 1}) |> cmd({:elim_step, 1})
      assert sim.core.elim == %{phase: :match, set: 1}
      sim = cmd(sim, {:elim_step, -1})
      assert sim.core.elim == %{phase: :training, set: 2}
      sim = cmd(sim, :elim_new_round)
      assert sim.core.elim == %{phase: :match, set: 1}
    end

    test "pauza a pokračování v eliminaci" do
      sim = new() |> cmd(:start_elim) |> ticks(15) |> cmd(:pause) |> cmd(:resume)
      assert {beeps(sim), display(sim)} == {[1], " 85"}
    end
  end

  describe "finále jednotlivci" do
    defp fin, do: new() |> cmd({:go, :finale}) |> cmd(:start_fin) |> ticks(10)

    test "po přepnutí vždy celých 20 s" do
      sim = fin()
      assert {sim.core.run.active, display(sim), beeps(sim)} == {0, " 20", [1]}
      sim = sim |> ticks(5) |> cmd(:switch)
      assert {sim.core.run.active, display(sim), beeps(sim)} == {1, " 20", []}
      sim = sim |> wait(900) |> cmd(:switch)
      assert {sim.core.run.active, display(sim), sim.core.run.shot} == {0, " 20", [1, 1]}
    end

    test "PŘEPNOUT do 800 ms po předchozím se ignoruje" do
      sim = fin() |> cmd(:switch) |> wait(500) |> cmd(:switch)
      assert sim.core.run.active == 1
      assert sim.core.run.shot == [1, 0]
    end

    test "automatické přepnutí po vypršení času bez signálu" do
      sim = fin() |> ticks(20)

      assert {sim.core.run.active, display(sim), beeps(sim), sim.core.run.shot} ==
               {1, " 20", [], [1, 0]}
    end

    test "PŘEPNOUT po posledním šípu = konec se 3 pípnutími, další sada" do
      sim = Enum.reduce(1..5, fin(), fn _, s -> s |> cmd(:switch) |> wait(900) end)
      assert sim.core.run.shot == [3, 2]
      sim = cmd(sim, :switch)
      assert beeps(sim) == [3]
      assert sim.core.run.stage == :end
      sim = ticks(sim, 1)
      assert sim.core.run == nil
      assert sim.core.fin.set == 2
      assert display(sim) == "   "
    end

    test "začíná zvolená strana; rozstřel neposouvá sadu" do
      sim = new() |> cmd({:fin_starter, 1}) |> cmd(:fin_shootoff) |> ticks(10)
      assert sim.core.run.active == 1
      sim = sim |> cmd(:switch) |> wait(900) |> cmd(:switch)
      assert beeps(sim) == [3]
      assert (sim |> ticks(1)).core.fin.set == 1
    end

    test "pauza ve finále: čas stojí, PŘEPNOUT nefunguje" do
      sim = fin() |> ticks(4) |> cmd(:pause)
      assert cmd(sim, :switch).core == sim.core
      sim = cmd(sim, :resume)
      assert display(sim) == " 16"
    end
  end

  describe "finále týmy a mix" do
    test "banky 120 s, přepnutí po polovině šípů, zbytek banky zůstává" do
      sim = new() |> cmd({:load_preset, "f-team"}) |> cmd(:start_fin) |> ticks(10)
      assert display(sim) == "120"
      sim = sim |> ticks(30) |> cmd(:switch)
      assert {sim.core.run.active, display(sim)} == {1, "120"}
      sim = sim |> ticks(50) |> cmd(:switch)
      assert {sim.core.run.active, display(sim), sim.core.run.banks} == {0, " 90", [90, 70]}
      # do 800 ms se PŘEPNOUT ignoruje
      assert cmd(wait(sim, 100), :switch).core.run.active == 0
      sim = sim |> wait(900) |> cmd(:switch)
      assert {sim.core.run.active, display(sim)} == {1, " 70"}
      sim = cmd(wait(sim, 900), :switch)
      assert beeps(sim) == [3]
    end

    test "mix: banka 80 s; rozstřel týmy 3 šípy / 60 s, mix 2 šípy / 40 s" do
      sim = new() |> cmd({:load_preset, "f-mix"}) |> cmd(:start_fin) |> ticks(10)
      assert display(sim) == " 80"

      for {id, secs} <- [{"f-team", 60}, {"f-mix", 40}] do
        sim = new() |> cmd({:load_preset, id}) |> cmd(:fin_shootoff) |> ticks(10)
        assert display(sim) == String.pad_leading("#{secs}", 3)
        sim = sim |> cmd(:switch)
        assert {sim.core.run.active, display(sim)} == {1, String.pad_leading("#{secs}", 3)}
        assert beeps(cmd(wait(sim, 900), :switch)) == [3]
      end
    end

    test "vypršení banky: strana propadá a střílí druhá" do
      sim = new() |> cmd({:load_preset, "f-team"}) |> cmd(:start_fin) |> ticks(10) |> ticks(120)
      assert {sim.core.run.active, sim.core.run.shot, display(sim)} == {1, [6, 0], "120"}
      sim = ticks(sim, 120)
      assert {sim.core.run.stage, beeps(sim)} == {:end, [3]}
    end

    test "ukončení sady ve finále posune sadu, zrušení v nástupu ne" do
      sim = new() |> cmd(:start_fin) |> ticks(3) |> cmd(:end)
      assert {beeps(sim), sim.core.fin.set} == {[3], 1}
      sim = sim |> cmd(:start_fin) |> ticks(12) |> cmd(:end)
      assert {beeps(sim), sim.core.fin.set} == {[3], 2}
      assert cmd(sim, :fin_new_match).core.fin.set == 1
    end
  end

  describe "předvolby" do
    @p %{
      id: nil,
      name: "Krajský přebor",
      kind: :q,
      shifts: 2,
      spa: 30,
      apset: 6,
      t_sets: 2,
      q_sets: 12,
      brk: 6,
      prep: 10
    }

    test "uložení nové, úprava, kontrola názvu, vestavěné nelze upravit" do
      sim = cmd(new(), {:save_preset, @p})
      assert reply(sim) == {:ok, "u1"}
      assert [%{id: "u1", builtin: false}] = sim.core.presets

      assert [{:persist, :presets, %{presets: [_]}}] =
               for({:persist, :presets, _} = f <- sim.fx, do: f)

      sim = cmd(sim, {:save_preset, %{@p | name: "Druhá"}})
      assert reply(sim) == {:ok, "u2"}
      assert reply(cmd(sim, {:save_preset, %{@p | name: "Druhá"}})) == {:error, :name_taken}

      assert reply(cmd(sim, {:save_preset, %{@p | name: "Kvalifikace – terčová"}})) ==
               {:error, :name_taken}

      assert reply(cmd(sim, {:save_preset, %{@p | id: "terc"}})) == {:error, :builtin}
      assert {:error, [:spa]} = reply(cmd(sim, {:save_preset, %{@p | spa: 0}}))
      sim = cmd(sim, {:save_preset, %{@p | id: "u1", spa: 40}})
      assert reply(sim) == {:ok, "u1"}
      assert hd(sim.core.presets).spa == 40
    end

    test "načtení předvolby nastaví program od začátku" do
      sim = new() |> cmd({:save_preset, @p}) |> cmd({:qual_step, 1}) |> cmd({:load_preset, "u1"})
      assert sim.core.active.q == "u1"
      assert %{phase: :training, set: 1} = sim.core.qual
      sim = sim |> cmd(:start_qual) |> run_out()
      assert display(sim) == "C 1"
    end

    test "úprava aktivní předvolby nastaví její program od začátku" do
      sim = new() |> cmd({:save_preset, @p}) |> cmd({:load_preset, "u1"}) |> cmd({:qual_step, 1})
      sim = cmd(sim, {:save_preset, %{@p | id: "u1", spa: 40}})
      assert sim.core.qual.set == 1
    end

    test "smazání aktivní předvolby vrátí vestavěnou" do
      sim =
        new()
        |> cmd({:save_preset, @p})
        |> cmd({:load_preset, "u1"})
        |> cmd({:delete_preset, "u1"})

      assert {sim.core.presets, sim.core.active.q} == {[], "terc"}
      assert reply(cmd(sim, {:delete_preset, "terc"})) == {:error, :not_found}
    end
  end

  describe "ukládání a restart" do
    test "pozice se ukládá při změně, při startu a konci odpočtu, ne při každém tiku" do
      sim = new() |> cmd(:start_qual)
      assert [%{running: %{owner: :qual}}] = for({:persist, :position, d} <- sim.fx, do: d)
      sim = ticks(sim, 5)
      assert for({:persist, _, _} <- sim.fx, do: 1) == []
      sim = run_out(sim)
      assert [%{running: nil, qual: %{set: 2}}] = for({:persist, :position, d} <- sim.fx, do: d)
    end

    test "rozběhnutý závod → dialog po restartu, displej ---" do
      sim = new() |> cmd({:qual_step, 1}) |> cmd({:qual_step, 1})
      core = Core.restore(Core.presets_snapshot(sim.core), Core.position_snapshot(sim.core))
      assert core.modal == :restart
      assert Core.display_text(core) == "---"
      sim = from(core) |> cmd(:start_qual)
      assert sim.core.run == nil
      # trénink sada 3 → kvalifikace sada 1
      sim = cmd(sim, {:qual_step, 1})
      assert {sim.core.modal, sim.core.qual.phase, sim.core.qual.set} == {:restart, :qual, 1}
      assert display(sim) == "---"
      sim = cmd(sim, :restart_continue)
      assert {sim.core.modal, display(sim)} == {nil, "A 1"}
    end

    test "Začít znovu, výchozí stav a přerušený odpočet" do
      sim = new() |> cmd({:qual_step, 1})
      core = Core.restore(nil, Core.position_snapshot(sim.core))
      assert (from(core) |> cmd(:restart_fresh)).core.qual == new().core.qual
      assert Core.restore(nil, Core.position_snapshot(new().core)).modal == nil
      assert Core.restore(nil, nil).modal == nil
      running = Core.position_snapshot((new() |> cmd(:start_qual)).core)
      assert Core.restore(nil, running).modal == :restart
    end

    test "obnovení vlastních předvoleb a aktivní předvolby" do
      sim = new() |> cmd({:save_preset, @p}) |> cmd({:load_preset, "u1"})
      core = Core.restore(Core.presets_snapshot(sim.core), nil)
      assert {core.active.q, length(core.presets), Core.display_text(core)} == {"u1", 1, "A 1"}
    end
  end

  test "servisní povely" do
    assert beeps(cmd(new(), {:test_beep, 2})) == [2]
    assert cmd(new(), :test_display).fx == [:display_test]
    assert cmd(new(), :nesmysl).fx == []
  end
end
