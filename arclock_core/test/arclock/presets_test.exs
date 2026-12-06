defmodule Arclock.PresetsTest do
  use ExUnit.Case, async: true
  alias Arclock.Presets

  test "vestavěné předvolby" do
    ids = Enum.map(Presets.builtin(), & &1.id)
    assert ids == ~w(terc hala e-ind e-team e-mix f-ind f-team f-mix)
    assert Enum.all?(Presets.builtin(), & &1.builtin)
    assert %{apset: 3, q_sets: 20, brk: 10} = Presets.find([], "hala")
    assert %{apset: 6, spa: 20, cat: :team} = Presets.find([], "e-team")
  end

  test "všechny vestavěné projdou validací" do
    for p <- Presets.builtin(), do: assert({:ok, _} = Presets.validate(p))
  end

  test "šípů v rozstřelu podle kategorie" do
    assert Enum.map(~w(e-ind e-team e-mix), &Presets.so_arrows(Presets.find([], &1))) == [1, 3, 2]
  end

  test "validace vlastní předvolby" do
    p = Presets.find([], "terc") |> Map.merge(%{id: "u1", name: "  Krajský přebor ", shifts: 2})
    assert {:ok, %{name: "Krajský přebor", builtin: false}} = Presets.validate(p)
    assert {:error, errs} = Presets.validate(%{p | spa: 0, shifts: 3, name: ""})
    assert Enum.sort(errs) == [:name, :shifts, :spa]
    assert {:error, [:cat]} = Presets.validate(%{Presets.find([], "e-ind") | cat: :x})
  end
end
