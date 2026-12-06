defmodule ArclockWeb.ClockLiveTest do
  # Race.Server je jeden pro celou aplikaci → testy nesmí běžet souběžně.
  use ArclockWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias Arclock.Race.Server

  # Každý test začíná s čistou časomírou (bez uložených dat, výchozí PIN).
  setup do
    restart_server()
    :ok
  end

  defp restart_server(prepare \\ fn -> File.rm_rf!(Arclock.Persist.data_dir()) end) do
    :ok = Supervisor.terminate_child(Arclock.Core.Supervisor, Server)
    prepare.()
    {:ok, _} = Supervisor.restart_child(Arclock.Core.Supervisor, Server)
  end

  # Povel jde přes Race.Server a nový stav přijde broadcastem; ten LiveView
  # zpracuje až po vyřízení události, proto se znovu vykreslí.
  defp click(view, event, params \\ %{}) do
    render_click(view, event, params)
    render(view)
  end

  defp login(view, pin \\ "5678") do
    render_click(view, "pinopen")
    for k <- String.graphemes(pin), do: render_click(view, "pinkey", %{"k" => k})
    render_click(view, "pinkey", %{"k" => "OK"})
  end

  defp operator(conn) do
    {:ok, view, _} = live(conn, ~p"/")
    login(view)
    view
  end

  describe "sledující" do
    test "vidí jen obrazovky průběhu a povely se zahodí", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/")
      assert html =~ "Jen sledování"
      assert html =~ "🔒 Sledování"
      refute has_element?(view, "#nav-predvolby")
      refute has_element?(view, "#nav-nastaveni")

      render_click(view, "startq")
      assert Server.view_state().run == nil
      render_click(view, "go", %{"s" => "predvolby"})
      refute render(view) =~ "<h1>Předvolby</h1>"
    end
  end

  describe "PIN" do
    test "správný PIN odemkne ovládání a prohlížeč dostane token", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/")
      html = login(view)
      assert html =~ "🔓 Ovládání"
      refute html =~ "Jen sledování"
      assert_push_event(view, "op-token", %{token: token})
      assert is_binary(token)

      # Po obnovení stránky / výpadku spojení stačí token, PIN se nezadává znovu.
      {:ok, view2, _} = conn |> put_connect_params(%{"op" => token}) |> live(~p"/")
      assert render(view2) =~ "🔓 Ovládání"
    end

    test "nesprávný PIN, po 5 chybách blokace", %{conn: conn} do
      {:ok, view, _} = live(conn, ~p"/")
      assert login(view, "1111") =~ "Nesprávný PIN."
      for _ <- 1..3, do: login(view, "1111")
      html = login(view, "1111")
      assert html =~ "Příliš mnoho pokusů"
      assert login(view, "5678") =~ "Příliš mnoho pokusů"
      refute render(view) =~ "🔓 Ovládání"
    end

    test "neplatný nebo starý token = sledující", %{conn: conn} do
      {:ok, view, _} = conn |> put_connect_params(%{"op" => "nesmysl"}) |> live(~p"/")
      assert render(view) =~ "Jen sledování"
    end

    test "změna PINu přepne ostatní ovládající na sledující", %{conn: conn} do
      a = operator(conn)
      b = operator(conn)
      render_click(a, "go", %{"s" => "nastaveni"})
      render_change(a, "pinnew", %{"a" => "2468", "b" => "2468"})
      html = render_click(a, "pinsave")
      assert html =~ "PIN změněn"
      assert render(a) =~ "🔓 Ovládání"
      assert render(b) =~ "Jen sledování"
      assert {:ok, _} = Server.verify_pin("2468")
    end

    test "přestat ovládat", %{conn: conn} do
      view = operator(conn)
      assert render_click(view, "pinlogout") =~ "Jen sledování"
      assert_push_event(view, "op-token", %{token: nil})
    end
  end

  describe "ovládání" do
    test "START, pauza, ukončení; ostatní zařízení vidí totéž", %{conn: conn} do
      view = operator(conn)
      {:ok, viewer, _} = live(conn, ~p"/")

      html = click(view, "startq")
      assert html =~ "Nástup"
      assert html =~ "Ukončit sadu"
      assert render(viewer) =~ "Běží: Trénink · sada 1"
      assert render(viewer) =~ ~s(<b>1</b><\/span><span class="cell"><i>8</i><b>0</b>)

      assert click(view, "pause") =~ "POZASTAVENO – Nástup"
      assert click(view, "pause") =~ "Nástup"
      render_click(view, "endcd")
      assert Server.view_state().run == nil
      assert render(view) =~ "♪×3"
    end

    test "během odpočtu nelze přejít jinam", %{conn: conn} do
      view = operator(conn)
      click(view, "startq")
      assert render_click(view, "go", %{"s" => "predvolby"}) =~ "Nejdřív ukonči běžící odpočet."
      assert has_element?(view, "#nav-predvolby.locked")
      render_click(view, "endcd")
    end

    test "dostřel ze Závodu: rychlé volby a návrat", %{conn: conn} do
      view = operator(conn)
      html = render_click(view, "dost")
      assert html =~ "Vyvoláno z: Závod"
      assert html =~ "max 180 s"
      assert has_element?(view, "#dostgo:not([disabled])")
      render_change(view, "dostin", %{"secs" => "999"})
      assert render(view) =~ "Zadej 1 až 180 s."
      assert has_element?(view, "#dostgo[disabled]")
      render_click(view, "dostset", %{"v" => "60"})
      render_click(view, "dostgo")
      assert :sys.get_state(Server).core.run.secs == 60
      render_click(view, "endcd")
      assert click(view, "dostback") =~ "Trénink · sada 1"
    end

    test "finále: PŘEPNOUT jen ve střelbě", %{conn: conn} do
      view = operator(conn)
      render_click(view, "go", %{"s" => "finale"})
      html = click(view, "figo")
      assert html =~ "PŘEPNOUT"
      assert has_element?(view, "#fisw[disabled]")
      render_click(view, "endcd")
    end
  end

  describe "předvolby" do
    test "nová předvolba v editoru a její načtení", %{conn: conn} do
      view = operator(conn)
      render_click(view, "go", %{"s" => "predvolby"})
      render_click(view, "pnew", %{"k" => "q"})
      assert render_click(view, "esave") =~ "Zadej název."
      render_change(view, "ename", %{"name" => "Krajský přebor"})
      render_click(view, "eshift", %{"v" => "2"})
      render_click(view, "estep", %{"k" => "q_sets", "d" => "1"})
      html = click(view, "esave")
      assert html =~ "Krajský přebor"
      [p] = Server.view_state().presets
      assert %{shifts: 2, q_sets: 13} = p
      assert click(view, "pload", %{"id" => p.id}) =~ "Trénink · sada 1 · řada AB"
      assert Server.view_state().active.q == p.id
    end
  end

  test "dialog po restartu uprostřed závodu", %{conn: conn} do
    Server.command({:qual_step, 1})
    restart_server(fn -> :ok end)
    view = operator(conn)
    html = render(view)
    assert html =~ "Závod byl přerušen"
    assert html =~ "Trénink · sada 2"
    refute click(view, "rsok") =~ "Závod byl přerušen"
  end

  test "nastavení bzučáku", %{conn: conn} do
    view = operator(conn)
    render_click(view, "go", %{"s" => "nastaveni"})
    assert render_click(view, "cfgstep", %{"k" => "tone", "d" => "50"}) =~ "650"
    assert Server.settings().tone_ms == 650
    render_click(view, "cfgdef")
    assert Server.settings().tone_ms == 600
  end

  test "Wi-Fi: stav a volba jen vestavěná", %{conn: conn} do
    Application.put_env(:arclock_core, :wifi_sim_ifaces, [
      %{ifname: "wlan0", usb: false},
      %{ifname: "wlan1", usb: true}
    ])

    Arclock.Net.Wifi.poll()
    view = operator(conn)
    html = click(view, "go", %{"s" => "nastaveni"})
    assert html =~ "USB adaptér s anténou (wlan1)"

    render_click(view, "wifimode", %{"v" => "builtin"})
    Arclock.Net.Wifi.poll()
    assert render(view) =~ "vestavěná Wi-Fi Raspberry Pi (wlan0)"
    assert has_element?(view, "#wifi-mode button.on", "Jen vestavěná")
  after
    Application.delete_env(:arclock_core, :wifi_sim_ifaces)
    Arclock.Race.Server.set_wifi_mode(:auto)
    Arclock.Net.Wifi.poll()
  end

  test "vypnutí bzučáku: přepínač, upozornění u všech, zapnutí z lišty", %{conn: conn} do
    view = operator(conn)
    {:ok, viewer, _} = live(conn, ~p"/")
    click(view, "go", %{"s" => "nastaveni"})
    refute has_element?(view, "#muted-bar")

    render_click(view, "buzmute", %{"v" => "1"})
    assert has_element?(view, "#buz-mute button.on", "Vypnutý")
    assert render(viewer) =~ "Bzučák je vypnutý"
    refute has_element?(viewer, "#muted-bar button")

    render_click(view, "buzmute", %{"v" => "0"})
    refute has_element?(view, "#muted-bar")
    refute Server.buzzer_muted?()
  after
    Server.set_buzzer_muted(false)
  end
end
