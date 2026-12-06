defmodule Arclock.HW.BuzzerTest do
  use ExUnit.Case, async: true
  alias Arclock.HW.Buzzer

  setup do
    b =
      start_supervised!(
        {Buzzer, name: :"buz#{System.unique_integer([:positive])}", driver_opts: [notify: self()]}
      )

    assert_receive {:buzzer, false, _}
    Buzzer.configure(b, 40, 20)
    %{b: b}
  end

  defp collect(acc \\ []) do
    receive do
      {:buzzer, on, t} -> collect([{on, t} | acc])
    after
      150 -> Enum.reverse(acc)
    end
  end

  test "3 pípnutí s nastavenou délkou tónu a mezery", %{b: b} do
    Buzzer.play(b, 3)
    events = collect()
    assert Enum.map(events, &elem(&1, 0)) == [true, false, true, false, true, false]
    [{_, t0}, {_, t1}, {_, t2} | _] = events
    assert_in_delta t1 - t0, 40, 15
    assert_in_delta t2 - t1, 20, 15
  end

  test "nový signál přeruší probíhající", %{b: b} do
    Buzzer.play(b, 3)
    assert_receive {:buzzer, true, _}
    Buzzer.play(b, 1)
    events = collect() |> Enum.map(&elem(&1, 0))
    assert events == [false, true, false]
  end

  test "ztlumený bzučák nezní; ztlumení uprostřed tónu ho hned vypne", %{b: b} do
    Buzzer.mute(b, true)
    Buzzer.play(b, 2)
    assert collect() == []

    Buzzer.mute(b, false)
    Buzzer.configure(b, 200, 20)
    Buzzer.play(b, 1)
    assert_receive {:buzzer, true, _}
    Buzzer.mute(b, true)
    assert_receive {:buzzer, false, _}, 50
  end
end
