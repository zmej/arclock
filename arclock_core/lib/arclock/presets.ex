defmodule Arclock.Presets do
  @moduledoc """
  Předvolby a jejich validace (odpovídá `BUILTIN`, `FIELDS` v prototypu `docs/wireframes.html`).

  Předvolba je mapa:

    * společné: `id`, `name`, `builtin`, `kind` (`:q` kvalifikace, `:e` eliminace, `:f` finále),
      `spa` (sekund na šíp), `apset` (šípů v sadě), `prep` (nástup, s)
    * kvalifikace: `shifts` (1–2 řady), `t_sets` (tréninkové sady), `q_sets`, `brk` (nabídnout přestávku po sadě, 0 = ne)
    * eliminace: `cat` (`:ind`/`:team`/`:mix`), `t_sets`
    * finále: `cat`; `apset` = šípů jedné strany

  Vestavěné předvolby nelze upravit ani smazat, jen načíst a duplikovat.
  """

  @q_base %{kind: :q, shifts: 1, spa: 30, apset: 6, t_sets: 3, q_sets: 12, brk: 6, prep: 10}
  @e_def %{ind: %{apset: 3, spa: 30}, team: %{apset: 6, spa: 20}, mix: %{apset: 4, spa: 20}}
  @f_def %{ind: %{apset: 3, spa: 20}, team: %{apset: 6, spa: 20}, mix: %{apset: 4, spa: 20}}
  @e_base %{kind: :e, t_sets: 2, prep: 10}
  @f_base %{kind: :f, prep: 10}

  # Rozstřel: jednotlivci 1 šíp, družstva tolik šípů, kolik má družstvo členů.
  @so_arrows %{ind: 1, team: 3, mix: 2}

  # pole => {min, max}
  @limits %{
    q: %{
      shifts: {1, 2},
      spa: {1, 300},
      apset: {1, 12},
      t_sets: {0, 10},
      q_sets: {1, 40},
      brk: {0, 40},
      prep: {5, 30}
    },
    e: %{spa: {1, 300}, apset: {1, 12}, t_sets: {0, 10}, prep: {5, 30}},
    f: %{spa: {1, 300}, apset: {1, 12}, prep: {5, 30}}
  }

  @builtin [
             Map.merge(@q_base, %{id: "terc", name: "Kvalifikace – terčová"}),
             Map.merge(@q_base, %{
               id: "hala",
               name: "Kvalifikace – halová",
               apset: 3,
               q_sets: 20,
               brk: 10
             }),
             @e_base
             |> Map.merge(@e_def.ind)
             |> Map.merge(%{id: "e-ind", cat: :ind, name: "Eliminace – jednotlivci"}),
             @e_base
             |> Map.merge(@e_def.team)
             |> Map.merge(%{id: "e-team", cat: :team, name: "Eliminace – týmy"}),
             @e_base
             |> Map.merge(@e_def.mix)
             |> Map.merge(%{id: "e-mix", cat: :mix, name: "Eliminace – mix týmy"}),
             @f_base
             |> Map.merge(@f_def.ind)
             |> Map.merge(%{id: "f-ind", cat: :ind, name: "Finále – jednotlivci"}),
             @f_base
             |> Map.merge(@f_def.team)
             |> Map.merge(%{id: "f-team", cat: :team, name: "Finále – týmy"}),
             @f_base
             |> Map.merge(@f_def.mix)
             |> Map.merge(%{id: "f-mix", cat: :mix, name: "Finále – mix týmy"})
           ]
           |> Enum.map(&Map.put(&1, :builtin, true))

  def builtin, do: @builtin

  def so_arrows(%{cat: cat}), do: Map.fetch!(@so_arrows, cat)

  @doc "Výchozí hodnoty pro novou předvolbu dané kategorie (editor po změně kategorie)."
  def defaults(:e, cat), do: Map.fetch!(@e_def, cat)
  def defaults(:f, cat), do: Map.fetch!(@f_def, cat)

  def find(presets, id), do: Enum.find(@builtin ++ presets, &(&1.id == id))

  @doc "Ověří vlastní předvolbu z editoru. Vrací `{:ok, p}` nebo `{:error, [chybná pole]}`."
  def validate(%{kind: kind, name: name} = p) when is_map_key(@limits, kind) do
    errors =
      for {field, {lo, hi}} <- @limits[kind],
          v = Map.get(p, field),
          not (is_integer(v) and v >= lo and v <= hi),
          do: field

    errors = if is_binary(name) and String.trim(name) != "", do: errors, else: [:name | errors]

    errors =
      if kind == :q or Map.get(p, :cat) in [:ind, :team, :mix], do: errors, else: [:cat | errors]

    if errors == [],
      do: {:ok, %{p | name: String.trim(name)} |> Map.put(:builtin, false)},
      else: {:error, errors}
  end

  def validate(_), do: {:error, [:kind]}
end
