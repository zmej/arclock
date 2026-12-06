defmodule Arclock.Race.ServerTest do
  use ExUnit.Case
  alias Arclock.Race.Server

  test "povel projde jádrem a stav se rozešle přes PubSub" do
    Server.subscribe()
    assert :ok = Server.command({:test_beep, 1})
    assert_receive {:race, %{display: "A 1"}}
  end

  test "odpočet přes server: start, pauza, ukončení; pozice se uloží" do
    Server.subscribe()
    assert :ok = Server.command(:start_qual)
    assert_receive {:race, %{run: %{stage: :prep, rem: 10}, display: " 10"}}
    assert {:ok, %{running: %{owner: :qual}}} = Arclock.Persist.read("position", 1)
    assert :ok = Server.command(:pause)
    assert :ok = Server.command(:end)
    assert %{run: nil, display: "A 1"} = Server.view_state()
    assert {:ok, %{running: nil}} = Arclock.Persist.read("position", 1)
  after
    File.rm(Arclock.Persist.path("position"))
  end

  @tag timing: true
  test "skutečné časování: tik každou sekundu od startu" do
    Server.subscribe()
    :ok = Server.command(:start_qual)
    t0 = System.monotonic_time(:millisecond)
    assert_receive {:race, %{display: " 10"}}
    assert_receive {:race, %{display: "  9"}}, 1200
    t1 = System.monotonic_time(:millisecond)
    assert_receive {:race, %{display: "  8"}}, 1200
    t2 = System.monotonic_time(:millisecond)
    assert_in_delta t1 - t0, 1000, 50
    assert_in_delta t2 - t0, 2000, 50
    :ok = Server.command(:end)
  after
    File.rm(Arclock.Persist.path("position"))
  end

  test "odpověď jádra se vrátí volajícímu" do
    assert {:error, :not_found} = Server.command({:delete_preset, "nic"})
  end

  test "délka tónu a mezery" do
    assert :ok = Server.set_beep(300, 150)
    assert %{tone_ms: 300, gap_ms: 150} = Server.settings()
    assert {:error, :range} = Server.set_beep(30, 150)
    :ok = Server.set_beep(600, 400)
  after
    File.rm(Arclock.Persist.path("settings"))
  end

  test "PIN: ověření, blokace po 5 chybách, změna zvýší verzi a rozešle se" do
    Server.subscribe()
    v = Server.pin_version()
    assert {:ok, ^v} = Server.verify_pin("5678")
    for _ <- 1..4, do: assert({:error, :wrong} = Server.verify_pin("0000"))
    assert {:error, {:locked, 30_000}} = Server.verify_pin("0000")
    # zablokováno i pro správný PIN
    assert {:error, {:locked, ms}} = Server.verify_pin("5678")
    assert ms > 29_000 and Server.pin_locked_ms() > 0
    :sys.replace_state(Server, &%{&1 | pin_lock_until: nil})
    assert {:ok, v2} = Server.change_pin("123456")
    assert v2 == v + 1
    assert_receive {:pin_version, ^v2}
    assert {:error, :wrong} = Server.verify_pin("5678")
    assert {:ok, ^v2} = Server.verify_pin("123456")
    assert {:error, :pin_format} = Server.change_pin("12")
    :ok = Arclock.Settings.reset_pin()
  after
    File.rm(Arclock.Persist.path("settings"))
  end

  test "pípnutí a změna displeje se rozesílají" do
    Server.subscribe()
    Arclock.HW.Display.subscribe()
    :ok = Server.command({:test_beep, 2})
    assert_receive {:beep, 2, _tone, _gap}
    :ok = Server.command({:go, :eliminace})
    assert_receive {:hw_display, "   "}
    :ok = Server.command({:go, :zavod})
    assert_receive {:hw_display, "A 1"}
  end

  test "obnovení PINu přes konzoli" do
    Server.subscribe()
    v = Server.settings().pin_version
    assert :ok = Arclock.Settings.reset_pin()
    assert_receive {:pin_version, v2} when v2 == v + 1
    assert Arclock.Settings.check_pin(Server.settings(), "5678")
  after
    File.rm(Arclock.Persist.path("settings"))
  end

  test "ztlumení bzučáku se rozešle a neukládá" do
    Server.subscribe()
    :ok = Server.set_buzzer_muted(true)
    assert_receive {:buzzer_muted, true}
    assert Server.buzzer_muted?()
    refute Map.has_key?(Map.from_struct(Arclock.Settings.load()), :buzzer_muted)
    :ok = Server.set_buzzer_muted(false)
    refute Server.buzzer_muted?()
  end
end
