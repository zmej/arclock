defmodule ArclockWeb.ClockLive do
  @moduledoc """
  Hlavní (a jediná) stránka časomíry.

  * Stav závodu drží `Arclock.Race.Server`; LiveView ho jen zobrazuje (`view`)
    a posílá povely. Všechna zařízení tak vidí stejný stav.
  * Lokální je jen to, co patří jednomu oknu: obrazovka, rozepsaný editor,
    zadávaný PIN, rozbalené „Upravit pozici“.
  * **Role:** nové připojení je sledující. Po správném PINu dostane prohlížeč
    podepsaný token s verzí PINu (uloží si ho do `localStorage` a posílá ho při
    každém připojení). Změna PINu zvýší verzi a ostatní ovládající přepne na
    sledující. Povely od sledujících se zahodí.
  """
  use ArclockWeb, :live_view
  alias Arclock.Presets
  alias Arclock.Race.{Core, Server}
  alias ArclockWeb.{Presence, Screens}

  @token_salt "operator"
  @token_max_age 365 * 24 * 3600
  @clients_topic "clients"

  # Povely, které smí i sledující.
  @viewer_events ~w(go pinopen pinclose pinkey popen)

  # ===========================================================================
  # Připojení
  # ===========================================================================

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Server.subscribe()
      Arclock.HW.Display.subscribe()
      Phoenix.PubSub.subscribe(Arclock.PubSub, @clients_topic)
      Arclock.Net.Wifi.subscribe()
    end

    settings = Server.settings()

    socket =
      socket
      |> assign(
        page_title: "Časomíra",
        screen: :zavod,
        operator: false,
        op_version: nil,
        hw_display: Arclock.HW.Display.current() || "   ",
        beep: nil,
        beep_ref: nil,
        beep_cfg: {settings.tone_ms, settings.gap_ms},
        wifi: Arclock.Net.Wifi.status(),
        buzzer_muted: Server.buzzer_muted?(),
        pos_open: false,
        el_pos_open: false,
        p_open: nil,
        edit: nil,
        dost_secs: nil,
        brk_min: 15,
        modal: nil,
        pin_in: %{v: "", err: ""},
        pin_locked: false,
        pin_new: %{a: "", b: ""},
        toast: nil,
        toast_ref: nil,
        clients: %{op: 0, viewers: 0},
        version: Application.spec(:arclock_core, :vsn) |> to_string()
      )
      |> put_view(Server.view_state())
      |> restore_operator()

    if connected?(socket), do: track(socket)
    {:ok, socket |> count_clients()}
  end

  defp restore_operator(socket) do
    token = if connected?(socket), do: get_connect_params(socket)["op"]

    with token when is_binary(token) <- token,
         {:ok, version} <-
           Phoenix.Token.verify(ArclockWeb.Endpoint, @token_salt, token, max_age: @token_max_age),
         true <- version == Server.pin_version() do
      assign(socket, operator: true, op_version: version)
    else
      _ -> socket
    end
  end

  defp track(socket) do
    Presence.track(self(), @clients_topic, inspect(self()), %{role: role(socket)})
  end

  defp role(socket), do: if(socket.assigns.operator, do: :op, else: :viewer)

  defp update_presence(socket) do
    if connected?(socket),
      do: Presence.update(self(), @clients_topic, inspect(self()), %{role: role(socket)})

    socket
  end

  defp count_clients(socket) do
    metas = for {_k, %{metas: m}} <- Presence.list(@clients_topic), meta <- m, do: meta.role

    assign(socket,
      clients: %{
        op: Enum.count(metas, &(&1 == :op)),
        viewers: Enum.count(metas, &(&1 == :viewer))
      }
    )
  end

  # Stav ze serveru + odvozené aktivní předvolby; sledující jen na obrazovkách průběhu.
  defp put_view(socket, view) do
    socket
    |> assign(
      view: view,
      qp: Core.active_preset(view, :q),
      ep: Core.active_preset(view, :e),
      fp: Core.active_preset(view, :f)
    )
    |> fix_screen()
  end

  defp fix_screen(%{assigns: %{operator: true}} = socket), do: socket

  defp fix_screen(socket) do
    %{screen: screen, view: view} = socket.assigns

    cond do
      screen == :dostrel -> assign(socket, screen: view.dost.from)
      screen in Screens.view_screens() -> socket
      view.run -> assign(socket, screen: Screens.owner_screen(view.run.owner))
      true -> assign(socket, screen: :zavod)
    end
  end

  # ===========================================================================
  # Zprávy ze serveru
  # ===========================================================================

  @impl true
  def handle_info({:race, view}, socket), do: {:noreply, put_view(socket, view)}
  def handle_info({:hw_display, text}, socket), do: {:noreply, assign(socket, hw_display: text)}

  def handle_info({:beep, n, tone, gap}, socket) do
    ref = make_ref()
    Process.send_after(self(), {:beep_off, ref}, n * (tone + gap) + 100)

    {:noreply,
     socket
     |> assign(beep: n, beep_ref: ref)
     |> push_event("beep", %{n: n, tone: tone, gap: gap})}
  end

  def handle_info({:beep_off, ref}, %{assigns: %{beep_ref: ref}} = socket),
    do: {:noreply, assign(socket, beep: nil)}

  def handle_info({:beep_off, _}, socket), do: {:noreply, socket}

  def handle_info({:wifi, status}, socket), do: {:noreply, assign(socket, wifi: status)}

  def handle_info({:buzzer_muted, muted}, socket),
    do: {:noreply, assign(socket, buzzer_muted: muted)}

  # Volbu zobrazuje stav z Arclock.Net.Wifi ({:wifi, status}), který přijde hned po ní.
  def handle_info({:wifi_mode, _mode}, socket), do: {:noreply, socket}

  def handle_info({:beep_settings, tone, gap}, socket),
    do: {:noreply, assign(socket, beep_cfg: {tone, gap})}

  # Změna PINu jinde: ovládající se starou verzí se stává sledujícím.
  def handle_info({:pin_version, v}, %{assigns: %{operator: true, op_version: v}} = socket),
    do: {:noreply, socket}

  def handle_info({:pin_version, _v}, %{assigns: %{operator: true}} = socket) do
    socket =
      socket
      |> logout()
      |> toast("PIN byl změněn. Pro ovládání zadejte nový PIN.")

    {:noreply, socket}
  end

  def handle_info({:pin_version, _}, socket), do: {:noreply, socket}

  def handle_info({:toast_off, ref}, %{assigns: %{toast_ref: ref}} = socket),
    do: {:noreply, assign(socket, toast: nil)}

  def handle_info({:toast_off, _}, socket), do: {:noreply, socket}

  def handle_info(:pin_unlock, socket),
    do: {:noreply, assign(socket, pin_locked: Server.pin_locked_ms() > 0)}

  def handle_info(%{event: "presence_diff"}, socket), do: {:noreply, count_clients(socket)}

  # ===========================================================================
  # Události z prohlížeče
  # ===========================================================================

  @impl true
  def handle_event(event, params, socket) do
    if socket.assigns.operator or event in @viewer_events,
      do: {:noreply, ev(event, params, socket)},
      else: {:noreply, socket}
  end

  # --- navigace ---------------------------------------------------------------
  @screens ~w(zavod dostrel prestavka eliminace finale predvolby nastaveni)
  defp ev("go", %{"s" => s}, socket) when s in @screens,
    do: go(socket, String.to_existing_atom(s))

  # --- kvalifikace ------------------------------------------------------------
  defp ev("startq", _, s), do: cmd(s, :start_qual)
  defp ev("qso", _, s), do: cmd(s, :qual_shootoff)
  defp ev("nextq", _, s), do: s |> cmd(:next_qual) |> assign(pos_open: false)
  defp ev("gobrk", _, s), do: s |> cmd(:take_break) |> assign(screen: :prestavka)
  defp ev("skipbrk", _, s), do: cmd(s, :skip_break)
  defp ev("postog", _, s), do: assign(s, pos_open: !s.assigns.pos_open)
  defp ev("pos-ph", _, s), do: cmd(s, :qual_toggle_phase)
  defp ev("pos-set", %{"d" => d}, s), do: cmd(s, {:qual_step, int(d)})
  defp ev("pos-shift", %{"v" => v}, s) when v in ["AB", "CD"], do: cmd(s, {:qual_shift, v})

  # --- odpočet ----------------------------------------------------------------
  defp ev("pause", _, s),
    do: cmd(s, if(s.assigns.view.run && s.assigns.view.run.paused, do: :resume, else: :pause))

  defp ev("endcd", _, s), do: cmd(s, :end)

  # --- dostřel ----------------------------------------------------------------
  defp ev("dost", _, s) do
    from = if s.assigns.screen == :eliminace, do: :eliminace, else: :zavod
    quick = Screens.dost_quick(from, s.assigns.qp, s.assigns.ep)
    s |> cmd({:go, :dostrel, from}) |> assign(screen: :dostrel, dost_secs: hd(quick))
  end

  defp ev("dostset", %{"v" => v}, s), do: assign(s, dost_secs: int(v))

  defp ev("doststep", %{"d" => d}, s) do
    secs = (s.assigns.dost_secs || 0) + int(d)
    assign(s, dost_secs: secs |> max(1) |> min(s.assigns.view.dost.max))
  end

  defp ev("dostin", %{"secs" => v}, s), do: assign(s, dost_secs: parse_int(v))

  defp ev("dostgo", _, %{assigns: %{dost_secs: secs}} = s) when is_integer(secs),
    do: cmd(s, {:start_dost, secs})

  defp ev("dostgo", _, s), do: s
  defp ev("dostagain", _, s), do: cmd(s, :dost_again)
  defp ev("dostback", _, s), do: go(s, s.assigns.view.dost.from)

  # --- přestávka --------------------------------------------------------------
  defp ev("brkset", %{"v" => v}, s), do: assign(s, brk_min: int(v))

  defp ev("brkstep", %{"d" => d}, s),
    do:
      assign(s, brk_min: ((s.assigns.brk_min || 0) + int(d)) |> max(1) |> min(Screens.brk_max()))

  defp ev("brkin", %{"min" => v}, s), do: assign(s, brk_min: parse_int(v))

  defp ev("brkgo", _, %{assigns: %{brk_min: m}} = s) when is_integer(m),
    do: cmd(s, {:start_brk, m})

  defp ev("brkgo", _, s), do: s
  defp ev("brkadd", %{"d" => d}, s), do: cmd(s, {:brk_add, int(d)})

  # --- eliminace --------------------------------------------------------------
  defp ev("elgo", _, s), do: cmd(s, :start_elim)
  defp ev("elso", _, s), do: cmd(s, :elim_shootoff)
  defp ev("elnew", _, s), do: cmd(s, :elim_new_round)
  defp ev("epostog", _, s), do: assign(s, el_pos_open: !s.assigns.el_pos_open)
  defp ev("epos-ph", _, s), do: cmd(s, :elim_toggle_phase)
  defp ev("epos-set", %{"d" => d}, s), do: cmd(s, {:elim_step, int(d)})

  # --- finále -----------------------------------------------------------------
  defp ev("fistart", %{"v" => v}, s), do: cmd(s, {:fin_starter, int(v)})
  defp ev("finew", _, s), do: cmd(s, :fin_new_match)
  defp ev("figo", _, s), do: cmd(s, :start_fin)
  defp ev("fiso", _, s), do: cmd(s, :fin_shootoff)
  defp ev("fisw", _, s), do: cmd(s, :switch)

  # --- předvolby --------------------------------------------------------------
  defp ev("popen", %{"id" => id}, s),
    do: assign(s, p_open: if(s.assigns.p_open == id, do: nil, else: id))

  defp ev("pload", %{"id" => id}, s) do
    case Presets.find(s.assigns.view.presets, id) do
      nil ->
        s

      p ->
        s
        |> cmd({:load_preset, id})
        |> assign(screen: %{q: :zavod, e: :eliminace, f: :finale}[p.kind])
    end
  end

  defp ev("pedit", %{"id" => id}, s) do
    case Enum.find(s.assigns.view.presets, &(&1.id == id)) do
      nil -> s
      p -> assign(s, edit: p, screen: :editor)
    end
  end

  defp ev("pdup", %{"id" => id}, s) do
    case Presets.find(s.assigns.view.presets, id) do
      nil ->
        s

      p ->
        assign(s,
          edit: %{p | id: nil, builtin: false, name: p.name <> " (kopie)"},
          screen: :editor
        )
    end
  end

  defp ev("pnew", %{"k" => k}, s) do
    base = %{"q" => "terc", "e" => "e-ind", "f" => "f-ind"}[k]
    p = Presets.find([], base)
    assign(s, edit: %{p | id: nil, builtin: false, name: ""}, screen: :editor)
  end

  defp ev("pdel", %{"id" => id}, s), do: preset_cmd(s, {:delete_preset, id}, fn s, _ -> s end)

  # --- editor -----------------------------------------------------------------
  defp ev("ename", %{"name" => name}, s), do: assign(s, edit: %{s.assigns.edit | name: name})
  defp ev("eshift", %{"v" => v}, s), do: assign(s, edit: %{s.assigns.edit | shifts: int(v)})

  defp ev("ecat", %{"v" => v}, s) do
    cat = Enum.find([:ind, :team, :mix], &(Atom.to_string(&1) == v))
    e = s.assigns.edit

    if cat,
      do: assign(s, edit: e |> Map.put(:cat, cat) |> Map.merge(Presets.defaults(e.kind, cat))),
      else: s
  end

  defp ev("estep", %{"k" => k, "d" => d}, s) do
    e = s.assigns.edit

    case Enum.find(Screens.fields(e.kind), fn {key, _, _, _, _, _} -> Atom.to_string(key) == k end) do
      {key, _, _, _, mn, mx} ->
        assign(s, edit: Map.put(e, key, (Map.fetch!(e, key) + int(d)) |> max(mn) |> min(mx)))

      nil ->
        s
    end
  end

  defp ev("ecancel", _, s), do: assign(s, edit: nil, screen: :predvolby)

  defp ev("esave", _, s) do
    preset_cmd(s, {:save_preset, s.assigns.edit}, fn
      s, {:ok, id} ->
        assign(s, edit: nil, screen: :predvolby, p_open: id)

      s, {:error, :name_taken} ->
        toast(s, "Předvolba s tímto názvem už existuje.")

      s, {:error, errs} when is_list(errs) ->
        if :name in errs, do: toast(s, "Zadej název."), else: toast(s, "Neplatné hodnoty.")

      s, _ ->
        toast(s, "Předvolbu nelze uložit.")
    end)
  end

  # --- nastavení --------------------------------------------------------------
  defp ev("tbeep", %{"v" => v}, s), do: cmd(s, {:test_beep, int(v)})
  defp ev("tdisp", _, s), do: cmd(s, :test_display)

  defp ev("cfgstep", %{"k" => k, "d" => d}, s) do
    {tone, gap} = s.assigns.beep_cfg
    clamp = &(&1 |> max(100) |> min(2000))

    {tone, gap} =
      if k == "tone", do: {clamp.(tone + int(d)), gap}, else: {tone, clamp.(gap + int(d))}

    set_beep(s, tone, gap)
  end

  defp ev("cfgdef", _, s), do: set_beep(s, 600, 400)

  defp ev("buzmute", %{"v" => v}, s) do
    Server.set_buzzer_muted(v == "1")
    s
  end

  defp ev("wifimode", %{"v" => v}, s) when v in ["auto", "builtin"] do
    Server.set_wifi_mode(String.to_existing_atom(v))
    s
  end

  defp ev("pinnew", %{"a" => a, "b" => b}, s),
    do: assign(s, pin_new: %{a: digits(a), b: digits(b)})

  defp ev("pinsave", _, s) do
    %{a: a, b: b} = s.assigns.pin_new

    with true <- a == b,
         {:ok, v} <- Server.change_pin(a) do
      s
      |> assign(op_version: v, pin_new: %{a: "", b: ""})
      |> push_event("op-token", %{token: sign(v)})
      |> toast("PIN změněn. Ostatní zařízení musí zadat nový PIN.")
    else
      _ -> s
    end
  end

  defp ev("pinlogout", _, s), do: s |> logout() |> assign(screen: :zavod) |> fix_screen()

  # --- PIN --------------------------------------------------------------------
  defp ev("pinopen", _, s),
    do: assign(s, modal: :pin, pin_in: %{v: "", err: ""}, pin_locked: Server.pin_locked_ms() > 0)

  defp ev("pinclose", _, s), do: assign(s, modal: nil)

  defp ev("pinkey", %{"k" => "⌫"}, s),
    do: assign(s, pin_in: %{v: String.slice(s.assigns.pin_in.v, 0..-2//1), err: ""})

  defp ev("pinkey", %{"k" => "OK"}, s) do
    case Server.verify_pin(s.assigns.pin_in.v) do
      {:ok, v} ->
        s
        |> assign(operator: true, op_version: v, modal: nil, pin_in: %{v: "", err: ""})
        |> push_event("op-token", %{token: sign(v)})
        |> update_presence()
        |> toast("Ovládání odemčeno.")

      {:error, {:locked, ms}} ->
        Process.send_after(self(), :pin_unlock, ms + 100)
        assign(s, pin_locked: true, pin_in: %{v: "", err: ""})

      {:error, _} ->
        assign(s, pin_in: %{v: "", err: "Nesprávný PIN."})
    end
  end

  defp ev("pinkey", %{"k" => k}, s) when k in ~w(0 1 2 3 4 5 6 7 8 9) do
    v = s.assigns.pin_in.v
    if String.length(v) < 8, do: assign(s, pin_in: %{v: v <> k, err: ""}), else: s
  end

  # --- dialog po restartu -----------------------------------------------------
  defp ev("rsok", _, s), do: cmd(s, :restart_continue)
  defp ev("rsfresh", _, s), do: cmd(s, :restart_fresh)

  defp ev(_event, _params, s), do: s

  # ===========================================================================
  # Pomocné
  # ===========================================================================

  # Navigace: během odpočtu jen na obrazovku odpočtu. Ovládající mění i to, co
  # ukazuje displej v klidu (Závod = pozice, Eliminace/Finále = zhasnuto).
  defp go(socket, screen) do
    %{view: view, operator: op} = socket.assigns

    cond do
      not op and screen not in Screens.view_screens() ->
        socket

      view.run && Screens.owner_screen(view.run.owner) != screen ->
        if op,
          do: toast(socket, "Nejdřív ukonči běžící odpočet."),
          else: assign(socket, screen: screen)

      op and screen in [:zavod, :eliminace, :finale, :prestavka] ->
        socket |> cmd({:go, screen}) |> assign(screen: screen)

      true ->
        assign(socket, screen: screen)
    end
  end

  defp cmd(socket, command) do
    case Server.command(command) do
      {:error, :running} -> toast(socket, "Nejdřív ukonči běžící odpočet.")
      _ -> socket
    end
  end

  defp preset_cmd(socket, command, on_reply) do
    if socket.assigns.view.run do
      toast(socket, "Nejdřív ukonči běžící odpočet.")
    else
      on_reply.(socket, Server.command(command))
    end
  end

  defp set_beep(socket, tone, gap) do
    :ok = Server.set_beep(tone, gap)
    assign(socket, beep_cfg: {tone, gap})
  end

  defp logout(socket) do
    socket
    |> assign(operator: false, op_version: nil, modal: nil)
    |> push_event("op-token", %{token: nil})
    |> update_presence()
    |> fix_screen()
  end

  defp sign(version), do: Phoenix.Token.sign(ArclockWeb.Endpoint, @token_salt, version)

  defp toast(socket, text) do
    ref = make_ref()
    Process.send_after(self(), {:toast_off, ref}, 2500)
    assign(socket, toast: text, toast_ref: ref)
  end

  defp int(v) when is_integer(v), do: v
  defp int(v) when is_binary(v), do: String.to_integer(v)

  defp parse_int(v) do
    case Integer.parse(to_string(v)) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp digits(v), do: v |> to_string() |> String.replace(~r/\D/, "") |> String.slice(0, 8)

  # ===========================================================================
  # Vykreslení
  # ===========================================================================

  @impl true
  def render(assigns) do
    ~H"""
    <div id="frame" phx-hook="Clock">
      <div id="app" class={!@operator && "viewer"}>
        <Screens.status_bar {assigns} />
        <div id="main">
          <div :if={@buzzer_muted} id="muted-bar" class="muted-bar">
            <span>🔇 <b>Bzučák je vypnutý</b> – signály neznějí.</span>
            <button :if={@operator} class="btn" phx-click="buzmute" phx-value-v="0">Zapnout</button>
          </div>
          <%= case @screen do %>
            <% :zavod -> %>
              <Screens.zavod {assigns} />
            <% :dostrel -> %>
              <Screens.dostrel {assigns} />
            <% :prestavka -> %>
              <Screens.prestavka {assigns} />
            <% :eliminace -> %>
              <Screens.eliminace {assigns} />
            <% :finale -> %>
              <Screens.finale {assigns} />
            <% :predvolby -> %>
              <Screens.predvolby {assigns} />
            <% :editor -> %>
              <Screens.editor {assigns} />
            <% :nastaveni -> %>
              <Screens.nastaveni {assigns} />
          <% end %>
          <Screens.viewer_bar :if={!@operator} />
        </div>
        <Screens.nav {assigns} />
      </div>
      <div :if={@modal == :pin} id="modal"><Screens.modal_pin {assigns} /></div>
      <div :if={@modal != :pin and @operator and @view.modal == :restart} id="modal">
        <Screens.modal_restart {assigns} />
      </div>
      <div :if={@toast} id="toast" class="show">{@toast}</div>
    </div>
    """
  end
end
