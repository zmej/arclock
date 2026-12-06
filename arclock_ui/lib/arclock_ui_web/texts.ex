defmodule ArclockWeb.Texts do
  @moduledoc """
  Texty rozhraní odvozené ze stavu závodu a předvoleb (odpovídá funkcím
  `posText`, `summary`, `shortInfo`, `stageText` v prototypu `docs/wireframes.html`).
  """

  @cat %{ind: "Jednotlivci", team: "Týmy", mix: "Mix týmy"}

  def cat_name(cat), do: Map.fetch!(@cat, cat)
  def cats, do: [:ind, :team, :mix]

  def plural(n, one, few, many) do
    word =
      cond do
        n == 1 -> one
        n in 2..4 -> few
        true -> many
      end

    "#{n} #{word}"
  end

  defp sady(n), do: plural(n, "sada", "sady", "sad")
  defp sipy(n), do: plural(n, "šíp", "šípy", "šípů")

  def mmss(s),
    do: "#{div(s, 60)}:#{s |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")}"

  def phase_name(:training), do: "Trénink"
  def phase_name(:qual), do: "Kvalifikace"
  def el_phase_name(:training), do: "Trénink"
  def el_phase_name(:match), do: "Zápasy"

  @doc "Rozstřel po kvalifikaci probíhá nebo už proběhl."
  def qual_so?(view) do
    q = view.qual
    q.done and (q.qso > 0 or match?(%{owner: :qual, so: true}, view.run))
  end

  @doc "Pozice v kvalifikaci slovy, např. „Kvalifikace · sada 7 · řada CD“."
  def pos_text(view, preset) do
    q = view.qual

    cond do
      qual_so?(view) ->
        running = if match?(%{owner: :qual, so: true}, view.run), do: 1, else: 0
        "Rozstřel na 1 šíp · kolo #{q.qso + running}"

      q.done ->
        "Kvalifikace dokončena"

      preset.shifts == 2 ->
        "#{phase_name(q.phase)} · sada #{q.set} · řada #{view.shift}"

      true ->
        "#{phase_name(q.phase)} · sada #{q.set}"
    end
  end

  def el_pos_text(view), do: "#{el_phase_name(view.elim.phase)} · sada #{view.elim.set}"

  def stage_text(nil), do: ""

  def stage_text(run) do
    st = %{prep: "Nástup", shoot: "Střelba", end: "Konec sady"}[run.stage]
    if run.paused, do: "POZASTAVENO – #{st}", else: st
  end

  @doc "Souhrn předvolby bez výpočtů: počty a délka sady."
  def summary(p, with_break \\ true) do
    cat =
      if p.kind == :q or
           String.contains?(String.downcase(p.name), String.downcase(cat_name(p.cat))),
         do: "",
         else: cat_name(p.cat) <> " · "

    case p.kind do
      :f when p.cat == :ind ->
        "#{cat}#{sipy(p.apset)} · #{p.spa} s na šíp, střídavě"

      :f ->
        "#{cat}#{sipy(p.apset)} · sada #{p.apset * p.spa} s na stranu"

      :e ->
        "#{cat}trénink #{sady(p.t_sets)} · #{sipy(p.apset)} · sada #{p.apset * p.spa} s"

      :q ->
        base =
          "#{plural(p.shifts, "řada", "řady", "řad")} · trénink #{sady(p.t_sets)} · kvalifikace #{sady(p.q_sets)} · #{sipy(p.apset)} · sada #{p.apset * p.spa} s"

        if with_break,
          do: base <> " · přestávka " <> if(p.brk > 0, do: "po #{p.brk}. sadě", else: "–"),
          else: base
    end
  end

  @doc "Celý souhrn pro notebook: číslo a jednotka se nerozdělí na dva řádky."
  def summary_nbsp(p), do: Regex.replace(~r/(\d) s\b/u, summary(p), "\\1\u00a0s")

  @doc "Velmi krátká charakteristika do seznamu: řady · sady · šípů v sadě · čas na sadu."
  def short_info(p) do
    shifts = if p.kind == :q, do: p.shifts, else: 1

    sets =
      case p.kind do
        :q -> "#{p.t_sets} + #{p.q_sets} sad"
        :e -> "trénink #{p.t_sets}"
        :f -> nil
      end

    [plural(shifts, "řada", "řady", "řad"), sets, sipy(p.apset), "#{p.apset * p.spa} s"]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end
end
