defmodule ArclockWeb.Screens do
  @moduledoc """
  Obrazovky a dialogy časomíry jako funkční komponenty. Převod funkcí `scr*`,
  `modal*`, `mirror`, `posEditor` z prototypu `docs/wireframes.html`.

  Komponenty dostávají přiřazení z `ArclockWeb.ClockLive` (`view` = stav závodu
  ze serveru, `qp`/`ep`/`fp` = aktivní předvolby a lokální stav okna).
  """
  use ArclockWeb, :html
  import ArclockWeb.Texts
  alias Arclock.Presets
  alias Arclock.Race.Core

  @nav [
    {:zavod, "◎", "Závod"},
    {:prestavka, "☕", "Přestávka"},
    {:eliminace, "⚔", "Eliminace"},
    {:finale, "🏆", "Finále"},
    {:predvolby, "☰", "Předvolby"},
    {:nastaveni, "⚙", "Nastavení"}
  ]
  @view_screens [:zavod, :prestavka, :eliminace, :finale]
  @owner_screen %{qual: :zavod, dost: :dostrel, brk: :prestavka, elim: :eliminace, fin: :finale}

  def view_screens, do: @view_screens
  def owner_screen(owner), do: @owner_screen[owner]

  # Pole editoru: {klíč, popis, nápověda, krok, min, max}
  @q_fields [
    {:spa, "Sekund na šíp", nil, 5, 1, 300},
    {:apset, "Šípů v sadě", nil, 1, 1, 12},
    {:t_sets, "Tréninkových sad před kvalifikací", "0 = bez tréninku", 1, 0, 10},
    {:q_sets, "Kvalifikačních sad", nil, 1, 1, 40},
    {:brk, "Nabídnout přestávku po sadě", "0 = nenabízet", 1, 0, 40},
    {:prep, "Doba nástupu [s]", nil, 1, 5, 30}
  ]
  @e_fields [
    {:spa, "Sekund na šíp", nil, 5, 1, 300},
    {:apset, "Šípů v sadě", nil, 1, 1, 12},
    {:t_sets, "Tréninkových sad", "0 = bez tréninku", 1, 0, 10},
    {:prep, "Doba nástupu [s]", nil, 1, 5, 30}
  ]
  @f_fields [
    {:spa, "Sekund na šíp", nil, 5, 1, 300},
    {:apset, "Šípů v sadě", "na jednu stranu", 1, 1, 12},
    {:prep, "Doba nástupu [s]", nil, 1, 5, 30}
  ]

  def fields(:q), do: @q_fields
  def fields(:e), do: @e_fields
  def fields(:f), do: @f_fields

  # ===========================================================================
  # Rám: stavový řádek a navigace
  # ===========================================================================

  attr :hw_display, :string, required: true
  attr :beep, :any, default: nil
  attr :big, :boolean, default: false

  @doc "Zrcadlo displeje: přesně to, co svítí na časomíře (zhasnuté segmenty jako „8“)."
  def mirror(assigns) do
    assigns = assign(assigns, :cells, String.graphemes(assigns.hw_display || "   "))

    ~H"""
    <div class={["mirror", @big && "big"]}>
      <div class="digits">
        <span :for={c <- @cells} class="cell"><i>8</i><b>{if c == " ", do: "", else: c}</b></span>
      </div>
      <span :if={@beep} class="beep">♪×{@beep}</span>
    </div>
    """
  end

  def status_bar(assigns) do
    r = assigns.view.run
    dost_from_elim = assigns.screen == :dostrel and assigns.view.dost.from == :eliminace
    in_elim = if(r, do: r.owner == :elim, else: assigns.screen == :eliminace) or dost_from_elim
    in_fin = if r, do: r.owner == :fin, else: assigns.screen == :finale

    p =
      cond do
        in_elim -> assigns.ep
        in_fin -> assigns.fp
        true -> assigns.qp
      end

    act =
      case r do
        nil -> "Klid"
        %{owner: :qual} -> "Běží: " <> pos_text(assigns.view, assigns.qp)
        %{owner: :dost} -> "Běží: dostřel"
        %{owner: :brk} -> "Běží: přestávka"
        %{owner: :elim, so: true} -> "Běží: rozstřel"
        %{owner: :elim} -> "Běží: " <> el_pos_text(assigns.view)
        %{owner: :fin} -> "Běží: finále"
      end

    assigns = assign(assigns, p: p, act: act)

    ~H"""
    <div id="status">
      <.mirror hw_display={@hw_display} beep={@beep} />
      <div class="info">
        <div class="t">{@p.name}</div>
        <div class="s">{@act}</div>
      </div>
      <div class="conn">
        <span class="ok">● spojeno</span><span class="lost">● spojení přerušeno</span>
        <button
          :if={@operator}
          id="role"
          class="role op"
          phx-click="go"
          phx-value-s="nastaveni"
        >
          🔓 Ovládání
        </button>
        <button :if={!@operator} id="role" class="role" phx-click="pinopen">🔒 Sledování</button>
      </div>
    </div>
    """
  end

  def nav(assigns) do
    r = assigns.view.run

    items =
      for {k, ic, l} <- @nav, assigns.operator or k in @view_screens do
        on = assigns.screen == k or (k == :predvolby and assigns.screen == :editor)
        locked = assigns.operator and r != nil and owner_screen(r.owner) != k
        %{k: k, ic: ic, l: l, on: on, locked: locked}
      end

    assigns = assign(assigns, :items, items)

    ~H"""
    <nav id="nav">
      <button
        :for={i <- @items}
        id={"nav-#{i.k}"}
        class={[i.on && "on", i.locked && "locked"]}
        phx-click="go"
        phx-value-s={i.k}
      >
        <span class="ic">{i.ic}</span>{i.l}
      </button>
    </nav>
    """
  end

  # ===========================================================================
  # Společné části
  # ===========================================================================

  attr :run, :map, required: true
  attr :end_label, :string, required: true

  def run_buttons(assigns) do
    ~H"""
    <div class="row" style="margin-bottom:18px">
      <button class="btn grow" phx-click="pause">
        {if @run.paused, do: "▶ Pokračovat", else: "⏸ Pauza"}
      </button>
      <button class="btn danger grow" phx-click="endcd">■ {@end_label}</button>
    </div>
    """
  end

  def pos_editor(assigns) do
    p = assigns.qp
    q = assigns.view.qual
    dis = assigns.view.run != nil
    assigns = assign(assigns, p: p, q: q, dis: dis, no_t: p.t_sets == 0)

    ~H"""
    <div class="pos">
      <div class="prow">
        <span>Fáze</span>
        <button phx-click="pos-ph" disabled={@dis or @no_t}>◀</button>
        <span class="v">{phase_name(@q.phase)}</span>
        <button phx-click="pos-ph" disabled={@dis or @no_t}>▶</button>
      </div>
      <div class="prow">
        <span>Sada</span>
        <button phx-click="pos-set" phx-value-d="-1" disabled={@dis}>◀</button>
        <span class="v">{if @q.done, do: "hotovo", else: @q.set}</span>
        <button phx-click="pos-set" phx-value-d="1" disabled={@dis}>▶</button>
      </div>
      <div :if={@p.shifts == 2} class="prow">
        <span>Řada</span>
        <div class="seg shift-seg">
          <button
            :for={x <- ["AB", "CD"]}
            class={(!@q.done and @view.shift == x) && "on"}
            phx-click="pos-shift"
            phx-value-v={x}
            disabled={@dis or @q.done}
          >
            {x}
          </button>
        </div>
      </div>
    </div>
    """
  end

  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :val, :any, required: true
  attr :event, :string, required: true
  attr :key, :any, default: nil
  attr :step, :integer, required: true
  attr :can_down, :boolean, required: true
  attr :can_up, :boolean, required: true

  def stepper(assigns) do
    ~H"""
    <div class="stepper">
      <div class="lbl">{@label}<small :if={@hint}>{@hint}</small></div>
      <div class="ctl">
        <button phx-click={@event} phx-value-k={@key} phx-value-d={-@step} disabled={!@can_down}>−</button>
        <span class="val">{@val}</span>
        <button phx-click={@event} phx-value-k={@key} phx-value-d={@step} disabled={!@can_up}>+</button>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Závod
  # ===========================================================================

  def zavod(assigns) do
    v = assigns.view
    r = if v.run && v.run.owner == :qual, do: v.run
    q = v.qual

    title =
      cond do
        qual_so?(v) -> "Rozstřel"
        q.done -> "Kvalifikace dokončena"
        true -> phase_name(q.phase)
      end

    assigns = assign(assigns, r: r, q: q, title: title, any_run: v.run != nil)

    ~H"""
    <h1>{@title}</h1>
    <p class="sub">{pos_text(@view, @qp)}</p>
    <div class="wide-2">
      <div>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} big /></div>
        <div class="status-line">{stage_text(@r)}</div>
      </div>
      <div>
        <div :if={@q.offer_break and !@r} class="card warn">
          <div class="ttl">Po {@qp.brk}. sadě je naplánovaná přestávka</div>
          <div class="row" style="margin-top:18px">
            <button class="btn primary grow" phx-click="gobrk">Nastavit přestávku</button>
            <button class="btn grow" phx-click="skipbrk">Přeskočit</button>
          </div>
        </div>
        <.run_buttons
          :if={@r}
          run={@r}
          end_label={if @r.so, do: "Ukončit rozstřel", else: "Ukončit sadu"}
        />
        <button :if={!@r and !@q.done} class="btn primary huge" phx-click="startq" disabled={@any_run}>
          START
        </button>
        <div class="row" style="margin-top:18px">
          <button class="btn grow" phx-click="dost" disabled={@any_run}>↺ Dostřel</button>
        </div>
        <div class="row" style="margin-top:18px">
          <button class="btn grow" phx-click="qso" disabled={@any_run or !@q.done}>Rozstřel</button>
        </div>
        <%= if @q.done and !@r do %>
          <div class="row" style="margin-top:18px">
            <button class="btn grow" phx-click="go" phx-value-s="eliminace">Eliminace</button>
            <button class="btn grow" phx-click="go" phx-value-s="finale">Finále</button>
          </div>
          <div class="row" style="margin-top:18px">
            <button class="btn grow" phx-click="nextq">Další kvalifikace</button>
          </div>
        <% end %>
        <button class="toggle pos-toggle" phx-click="postog" disabled={@any_run}>
          {if @pos_open, do: "▾", else: "▸"} Upravit pozici
        </button>
        <.pos_editor :if={@pos_open and !@any_run} {assigns} />
        <p class="note">Předvolba: <b>{@qp.name}</b> · {summary(@qp, false)}</p>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Dostřel
  # ===========================================================================

  @doc "Rychlé volby dostřelu: 1 … n šípů × čas na šíp (sada části závodu `from`)."
  def dost_quick(from, qp, ep) do
    p = if from == :eliminace, do: ep, else: qp
    n = p.apset
    total = p.apset * p.spa
    for i <- 1..n, do: round(total * i / n)
  end

  def dostrel(assigns) do
    v = assigns.view
    r = if v.run && v.run.owner == :dost, do: v.run
    from = %{zavod: "Závod", eliminace: "Eliminace"}[v.dost.from]
    mx = v.dost.max
    secs = assigns.dost_secs
    ok = is_integer(secs) and secs >= 1 and secs <= mx

    assigns =
      assign(assigns,
        r: r,
        from: from,
        mx: mx,
        secs: secs,
        ok: ok,
        quick: dost_quick(v.dost.from, assigns.qp, assigns.ep)
      )

    ~H"""
    <h1>Dostřel</h1>
    <p class="sub">Vyvoláno z: {@from}. Pozice programu se nemění.</p>
    <div class="wide-2">
      <div>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} big /></div>
        <div class="status-line">{stage_text(@r)}</div>
      </div>
      <div>
        <%= cond do %>
          <% @r -> %>
            <.run_buttons run={@r} end_label="Ukončit dostřel" />
          <% @view.dost.ended -> %>
            <div class="card">
              <div class="ttl">Dostřel skončil</div>
            </div>
            <div class="row">
              <button class="btn grow" phx-click="dostagain">Další dostřel</button>
              <button class="btn primary grow" phx-click="dostback">← Zpět: {@from}</button>
            </div>
          <% true -> %>
            <h2>Čas na dostřel (sekundy)</h2>
            <div class="seg quick">
              <button
                :for={q <- @quick}
                class={@secs == q && "on"}
                phx-click="dostset"
                phx-value-v={q}
              >
                {q}
              </button>
            </div>
            <div class="stepper">
              <div class="lbl">Vlastní čas<small>max {@mx} s</small></div>
              <form class="ctl" id="dost-form" phx-change="dostin" phx-submit="dostgo">
                <button
                  type="button"
                  phx-click="doststep"
                  phx-value-d="-5"
                  disabled={!(is_integer(@secs) and @secs > 1)}
                >−</button>
                <input
                  id="dostin"
                  name="secs"
                  class="numin"
                  type="number"
                  inputmode="numeric"
                  min="1"
                  max={@mx}
                  value={@secs}
                />
                <button
                  type="button"
                  phx-click="doststep"
                  phx-value-d="5"
                  disabled={!(is_integer(@secs) and @secs < @mx)}
                >+</button>
              </form>
            </div>
            <div id="dosterr" class="err">{if @ok, do: "", else: "Zadej 1 až #{@mx} s."}</div>
            <button class="btn primary huge" id="dostgo" phx-click="dostgo" disabled={!@ok}>START</button>
            <button class="btn full" phx-click="dostback">← Zpět: {@from}</button>
        <% end %>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Přestávka
  # ===========================================================================

  @brk_max 999
  def brk_max, do: @brk_max

  def prestavka(assigns) do
    v = assigns.view
    r = if v.run && v.run.owner == :brk, do: v.run
    min = assigns.brk_min
    ok = is_integer(min) and min >= 1 and min <= @brk_max
    assigns = assign(assigns, r: r, min: min, ok: ok, brk_max: @brk_max)

    ~H"""
    <h1>Přestávka</h1>
    <p class="sub">Délku určuje ředitel závodu nebo rozhodčí.</p>
    <div class="wide-2">
      <div>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} big /></div>
        <div :if={@r} class="status-line">
          {if @r.paused, do: "POZASTAVENO – ", else: ""}zbývá {mmss(@r.rem)}
        </div>
      </div>
      <div>
        <%= cond do %>
          <% @r -> %>
            <div class="row">
              <button class="btn grow" phx-click="brkadd" phx-value-d="-1">−1 min</button>
              <button class="btn grow" phx-click="brkadd" phx-value-d="1">+1 min</button>
            </div>
            <button class="btn danger full" style="margin-top:18px" phx-click="endcd">
              ■ Ukončit přestávku
            </button>
          <% @view.brk.ended -> %>
            <div class="card">
              <div class="ttl">Přestávka skončila</div>
              <div class="muted">Displej ukazuje další řadu a sadu.</div>
            </div>
            <button class="btn primary full" phx-click="go" phx-value-s="zavod">← Zpět na Závod</button>
          <% true -> %>
            <h2>Délka přestávky (minuty)</h2>
            <div class="seg quick">
              <button
                :for={{m, l} <- [{10, "10"}, {15, "15"}, {20, "20"}, {60, "1h"}]}
                class={@min == m && "on"}
                phx-click="brkset"
                phx-value-v={m}
              >
                {l}
              </button>
            </div>
            <div class="stepper">
              <div class="lbl">Vlastní délka</div>
              <form class="ctl" id="brk-form" phx-change="brkin" phx-submit="brkgo">
                <button
                  type="button"
                  phx-click="brkstep"
                  phx-value-d="-1"
                  disabled={!(is_integer(@min) and @min > 1)}
                >−</button>
                <input
                  id="brkin"
                  name="min"
                  class="numin"
                  type="number"
                  inputmode="numeric"
                  min="1"
                  max={@brk_max}
                  value={@min}
                />
                <button
                  type="button"
                  phx-click="brkstep"
                  phx-value-d="1"
                  disabled={!(is_integer(@min) and @min < @brk_max)}
                >+</button>
              </form>
            </div>
            <div id="brkerr" class="err">{if @ok, do: "", else: "Zadej 1 až #{@brk_max} min."}</div>
            <button class="btn primary huge" id="brkgo" phx-click="brkgo" disabled={!@ok}>
              START PŘESTÁVKY
            </button>
        <% end %>
        <div class="note">
          Displej: minuty do konce → při 2:00 <b>1×</b>
          pípnutí a přechod na sekundy → při 1:00 <b>2×</b>
          → při 0 <b>3×</b>.
        </div>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Eliminace
  # ===========================================================================

  def el_pos_editor(assigns) do
    assigns = assign(assigns, dis: assigns.view.run != nil, no_t: assigns.ep.t_sets == 0)

    ~H"""
    <div class="pos">
      <div class="prow">
        <span>Fáze</span>
        <button phx-click="epos-ph" disabled={@dis or @no_t}>◀</button>
        <span class="v">{el_phase_name(@view.elim.phase)}</span>
        <button phx-click="epos-ph" disabled={@dis or @no_t}>▶</button>
      </div>
      <div class="prow">
        <span>Sada</span>
        <button phx-click="epos-set" phx-value-d="-1" disabled={@dis}>◀</button>
        <span class="v">{@view.elim.set}</span>
        <button phx-click="epos-set" phx-value-d="1" disabled={@dis}>▶</button>
      </div>
    </div>
    """
  end

  def eliminace(assigns) do
    v = assigns.view
    r = if v.run && v.run.owner == :elim, do: v.run
    assigns = assign(assigns, r: r, any_run: v.run != nil, match: v.elim.phase == :match)

    ~H"""
    <h1>Eliminace – {cat_name(@ep.cat)}</h1>
    <p class="sub">{if @r && @r.so, do: "Rozstřel", else: el_pos_text(@view)}</p>
    <div class="wide-2">
      <div>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} big /></div>
        <div class="status-line">{stage_text(@r)}</div>
      </div>
      <div>
        <.run_buttons
          :if={@r}
          run={@r}
          end_label={if @r.so, do: "Ukončit rozstřel", else: "Ukončit sadu"}
        />
        <button :if={!@r} class="btn primary huge" phx-click="elgo" disabled={@any_run}>START</button>
        <div :if={@match} class="row" style="margin-top:18px">
          <button class="btn grow" phx-click="elso" disabled={@any_run}>Rozstřel</button>
          <button class="btn grow" phx-click="elnew" disabled={@any_run}>Další kolo</button>
        </div>
        <div class="row" style="margin-top:18px">
          <button class="btn grow" phx-click="dost" disabled={@any_run}>↺ Dostřel</button>
        </div>
        <button class="toggle pos-toggle" phx-click="epostog" disabled={@any_run}>
          {if @el_pos_open, do: "▾", else: "▸"} Upravit pozici
        </button>
        <.el_pos_editor :if={@el_pos_open and !@any_run} {assigns} />
        <p class="note">Předvolba: <b>{@ep.name}</b> · {summary(@ep)}</p>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Finále
  # ===========================================================================

  def finale(assigns) do
    v = assigns.view
    r = if v.run && v.run.owner == :fin, do: v.run
    cfg = if r, do: r.cfg, else: Core.fin_cfg(assigns.fp, false)

    sides =
      for i <- [0, 1] do
        act = r != nil and r.stage == :shoot and r.active == i

        # Jednotlivci: čekající strana má na další šíp vždy celý čas; týmy a mix: zbytek banky.
        t =
          cond do
            r == nil -> cfg.time
            cfg.reset and not act -> if Enum.at(r.shot, i) < cfg.arrows, do: cfg.time, else: 0
            true -> Enum.at(r.banks, i)
          end

        %{i: i, act: act, t: t, shot: if(r, do: Enum.at(r.shot, i), else: 0)}
      end

    assigns = assign(assigns, r: r, cfg: cfg, sides: sides, any_run: v.run != nil)

    ~H"""
    <h1>Finále – {cat_name(@fp.cat)}</h1>
    <p class="sub">{if @r && @r.so, do: "Rozstřel", else: "Sada #{@view.fin.set}"}</p>
    <div class="wide-2">
      <div>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} big /></div>
        <div class="status-line">{stage_text(@r)}</div>
        <div class="sides">
          <div :for={s <- @sides} class={["side", s.act && "act"]}>
            <div class="nm">Strana {s.i + 1}{if s.act, do: " ▶"}</div>
            <div class="tm">{mmss(s.t)}</div>
            <div class="ar">šípy {s.shot} / {@cfg.arrows}</div>
          </div>
        </div>
      </div>
      <div>
        <%= if !@r do %>
          <div class="row" style="margin-bottom:18px">
            <span>Začíná:</span>
            <div class="seg grow" style="margin:0">
              <button
                :for={i <- [0, 1]}
                class={@view.fin.starter == i && "on"}
                phx-click="fistart"
                phx-value-v={i}
                disabled={@any_run}
              >
                Strana {i + 1}
              </button>
            </div>
          </div>
          <button class="btn primary huge" phx-click="figo" disabled={@any_run}>START</button>
          <div class="row">
            <button class="btn grow" phx-click="fiso" disabled={@any_run}>Rozstřel</button>
            <button class="btn grow" phx-click="finew" disabled={@any_run}>Další zápas</button>
          </div>
        <% else %>
          <button
            class="btn primary huge"
            id="fisw"
            phx-click="fisw"
            disabled={@r.stage != :shoot or @r.paused}
          >
            PŘEPNOUT ⇄
          </button>
          <.run_buttons run={@r} end_label={if @r.so, do: "Ukončit rozstřel", else: "Ukončit sadu"} />
        <% end %>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Předvolby a editor
  # ===========================================================================

  def predvolby(assigns) do
    ~H"""
    <h1>Předvolby</h1>
    <p class="sub">Po startu časomíry se načtou naposledy použité předvolby.</p>
    <div class="cols">
      <div>
        <h2>Kvalifikace</h2><.preset_cards kind={:q} {assigns} />
      </div>
      <div>
        <h2>Eliminace</h2><.preset_cards kind={:e} {assigns} />
      </div>
      <div>
        <h2>Finále</h2><.preset_cards kind={:f} {assigns} />
      </div>
    </div>
    """
  end

  def preset_cards(assigns) do
    kind = assigns.kind

    cards =
      for p <- Presets.builtin() ++ assigns.view.presets, p.kind == kind do
        %{p: p, act: assigns.view.active[kind] == p.id, open: assigns.p_open == p.id}
      end

    assigns = assign(assigns, cards: cards, load_confirm: load_confirm(assigns, kind))

    ~H"""
    <div
      :for={c <- @cards}
      id={"preset-#{c.p.id}"}
      class={["card pcard", c.p.builtin && "builtin", c.act && "hl", c.open && "open"]}
    >
      <button class="pitem" phx-click="popen" phx-value-id={c.p.id}>
        <span class="pname"><span :if={c.p.builtin} class="lock">🔒</span> {c.p.name}</span>
        <span class="pinfo">{short_info(c.p)}</span>
        <span class="pfull">{summary_nbsp(c.p)}</span>
        <span class="chev">{if c.open, do: "▾", else: "▸"}</span>
      </button>
      <div class="pbtns">
        <button
          :if={!c.act}
          class="btn primary b-load"
          phx-click="pload"
          phx-value-id={c.p.id}
          data-confirm={@load_confirm}
        >
          Načíst
        </button>
        <button :if={!c.p.builtin} class="btn b-edit" phx-click="pedit" phx-value-id={c.p.id}>Upravit</button>
        <button class="btn b-dup" phx-click="pdup" phx-value-id={c.p.id}>Duplikovat</button>
        <button
          :if={!c.p.builtin and !c.act}
          class="btn danger b-del"
          phx-click="pdel"
          phx-value-id={c.p.id}
          data-confirm={"Smazat předvolbu „#{c.p.name}“?"}
        >
          Smazat
        </button>
      </div>
    </div>
    <button class="btn full" phx-click="pnew" phx-value-k={@kind}>+ Nová předvolba</button>
    """
  end

  # Potvrzení načtení, je-li daná část závodu rozběhnutá (jako v prototypu).
  defp load_confirm(assigns, :q) do
    q = assigns.view.qual

    mid =
      not q.done and (q.set > 1 or q.period > 0 or (q.phase == :qual and assigns.qp.t_sets > 0))

    if mid,
      do: "Závod je rozběhnutý. Načtením jiné předvolby začne program od začátku. Pokračovat?"
  end

  defp load_confirm(assigns, :e) do
    e = assigns.view.elim
    mid = (e.phase == :match and assigns.ep.t_sets > 0) or e.set > 1

    if mid,
      do:
        "Eliminace jsou rozběhnuté. Načtením jiné předvolby začne program eliminací od začátku. Pokračovat?"
  end

  defp load_confirm(assigns, :f) do
    if assigns.view.fin.set > 1,
      do: "Finále je rozběhnuté. Načtením jiné předvolby začne počítání sad od 1. Pokračovat?"
  end

  def editor(assigns) do
    e = assigns.edit
    kind_name = %{q: "kvalifikace", e: "eliminace", f: "finále"}[e.kind]

    title =
      if e.kind == :q,
        do: if(e.id, do: "Upravit předvolbu kvalifikace", else: "Nová předvolba kvalifikace"),
        else: "#{if e.id, do: "Upravit", else: "Nová"} předvolba #{kind_name}"

    placeholder =
      case e.kind do
        :q -> "např. Halové MČR 2027"
        :e -> "např. Eliminace jednotlivců – para"
        :f -> "např. Finále jednotlivců – para"
      end

    order =
      if e.kind == :q and e.shifts == 2,
        do:
          for(
            i <- 1..min(4, max(e.t_sets, e.q_sets)),
            do:
              "sada #{String.pad_leading("#{i}", 2)}: #{if rem(i, 2) == 1, do: "AB → CD", else: "CD → AB"}"
          )

    assigns = assign(assigns, e: e, title: title, placeholder: placeholder, order: order)

    ~H"""
    <h1>{@title}</h1>
    <div class="wide-2">
      <div>
        <h2>Název</h2>
        <form id="ename-form" phx-change="ename" phx-submit="esave">
          <input
            type="text"
            id="ename"
            name="name"
            value={@e.name}
            placeholder={@placeholder}
            autocomplete="off"
          />
        </form>
        <%= if @e.kind == :q do %>
          <h2>Počet řad</h2>
          <div class="seg">
            <button class={@e.shifts == 1 && "on"} phx-click="eshift" phx-value-v="1">1 řada</button>
            <button class={@e.shifts == 2 && "on"} phx-click="eshift" phx-value-v="2">2 řady (AB / CD)</button>
          </div>
          <h2>Kvalifikace</h2>
        <% else %>
          <h2>Kategorie</h2>
          <div class="seg">
            <button :for={c <- cats()} class={@e.cat == c && "on"} phx-click="ecat" phx-value-v={c}>
              {cat_name(c)}
            </button>
          </div>
        <% end %>
        <.stepper
          :for={{k, l, h, st, mn, mx} <- fields(@e.kind)}
          label={l}
          hint={h}
          val={Map.fetch!(@e, k)}
          event="estep"
          key={k}
          step={st}
          can_down={Map.fetch!(@e, k) > mn}
          can_up={Map.fetch!(@e, k) < mx}
        />
      </div>
      <div>
        <div class="card">
          <div class="ttl">Souhrn</div>
          <div class="muted" style="font-size:13px">{summary(%{@e | name: @e.name || ""})}</div>
        </div>
        <%= if @order do %>
          <h2>Pořadí řad</h2>
          <div class="order">
            <%= for l <- @order do %>
              {l}<br />
            <% end %>…
          </div>
        <% end %>
        <div class="row" style="margin-top:16px">
          <button class="btn grow" phx-click="ecancel">Zrušit</button>
          <button class="btn primary grow" phx-click="esave">Uložit</button>
        </div>
      </div>
    </div>
    """
  end

  # ===========================================================================
  # Nastavení
  # ===========================================================================

  def nastaveni(assigns) do
    {tone, gap} = assigns.beep_cfg
    n = assigns.pin_new
    pin_ok = Arclock.Settings.valid_pin?(n.a) and n.a == n.b

    assigns =
      assign(assigns,
        tone: tone,
        gap: gap,
        pin_ok: pin_ok,
        pin_err: (n.a != "" or n.b != "") and not pin_ok
      )

    ~H"""
    <h1>Nastavení a servis</h1>
    <div class="set-cols">
      <section>
        <h2>Bzučák</h2>
        <div class="seg" id="buz-mute">
          <button class={!@buzzer_muted && "on"} phx-click="buzmute" phx-value-v="0">🔊 Zapnutý</button>
          <button class={@buzzer_muted && "on"} phx-click="buzmute" phx-value-v="1">🔇 Vypnutý</button>
        </div>
        <p class="note">
          Vypnutí je jen pro zkoušení (např. doma). Neukládá se – po restartu časomíry
          je bzučák vždy zapnutý. Displej i odpočet běží normálně; pípání lze
          poslouchat v prohlížeči (zaškrtávátko níže).
        </p>
        <.stepper
          label="Délka tónu"
          hint="ms"
          val={@tone}
          event="cfgstep"
          key="tone"
          step={50}
          can_down={@tone > 100}
          can_up={@tone < 2000}
        />
        <.stepper
          label="Mezera mezi pípnutími"
          hint="ms"
          val={@gap}
          event="cfgstep"
          key="gap"
          step={50}
          can_down={@gap > 100}
          can_up={@gap < 2000}
        />
        <div class="row" style="margin-top:12px">
          <button :for={i <- 1..3} class="btn grow" phx-click="tbeep" phx-value-v={i}>{i}×</button>
        </div>
        <div class="row" style="margin-top:12px">
          <button class="btn grow" phx-click="cfgdef" disabled={@tone == 600 and @gap == 400}>
            Výchozí hodnoty (600 / 400 ms)
          </button>
        </div>
        <p class="note">Změna platí okamžitě a uloží se do časomíry.</p>
        <label class="sound" id="sound-wrap" phx-update="ignore">
          <input type="checkbox" id="sound" phx-hook="Sound" /> Pípání přehrávat i v tomto zařízení
        </label>
      </section>

      <section>
        <h2>Test displeje</h2>
        <div class="mirror-wrap"><.mirror hw_display={@hw_display} beep={@beep} /></div>
        <button class="btn full" phx-click="tdisp">Projít všechny znaky</button>
      </section>

      <section>
        <h2>Přístup – PIN</h2>
        <form id="pin-form" class="pinform" phx-change="pinnew" phx-submit="pinsave">
          <label>Nový PIN<input
            id="pin1"
            name="a"
            class="numin pinin"
            type="password"
            inputmode="numeric"
            maxlength="8"
            autocomplete="off"
            value={@pin_new.a}
          /></label>
          <label>Nový PIN znovu<input
            id="pin2"
            name="b"
            class="numin pinin"
            type="password"
            inputmode="numeric"
            maxlength="8"
            autocomplete="off"
            value={@pin_new.b}
          /></label>
        </form>
        <div id="pinerr" class="err">
          {if @pin_err, do: "PIN musí mít 4–8 číslic a obě pole se musí shodovat.", else: ""}
        </div>
        <div class="row">
          <button class="btn primary grow" id="pinsave" phx-click="pinsave" disabled={!@pin_ok}>Uložit nový PIN</button>
        </div>
        <div class="row" style="margin-top:12px">
          <button class="btn grow" phx-click="pinlogout">🔒 Přestat ovládat (jen sledovat)</button>
        </div>
      </section>

      <section><.wifi wifi={@wifi} /></section>

      <section>
        <h2>Systém</h2>
        <div class="card">
          <div class="kv">
            <span>Verze</span><span>gen3 {@version}</span>
            <span>Adresa</span><span>http://192.168.4.1</span>
            <span>Wi-Fi</span><span>ArcheryClock</span>
            <span>Připojeno</span><span>{@clients.op} ovládá, {@clients.viewers} sleduje</span>
          </div>
        </div>
      </section>
    </div>
    """
  end

  attr :wifi, :map, required: true

  defp wifi(assigns) do
    w = assigns.wifi

    active =
      cond do
        w.active == nil -> "nevysílá – není žádné Wi-Fi rozhraní"
        w.active_usb -> "USB adaptér s anténou (#{w.active})"
        true -> "vestavěná Wi-Fi Raspberry Pi (#{w.active})"
      end

    assigns = assign(assigns, w: w, active: active)

    ~H"""
    <h2>Wi-Fi časomíry</h2>
    <div class="seg" id="wifi-mode">
      <button class={@w.mode == :auto && "on"} phx-click="wifimode" phx-value-v="auto">
        Automaticky
      </button>
      <button class={@w.mode == :builtin && "on"} phx-click="wifimode" phx-value-v="builtin">
        Jen vestavěná
      </button>
    </div>
    <div class="card">
      <div class="kv">
        <span>Vysílá</span><span id="wifi-active">{@active}</span>
        <span>USB adaptér</span><span>{if @w.usb_present, do: "připojen", else: "nepřipojen"}</span>
      </div>
    </div>
    <p :if={@w.pending} class="note" id="wifi-pending">
      <b>USB adaptér je připojen – časomíra na něj přepne po skončení odpočtu.</b>
    </p>
    <p class="note">
      <b>Automaticky:</b> vysílá USB adaptér s anténou, a když chybí nebo se vytáhne,
      vestavěná Wi-Fi. <b>Jen vestavěná:</b> pro případ poškozené antény nebo
      adaptéru, který je připojený, ale nefunguje. Přepnutí přeruší spojení všech
      zařízení asi na 5–15 s; odpočet a displej běží dál.
    </p>
    """
  end

  # ===========================================================================
  # Sledující a dialogy
  # ===========================================================================

  def viewer_bar(assigns) do
    ~H"""
    <div class="viewer-bar">
      <div class="ttl">Jen sledování</div>
      <p class="muted">Časomíru může ovládat jen ten, kdo zadá PIN.</p>
      <button class="btn primary full vo" phx-click="pinopen">🔓 Ovládat – zadat PIN</button>
    </div>
    """
  end

  def modal_pin(assigns) do
    p = assigns.pin_in
    locked = assigns.pin_locked
    dots = for i <- 0..(max(4, String.length(p.v)) - 1), do: i < String.length(p.v)
    keys = ~w(1 2 3 4 5 6 7 8 9 ⌫ 0 OK)
    assigns = assign(assigns, dots: dots, keys: keys, locked: locked, len: String.length(p.v))

    ~H"""
    <div class="box pinbox" id="pin-modal">
      <h1>Zadejte PIN</h1>
      <p class="sub">Po zadání PINu můžete časomíru ovládat.</p>
      <div class="pindots"><span :for={on <- @dots} class={on && "on"}></span></div>
      <div class="err">
        {if @locked, do: "Příliš mnoho pokusů – zkuste to za 30 s.", else: @pin_in.err}
      </div>
      <div class="pinpad">
        <button
          :for={k <- @keys}
          class={k == "OK" && "ok"}
          phx-click="pinkey"
          phx-value-k={k}
          disabled={@locked or (k == "OK" and @len < 4)}
        >
          {k}
        </button>
      </div>
      <button class="btn full" phx-click="pinclose">Zrušit – jen sledovat</button>
    </div>
    """
  end

  def modal_restart(assigns) do
    ~H"""
    <div class="box" id="restart-modal">
      <h1>Závod byl přerušen</h1>
      <p class="sub">Časomíra byla restartována. Displej ukazuje <b>---</b> do potvrzení.</p>
      <div class="kv">
        <span>Předvolba</span><span>{@qp.name}</span>
        <span>Pozice</span><span>{pos_text(@view, @qp)}</span>
      </div>
      <p class="muted" style="margin:12px 0 0">Zkontroluj a případně oprav pozici:</p>
      <.pos_editor {assigns} />
      <div class="row" style="margin-top:12px">
        <button class="btn grow" phx-click="rsfresh" data-confirm="Začít závod od začátku?">Začít znovu</button>
        <button class="btn primary grow" phx-click="rsok">Pokračovat</button>
      </div>
    </div>
    """
  end
end
