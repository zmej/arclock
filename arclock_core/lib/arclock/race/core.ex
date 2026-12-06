defmodule Arclock.Race.Core do
  @moduledoc """
  Logika závodu jako čistá funkce: `handle(state, event, now_ms) -> {state, [effect]}`.

  Bez vedlejších účinků a bez hodin – čas (monotónní, ms) přichází jako parametr,
  efekty provádí `Arclock.Race.Server`. Referenční chování je prototyp
  `docs/wireframes.html` (funkce `advance`, `elAdvance`, `tickCd`, `tickBrk`,
  `tickFin`, `finNext`, `finSwitch`, `abortPrep`, akce `ACT`); kap. 4 a 5
  technického návrhu.

  ## Události

    * `{:cmd, command}` – povel z UI (seznam v `docs/technicky_navrh.md`, kap. 4.3)
    * `{:tick, at_ms}` – tik naplánovaný efektem `{:schedule_tick, at_ms}`;
      jiný než očekávaný tik (po pauze, ukončení…) se zahodí

  ## Efekty (v tomto pořadí)

    * `{:display, text}` – 3 znaky na displej (jen při změně)
    * `{:beep, n}` – n pípnutí (přeruší probíhající)
    * `:cancel_ticks` – zahodit naplánované tiky
    * `{:schedule_tick, at_ms}` – tik v monotónním čase `at_ms`
    * `:display_test` – test displeje
    * `{:reply, term}` – odpověď volajícímu (jinak `:ok`)
    * `{:persist, :position | :presets, data}` – uložit (jen při změně)

  Neplatný povel (neodpovídá stavu, dvojité klepnutí, opožděný povel) se tiše zahodí.
  """

  alias Arclock.Presets

  @tick 1000
  @switch_guard_ms 800
  @brk_max 999

  defstruct presets: [],
            active: %{q: "terc", e: "e-ind", f: "f-ind"},
            qual: %{phase: :training, set: 1, period: 0, done: false, qso: 0, offer_break: false},
            elim: %{phase: :training, set: 1},
            fin: %{set: 1, starter: 0},
            dost: %{from: :zavod, ended: false},
            brk: %{ended: false},
            run: nil,
            idle_display: :program,
            modal: nil

  @type t :: %__MODULE__{}
  @type effect ::
          {:display, String.t()}
          | {:beep, non_neg_integer}
          | {:schedule_tick, integer}
          | :cancel_ticks
          | :display_test
          | {:reply, term}
          | {:persist, :position | :presets, term}

  @default_active %{q: "terc", e: "e-ind", f: "f-ind"}
  @owner_screen %{qual: :zavod, dost: :dostrel, brk: :prestavka, elim: :eliminace, fin: :finale}

  # ===========================================================================
  # Vytvoření, obnovení po startu
  # ===========================================================================

  @doc "Nový stav s programy nastavenými na začátek podle aktivních předvoleb."
  @spec new(keyword) :: t
  def new(opts \\ []) do
    s = struct(__MODULE__, opts)
    s = %{s | active: Map.merge(@default_active, s.active)}
    s |> reset_qual() |> reset_elim()
  end

  @doc """
  Stav po startu z uložených dat (`presets.etf`, `position.etf`; `nil` = chybí nebo je
  poškozený). Byl-li závod rozběhnutý nebo běžel odpočet, otevře dialog
  „Závod byl přerušen“ (`modal: :restart`, displej `---`).
  """
  @spec restore(map | nil, map | nil) :: t
  def restore(presets_data, position_data) do
    s = new()

    s =
      case presets_data do
        %{presets: presets, active: active} when is_list(presets) and is_map(active) ->
          %{
            s
            | presets: presets,
              active: Map.merge(@default_active, Map.take(active, [:q, :e, :f]))
          }
          |> reset_qual()
          |> reset_elim()

        _ ->
          s
      end

    case position_data do
      %{qual: %{} = q, elim: %{} = e, fin: %{} = f} = pos ->
        s = %{
          s
          | qual: Map.merge(s.qual, q),
            elim: Map.merge(s.elim, e),
            fin: Map.merge(s.fin, f)
        }

        if started?(s) or pos[:running] != nil, do: %{s | modal: :restart}, else: s

      _ ->
        s
    end
  end

  @doc "Efekty po startu (co ukázat na displeji)."
  @spec boot(t) :: {t, [effect]}
  def boot(state), do: {state, [{:display, display_text(state)}]}

  @doc """
  Je závod rozběhnutý? Kvalifikace není na začátku a není dokončená, nebo
  eliminace či finále nejsou ve výchozím stavu.
  """
  def started?(s) do
    qual_mid = not s.qual.done and s.qual != reset_qual(s).qual
    qual_mid or s.elim != reset_elim(s).elim or s.fin.set > 1
  end

  # ===========================================================================
  # Hlavní funkce
  # ===========================================================================

  @spec handle(t, term, integer) :: {t, [effect]}
  def handle(s, event, now) do
    {s2, fx} = event(s, event, now)
    display = if display_text(s2) != display_text(s), do: [{:display, display_text(s2)}], else: []
    {s2, display ++ fx ++ persist_fx(s, s2)}
  end

  defp event(s, {:tick, at}, _now), do: tick(s, at)
  defp event(s, {:cmd, cmd}, now), do: command(s, cmd, now)
  defp event(s, _, _), do: {s, []}

  defp persist_fx(old, new) do
    pos =
      if position_snapshot(old) != position_snapshot(new),
        do: [{:persist, :position, position_snapshot(new)}],
        else: []

    pre =
      if presets_snapshot(old) != presets_snapshot(new),
        do: [{:persist, :presets, presets_snapshot(new)}],
        else: []

    pos ++ pre
  end

  @doc "Data pro `position.etf`: pozice a co právě běželo (ne zbývající čas)."
  def position_snapshot(s) do
    running = if s.run, do: %{owner: s.run.owner, so: Map.get(s.run, :so, false)}
    %{qual: s.qual, elim: s.elim, fin: s.fin, running: running}
  end

  @doc "Data pro `presets.etf`."
  def presets_snapshot(s), do: %{presets: s.presets, active: s.active}

  # ===========================================================================
  # Povely
  # ===========================================================================

  # --- servis (vždy) --------------------------------------------------------
  defp command(s, {:test_beep, n}, _now) when n in 1..3, do: {s, [{:beep, n}]}
  defp command(s, :test_display, _now), do: {s, [:display_test]}

  # --- dialog po restartu ---------------------------------------------------
  defp command(%{modal: :restart} = s, :restart_continue, _now),
    do: {%{s | modal: nil, idle_display: :program}, []}

  defp command(%{modal: :restart} = s, :restart_fresh, _now),
    do: {%{reset_qual(s) | modal: nil, idle_display: :program}, []}

  # --- běžící odpočet ---------------------------------------------------------
  defp command(%{run: %{}} = s, :pause, now), do: pause(s, now)
  defp command(%{run: %{}} = s, :resume, now), do: resume(s, now)
  defp command(%{run: %{}} = s, :end, now), do: end_run(s, now)
  defp command(%{run: %{owner: :fin}} = s, :switch, now), do: fin_switch(s, now)

  defp command(%{run: %{owner: :brk, stage: :run} = r} = s, {:brk_add, min}, _now)
       when is_integer(min),
       do: {%{s | run: %{r | rem: max(1, r.rem + 60 * min)}}, []}

  # Navigace ovládajícího: displej v klidu podle obrazovky. Během odpočtu jen
  # na obrazovku, které odpočet patří.
  defp command(%{run: %{owner: owner}} = s, {:go, screen}, _now) do
    if @owner_screen[owner] == screen, do: {s, []}, else: {s, [{:reply, {:error, :running}}]}
  end

  defp command(%{run: %{}} = s, _cmd, _now), do: {s, []}

  # --- bez odpočtu, s otevřeným dialogem po restartu jen úprava pozice --------
  defp command(%{modal: :restart} = s, cmd, now) do
    if position_cmd?(cmd), do: command(%{s | modal: nil}, cmd, now) |> keep_modal(), else: {s, []}
  end

  defp command(s, {:go, screen}, _now), do: {go(s, screen), []}

  defp command(s, {:go, :dostrel, from}, _now) when from in [:zavod, :eliminace],
    do: {%{s | dost: %{from: from, ended: false}, idle_display: :dash}, []}

  defp command(s, :dost_again, _now), do: {put_in(s.dost.ended, false), []}

  # --- kvalifikace ------------------------------------------------------------
  defp command(%{qual: %{done: false}} = s, :start_qual, now) do
    p = qp(s)
    s = put_in(s.qual.offer_break, false)
    start_cd(s, :qual, p.spa * p.apset, :advance, p.prep, now)
  end

  defp command(%{qual: %{done: true}} = s, :qual_shootoff, now) do
    p = qp(s)
    start_cd(s, :qual, p.spa, :qso, p.prep, now, %{so: true})
  end

  defp command(s, :next_qual, _now), do: {%{reset_qual(s) | idle_display: :program}, []}
  defp command(s, :skip_break, _now), do: {put_in(s.qual.offer_break, false), []}

  defp command(s, :take_break, _now),
    do: {go(%{s | qual: %{s.qual | offer_break: false}}, :prestavka), []}

  defp command(s, :qual_toggle_phase, _now), do: {qual_toggle_phase(s), []}
  defp command(s, {:qual_step, d}, _now) when d in [-1, 1], do: {qual_step(s, d), []}

  defp command(%{qual: %{done: false}} = s, {:qual_shift, sh}, _now) when sh in ["AB", "CD"],
    do: {keep_shift(s, sh), []}

  # --- dostřel ----------------------------------------------------------------
  defp command(s, {:start_dost, secs}, now) when is_integer(secs) do
    if secs in 1..dost_max(s)//1 do
      prep = if s.dost.from == :eliminace, do: ep(s).prep, else: qp(s).prep
      start_cd(put_in(s.dost.ended, false), :dost, secs, :dost, prep, now)
    else
      {s, []}
    end
  end

  # --- přestávka --------------------------------------------------------------
  defp command(s, {:start_brk, min}, now) when is_integer(min) and min in 1..@brk_max do
    run = %{
      owner: :brk,
      stage: :run,
      rem: min * 60,
      paused: false,
      left_ms: nil,
      next_at: now + @tick
    }

    {%{s | run: run, brk: %{ended: false}}, [{:schedule_tick, run.next_at}]}
  end

  # --- eliminace --------------------------------------------------------------
  defp command(s, :start_elim, now) do
    e = ep(s)
    start_cd(s, :elim, e.apset * e.spa, :el_advance, e.prep, now)
  end

  defp command(s, :elim_shootoff, now) do
    e = ep(s)
    start_cd(s, :elim, Presets.so_arrows(e) * e.spa, :el_so, e.prep, now, %{so: true})
  end

  defp command(s, :elim_new_round, _now), do: {%{s | elim: %{phase: :match, set: 1}}, []}
  defp command(s, :elim_toggle_phase, _now), do: {elim_toggle_phase(s), []}
  defp command(s, {:elim_step, d}, _now) when d in [-1, 1], do: {elim_step(s, d), []}

  # --- finále -----------------------------------------------------------------
  defp command(s, :start_fin, now), do: start_fin(s, false, now)
  defp command(s, :fin_shootoff, now), do: start_fin(s, true, now)
  defp command(s, {:fin_starter, i}, _now) when i in [0, 1], do: {put_in(s.fin.starter, i), []}
  defp command(s, :fin_new_match, _now), do: {put_in(s.fin.set, 1), []}

  # --- předvolby --------------------------------------------------------------
  defp command(s, {:load_preset, id}, _now) do
    case Presets.find(s.presets, id) do
      %{kind: :q} ->
        {%{reset_qual(put_in(s.active.q, id)) | idle_display: :program}, []}

      %{kind: :e} ->
        {%{reset_elim(put_in(s.active.e, id)) | idle_display: :blank}, []}

      %{kind: :f} ->
        {%{put_in(s.active.f, id) | fin: %{s.fin | set: 1}, idle_display: :blank}, []}

      nil ->
        {s, [{:reply, {:error, :not_found}}]}
    end
  end

  defp command(s, {:save_preset, p}, _now), do: save_preset(s, p)
  defp command(s, {:delete_preset, id}, _now), do: delete_preset(s, id)

  defp command(s, _cmd, _now), do: {s, []}

  defp position_cmd?(cmd) do
    cmd in [:qual_toggle_phase, :elim_toggle_phase] or
      match?({k, _} when k in [:qual_step, :qual_shift, :elim_step, :fin_starter], cmd)
  end

  defp keep_modal({s, fx}), do: {%{s | modal: :restart}, fx}

  defp go(s, screen) do
    case screen do
      :zavod -> %{s | idle_display: :program}
      :eliminace -> %{s | idle_display: :blank}
      :finale -> %{s | idle_display: :blank}
      :prestavka -> %{s | brk: %{ended: false}}
      _ -> s
    end
  end

  # ===========================================================================
  # Odpočty: nástup → střelba → konec (kvalifikace, rozstřel, dostřel, eliminace)
  # ===========================================================================

  defp start_cd(s, owner, secs, on_end, prep, now, extra \\ %{}) do
    run =
      Map.merge(
        %{
          owner: owner,
          stage: :prep,
          rem: prep,
          prep_len: prep,
          secs: secs,
          on_end: on_end,
          so: false
        }
        |> base_run(now),
        extra
      )

    {%{s | run: run}, [{:beep, 2}, {:schedule_tick, run.next_at}]}
  end

  defp base_run(run, now),
    do: Map.merge(run, %{paused: false, left_ms: nil, next_at: now + @tick})

  defp tick(%{run: %{paused: false, next_at: at} = r} = s, at) do
    case r.owner do
      :brk -> tick_brk(s, r, at)
      :fin -> tick_fin(s, r, at)
      _ -> tick_cd(s, r, at)
    end
  end

  defp tick(s, _at), do: {s, []}

  # Po zobrazení 0 (3 pípnutí už zazněla) se odpočet za sekundu ukončí.
  defp tick_cd(s, %{stage: :end} = r, _at), do: {on_end(%{s | run: nil}, r.on_end), []}

  defp tick_cd(s, r, at) do
    r = %{r | rem: r.rem - 1, next_at: at + @tick}

    cond do
      r.stage == :prep and r.rem == 0 ->
        continue(s, %{r | stage: :shoot, rem: r.secs}, [{:beep, 1}])

      # 3 pípnutí přesně při změně 1 → 0 (ve stejném kroku jako displej 0)
      r.stage == :shoot and r.rem == 0 ->
        continue(s, %{r | stage: :end}, [{:beep, 3}])

      true ->
        continue(s, r, [])
    end
  end

  defp continue(s, r, fx), do: {%{s | run: r}, fx ++ [{:schedule_tick, r.next_at}]}

  defp on_end(s, :advance), do: qual_advance(s)
  defp on_end(s, :qso), do: %{s | qual: %{s.qual | qso: s.qual.qso + 1}, idle_display: :blank}
  defp on_end(s, :dost), do: %{s | dost: %{s.dost | ended: true}, idle_display: :dash}
  defp on_end(s, :el_advance), do: elim_advance(s)
  defp on_end(s, :el_so), do: %{s | idle_display: :blank}

  # Pauza = 3 pípnutí, zbývající čas do dalšího tiku se uchová i se zlomkem sekundy.
  defp pause(%{run: %{paused: false, stage: stage} = r} = s, now) when stage != :end do
    {%{s | run: %{r | paused: true, left_ms: max(r.next_at - now, 0)}},
     [{:beep, 3}, :cancel_ticks]}
  end

  defp pause(s, _now), do: {s, []}

  # Pokračování ve střelbě = 1 pípnutí od zastavené hodnoty; v nástupu = celý nástup znovu, 2 pípnutí.
  defp resume(%{run: %{paused: true, stage: :prep} = r} = s, now) do
    r = %{r | paused: false, left_ms: nil, rem: r.prep_len, next_at: now + @tick}
    {%{s | run: r}, [{:beep, 2}, {:schedule_tick, r.next_at}]}
  end

  defp resume(%{run: %{paused: true} = r} = s, now) do
    r = %{r | paused: false, left_ms: nil, next_at: now + r.left_ms}
    {%{s | run: r}, [{:beep, 1}, {:schedule_tick, r.next_at}]}
  end

  defp resume(s, _now), do: {s, []}

  # Ukončení: v nástupu = zrušení bez posunu pozice; jinak konec sady. Vždy 3 pípnutí
  # (kromě situace, kdy už zazněla při 0).
  defp end_run(%{run: %{stage: :prep} = r} = s, _now) do
    idle = %{qual: :program, elim: :blank, fin: :blank, dost: :dash}[r.owner]
    {%{s | run: nil, idle_display: idle}, [{:beep, 3}, :cancel_ticks]}
  end

  defp end_run(%{run: r} = s, _now) do
    beep = if r.stage == :end, do: [], else: [{:beep, 3}]

    s =
      case r.owner do
        :brk -> %{s | run: nil, brk: %{ended: true}, idle_display: :program}
        :fin -> fin_done(%{s | run: nil}, r)
        _ -> on_end(%{s | run: nil}, r.on_end)
      end

    {s, beep ++ [:cancel_ticks]}
  end

  # ===========================================================================
  # Přestávka: minuty, od 120 s sekundy; 120 s 1 pípnutí, 60 s 2, 0 3
  # ===========================================================================

  defp tick_brk(s, %{stage: :end}, _at),
    do: {%{s | run: nil, brk: %{ended: true}, idle_display: :program}, []}

  defp tick_brk(s, r, at) do
    r = %{r | rem: r.rem - 1, next_at: at + @tick}

    case r.rem do
      120 -> continue(s, r, [{:beep, 1}])
      60 -> continue(s, r, [{:beep, 2}])
      0 -> continue(s, %{r | stage: :end}, [{:beep, 3}])
      _ -> continue(s, r, [])
    end
  end

  # ===========================================================================
  # Finále (střídavá střelba)
  # ===========================================================================

  @doc """
  Konfigurace finálového odpočtu. Jednotlivci: každý šíp celý čas na šíp
  (`reset`), přepnutí po šípu. Týmy/mix: banka = šípů × čas na šíp, přepnutí
  po polovině šípů; v rozstřelu celá banka najednou.
  """
  def fin_cfg(f, so) do
    n = if so, do: Presets.so_arrows(f), else: f.apset

    if f.cat == :ind,
      do: %{reset: true, time: f.spa, arrows: n, chunk: 1},
      else: %{reset: false, time: n * f.spa, arrows: n, chunk: if(so, do: n, else: div(n + 1, 2))}
  end

  defp start_fin(s, so, now) do
    f = fp(s)
    cfg = fin_cfg(f, so)

    run =
      %{
        owner: :fin,
        so: so,
        stage: :prep,
        rem: f.prep,
        prep_len: f.prep,
        cfg: cfg,
        active: s.fin.starter
      }
      |> Map.merge(%{banks: [cfg.time, cfg.time], shot: [0, 0], last_switch: nil})
      |> base_run(now)

    {%{s | run: run}, [{:beep, 2}, {:schedule_tick, run.next_at}]}
  end

  defp tick_fin(s, %{stage: :end} = r, _at), do: {fin_done(%{s | run: nil}, r), []}

  defp tick_fin(s, %{stage: :prep} = r, at) do
    r = %{r | rem: r.rem - 1, next_at: at + @tick}

    if r.rem == 0,
      do: continue(s, %{r | stage: :shoot, rem: Enum.at(r.banks, r.active)}, [{:beep, 1}]),
      else: continue(s, r, [])
  end

  defp tick_fin(s, r, at) do
    r = %{r | rem: r.rem - 1, next_at: at + @tick}
    r = %{r | banks: List.replace_at(r.banks, r.active, r.rem)}

    if r.rem == 0 do
      # Vypršel čas → šíp/šípy propadají, automatické přepnutí bez signálu.
      shot = if r.cfg.reset, do: Enum.at(r.shot, r.active) + 1, else: r.cfg.arrows
      {r, fx} = fin_next(%{r | shot: List.replace_at(r.shot, r.active, shot)})
      continue(s, r, fx)
    else
      continue(s, r, [])
    end
  end

  defp fin_next(r) do
    a = r.cfg.arrows

    if Enum.all?(r.shot, &(&1 >= a)) do
      {%{r | stage: :end, rem: 0}, [{:beep, 3}]}
    else
      other = 1 - r.active
      active = if Enum.at(r.shot, other) < a, do: other, else: r.active
      banks = if r.cfg.reset, do: List.replace_at(r.banks, active, r.cfg.time), else: r.banks
      {%{r | active: active, banks: banks, rem: Enum.at(banks, active)}, []}
    end
  end

  # PŘEPNOUT: jen ve střelbě bez pauzy; ochrana proti dvojitému klepnutí 800 ms.
  defp fin_switch(%{run: %{stage: :shoot, paused: false} = r} = s, now) do
    if r.last_switch && now - r.last_switch < @switch_guard_ms do
      {s, []}
    else
      shot = min(r.cfg.arrows, Enum.at(r.shot, r.active) + r.cfg.chunk)

      r = %{
        r
        | shot: List.replace_at(r.shot, r.active, shot),
          last_switch: now,
          next_at: now + @tick
      }

      {r, fx} = fin_next(r)
      {%{s | run: r}, fx ++ [:cancel_ticks, {:schedule_tick, r.next_at}]}
    end
  end

  defp fin_switch(s, _now), do: {s, []}

  defp fin_done(s, r) do
    s = %{s | idle_display: :blank}
    if r.so, do: s, else: put_in(s.fin.set, s.fin.set + 1)
  end

  # ===========================================================================
  # Pozice kvalifikace
  # ===========================================================================

  defp reset_qual(s) do
    phase = if qp(s).t_sets > 0, do: :training, else: :qual
    %{s | qual: %{phase: phase, set: 1, period: 0, done: false, qso: 0, offer_break: false}}
  end

  @doc "Pořadí řad v sadě: 1 řada `[AB]`; 2 řady – lichá sada `[AB, CD]`, sudá `[CD, AB]`."
  def order(1, _set), do: ["AB"]
  def order(2, set) when rem(set, 2) == 1, do: ["AB", "CD"]
  def order(2, _set), do: ["CD", "AB"]

  defp q_order(s, set), do: order(qp(s).shifts, set)

  @doc "Řada, která právě střílí."
  def cur_shift(s), do: s |> q_order(s.qual.set) |> Enum.at(s.qual.period)

  defp max_set(s, :training), do: qp(s).t_sets
  defp max_set(s, :qual), do: qp(s).q_sets

  # Ponechá zvolenou řadu i po změně sady: perioda se dopočítá z (sada, řada).
  defp keep_shift(s, sh) do
    i = s |> q_order(s.qual.set) |> Enum.find_index(&(&1 == sh))
    put_in(s.qual.period, i || 0)
  end

  defp qual_advance(s) do
    p = qp(s)
    q = s.qual
    s = %{s | idle_display: :program}

    cond do
      q.period + 1 < length(q_order(s, q.set)) ->
        put_in(s.qual.period, q.period + 1)

      q.phase == :training and q.set >= p.t_sets ->
        %{s | qual: %{q | phase: :qual, set: 1, period: 0}}

      q.phase == :training ->
        %{s | qual: %{q | set: q.set + 1, period: 0}}

      q.set >= p.q_sets ->
        %{s | qual: %{q | done: true, period: 0}}

      true ->
        offer = p.brk > 0 and q.set == p.brk
        %{s | qual: %{q | set: q.set + 1, period: 0, offer_break: offer}}
    end
  end

  # Upravit pozici: přepnutí trénink ↔ kvalifikace (sada 1, řada zůstává).
  defp qual_toggle_phase(s) do
    sh = cur_shift(s) || "AB"
    q = s.qual

    phase =
      cond do
        q.phase == :training -> :qual
        qp(s).t_sets > 0 -> :training
        true -> :qual
      end

    s = %{s | qual: %{q | phase: phase, set: 1, done: false, qso: 0}}
    keep_shift(s, sh)
  end

  # Upravit pozici: sada ±1 přes hranice fází; krok zpět z „dokončeno“ ruší i rozstřel.
  defp qual_step(%{qual: %{done: true}} = s, -1) do
    q = %{s.qual | done: false, qso: 0, set: qp(s).q_sets}
    keep_shift(%{s | qual: q, idle_display: :program}, "AB")
  end

  defp qual_step(%{qual: %{done: true}} = s, _), do: s

  defp qual_step(s, d) do
    sh = cur_shift(s)
    q = s.qual
    t = qp(s).t_sets

    q =
      cond do
        d > 0 and q.set == max_set(s, q.phase) and q.phase == :training ->
          %{q | phase: :qual, set: 1}

        d > 0 and q.set == max_set(s, q.phase) ->
          %{q | done: true, period: 0}

        d < 0 and q.set == 1 and q.phase == :qual and t > 0 ->
          %{q | phase: :training, set: t}

        true ->
          %{q | set: min(max(q.set + d, 1), max_set(s, q.phase))}
      end

    s = %{s | qual: q}
    if q.done, do: s, else: keep_shift(s, sh)
  end

  # ===========================================================================
  # Pozice eliminace
  # ===========================================================================

  defp reset_elim(s) do
    phase = if ep(s).t_sets > 0, do: :training, else: :match
    %{s | elim: %{phase: phase, set: 1}}
  end

  defp elim_advance(s) do
    e = s.elim
    t = ep(s).t_sets

    e =
      if e.phase == :training and e.set >= t,
        do: %{phase: :match, set: 1},
        else: %{e | set: e.set + 1}

    %{s | elim: e, idle_display: :blank}
  end

  defp elim_toggle_phase(s) do
    phase = if s.elim.phase == :training or ep(s).t_sets == 0, do: :match, else: :training
    %{s | elim: %{phase: phase, set: 1}}
  end

  defp elim_step(s, d) do
    e = s.elim
    t = ep(s).t_sets

    e =
      cond do
        d > 0 and e.phase == :training and e.set >= t -> %{phase: :match, set: 1}
        d < 0 and e.phase == :match and e.set == 1 and t > 0 -> %{phase: :training, set: t}
        true -> %{e | set: max(1, e.set + d)}
      end

    %{s | elim: e}
  end

  # ===========================================================================
  # Předvolby
  # ===========================================================================

  @doc "Aktivní předvolba daného druhu (`:q`, `:e`, `:f`); neexistující → vestavěná výchozí."
  def active_preset(s, kind) do
    case Presets.find(s.presets, s.active[kind]) do
      %{kind: ^kind} = p -> p
      _ -> Presets.find([], @default_active[kind])
    end
  end

  defp qp(s), do: active_preset(s, :q)
  defp ep(s), do: active_preset(s, :e)
  defp fp(s), do: active_preset(s, :f)

  defp save_preset(s, p) do
    id = Map.get(p, :id)

    cond do
      Enum.any?(Presets.builtin(), &(&1.id == id)) ->
        {s, [{:reply, {:error, :builtin}}]}

      true ->
        case Presets.validate(p) do
          {:error, errors} ->
            {s, [{:reply, {:error, errors}}]}

          {:ok, p} ->
            if Enum.any?(Presets.builtin() ++ s.presets, &(&1.name == p.name and &1.id != id)),
              do: {s, [{:reply, {:error, :name_taken}}]},
              else: store_preset(s, p, id)
        end
    end
  end

  defp store_preset(s, p, id) do
    {p, presets} =
      if id && Enum.any?(s.presets, &(&1.id == id)) do
        {p, Enum.map(s.presets, &if(&1.id == id, do: p, else: &1))}
      else
        p = Map.put(p, :id, new_id(s.presets))
        {p, s.presets ++ [p]}
      end

    s = %{s | presets: presets}
    s = if s.active.q == p.id, do: reset_qual(s), else: s
    s = if s.active.e == p.id, do: reset_elim(s), else: s
    s = if s.active.f == p.id, do: put_in(s.fin.set, 1), else: s
    {s, [{:reply, {:ok, p.id}}]}
  end

  defp new_id(presets) do
    n =
      presets
      |> Enum.map(&Integer.parse(String.trim_leading(&1.id, "u")))
      |> Enum.map(fn
        {n, ""} -> n
        _ -> 0
      end)
      |> Enum.max(fn -> 0 end)

    "u#{n + 1}"
  end

  defp delete_preset(s, id) do
    case Enum.find(s.presets, &(&1.id == id)) do
      nil ->
        {s, [{:reply, {:error, :not_found}}]}

      p ->
        s = %{s | presets: Enum.reject(s.presets, &(&1.id == id))}

        s =
          cond do
            s.active[p.kind] != id -> s
            p.kind == :q -> reset_qual(put_in(s.active.q, @default_active.q))
            p.kind == :e -> reset_elim(put_in(s.active.e, @default_active.e))
            p.kind == :f -> %{put_in(s.active.f, @default_active.f) | fin: %{s.fin | set: 1}}
          end

        {s, [{:reply, :ok}]}
    end
  end

  # ===========================================================================
  # Displej a stav pro UI
  # ===========================================================================

  @doc "Maximum dostřelu = délka celé sady té části závodu, odkud byl vyvolán."
  def dost_max(s) do
    if s.dost.from == :eliminace, do: ep(s).apset * ep(s).spa, else: qp(s).spa * qp(s).apset
  end

  @doc "Co ukazuje displej (vždy 3 znaky)."
  def display_text(%{run: %{owner: :brk, rem: rem}}) when rem > 120, do: num(div(rem + 59, 60))
  def display_text(%{run: %{rem: rem}}), do: num(rem)
  def display_text(%{modal: :restart}), do: "---"
  def display_text(%{idle_display: :blank}), do: "   "
  def display_text(%{idle_display: :dash}), do: "---"

  # Pozice v kvalifikaci, např. „A 7“; po dokončení „---“, při rozstřelu zhasnuto.
  def display_text(%{qual: %{done: true, qso: qso}}), do: if(qso > 0, do: "   ", else: "---")

  def display_text(s) do
    String.first(cur_shift(s)) <> String.pad_leading(Integer.to_string(s.qual.set), 2)
  end

  defp num(n), do: n |> Integer.to_string() |> String.pad_leading(3)

  @doc "Stav pro LiveView (rozesílá se přes PubSub)."
  def view_state(s) do
    run =
      if s.run,
        do:
          Map.take(s.run, [
            :owner,
            :stage,
            :rem,
            :paused,
            :so,
            :prep_len,
            :cfg,
            :active,
            :banks,
            :shot
          ])

    %{
      presets: s.presets,
      active: s.active,
      qual: s.qual,
      shift: if(s.qual.done, do: nil, else: cur_shift(s)),
      elim: s.elim,
      fin: s.fin,
      dost: Map.put(s.dost, :max, dost_max(s)),
      brk: s.brk,
      run: run,
      idle_display: s.idle_display,
      modal: s.modal,
      started: started?(s),
      display: display_text(s)
    }
  end
end
