defmodule Arclock.Race.ServerTest do
  use ExUnit.Case
  alias Arclock.Race.Server

  test "povel projde jádrem a stav se rozešle přes PubSub" do
    Server.subscribe()
    assert :ok = Server.command({:test_beep, 1})
    assert_receive {:race, %{display: "A 1"}}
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
end
