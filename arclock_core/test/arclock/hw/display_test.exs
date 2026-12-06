defmodule Arclock.HW.DisplayTest do
  use ExUnit.Case, async: true
  alias Arclock.HW.Display

  defp start(init_ms) do
    start_supervised!(
      {Display,
       name: :"disp#{System.unique_integer([:positive])}",
       init_ms: init_ms,
       driver_opts: [notify: self()]}
    )
  end

  test "po startu 888, pak text požadovaný během inicializace" do
    d = start(50)
    assert_receive {:display_codes, [8, 8, 8]}
    Display.show(d, "A 7")
    refute_receive {:display_codes, _}, 30
    assert_receive {:display_codes, [10, 15, 7]}, 100
    assert Display.current(d) == "A 7"
  end

  test "stejný text se nezapisuje znovu" do
    d = start(0)
    assert_receive {:display_codes, [8, 8, 8]}
    assert_receive {:display_codes, [15, 15, 15]}
    Display.show(d, " 12")
    assert_receive {:display_codes, [15, 1, 2]}
    Display.show(d, " 12")
    refute_receive {:display_codes, _}, 30
  end
end
