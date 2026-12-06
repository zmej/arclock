defmodule Arclock.Race.CoreTest do
  use ExUnit.Case, async: true
  alias Arclock.Race.Core

  test "displej v klidu ukazuje pozici v kvalifikaci" do
    s = Core.new()
    assert {_, [{:display, "A 1"}]} = Core.boot(s)

    two =
      Core.new(
        presets: [%{id: "u2", kind: :q, shifts: 2}],
        active: %{q: "u2", e: "e-ind", f: "f-ind"}
      )

    assert Core.display_text(put_in(two.qual, %{two.qual | set: 7, period: 1})) == "C 7"
    assert Core.display_text(put_in(two.qual, %{two.qual | set: 12, period: 0})) == "C12"
    assert Core.display_text(put_in(s.qual, %{s.qual | done: true})) == "---"
    assert Core.display_text(%{s | idle_display: :blank}) == "   "
  end

  test "pořadí řad" do
    assert Core.order(1, 4) == ["AB"]
    assert Core.order(2, 3) == ["AB", "CD"]
    assert Core.order(2, 4) == ["CD", "AB"]
  end

  test "servisní povely a neznámý povel" do
    s = Core.new()
    assert {^s, [{:beep, 2}]} = Core.handle(s, {:cmd, {:test_beep, 2}}, 0)
    assert {^s, [:display_test]} = Core.handle(s, {:cmd, :test_display}, 0)
    assert {^s, []} = Core.handle(s, {:cmd, :nesmysl}, 0)
  end
end
