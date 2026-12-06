defmodule Arclock.Race.Core do
  @moduledoc """
  Logika závodu jako čistá funkce: `handle(state, event, now_ms) -> {state, [effect]}`.

  Bez vedlejších účinků a bez hodin – čas přichází jako parametr, efekty
  provádí `Arclock.Race.Server`. Referenční chování je prototyp
  `docs/wireframes.html` (kap. 4 technického návrhu).

  Efekty:

    * `{:display, text}` – 3 znaky na displej
    * `{:beep, n}` – n pípnutí (přeruší probíhající)
    * `{:persist, snapshot}` – uložit pozici
    * `{:schedule_tick, at_ms}` – tik v monotónním čase `at_ms`
    * `:cancel_ticks` – zahodit naplánované tiky
    * `:display_test`

  > Kostra: zatím jen stav a servisní povely. Kvalifikace, dostřel, přestávka,
  > eliminace a finále přibudou v kroku 2 postupu implementace.
  """

  alias Arclock.Presets

  defstruct presets: [],
            active: %{q: "terc", e: "e-ind", f: "f-ind"},
            qual: %{phase: :training, set: 1, period: 0, done: false, qso: 0, offer_break: false},
            elim: %{phase: :training, set: 1},
            fin: %{set: 1, starter: 0},
            run: nil,
            idle_display: :program,
            modal: nil,
            epoch: 0

  @type t :: %__MODULE__{}
  @type effect ::
          {:display, String.t()}
          | {:beep, non_neg_integer}
          | {:persist, term}
          | {:schedule_tick, integer}
          | :cancel_ticks
          | :display_test

  @spec new(keyword) :: t
  def new(opts \\ []), do: struct(__MODULE__, opts)

  @doc "Efekty po startu (co ukázat na displeji)."
  @spec boot(t) :: {t, [effect]}
  def boot(state), do: {state, [{:display, display_text(state)}]}

  @spec handle(t, term, integer) :: {t, [effect]}
  def handle(state, {:cmd, {:test_beep, n}}, _now) when n in 1..3, do: {state, [{:beep, n}]}
  def handle(state, {:cmd, :test_display}, _now), do: {state, [:display_test]}

  # Neplatný nebo zatím neimplementovaný povel se tiše zahodí (kap. 4.3).
  def handle(state, _event, _now), do: {state, []}

  @doc "Co ukazuje displej mimo odpočet."
  def display_text(%{run: nil, idle_display: :blank}), do: "   "
  def display_text(%{run: nil, idle_display: :dash}), do: "---"
  def display_text(%{run: nil} = s), do: program_text(s)

  # Pozice v kvalifikaci, např. „A 7“; po dokončení „---“, při rozstřelu zhasnuto (posDisp v prototypu).
  defp program_text(%{qual: %{done: true, qso: qso}}), do: if(qso > 0, do: "   ", else: "---")

  defp program_text(%{qual: q} = s) do
    shifts = s |> active_preset(:q) |> Map.get(:shifts, 1)
    shift = shifts |> order(q.set) |> Enum.at(q.period)
    String.first(shift) <> String.pad_leading(Integer.to_string(q.set), 2)
  end

  @doc "Pořadí řad v sadě: 1 řada `[AB]`; 2 řady – lichá sada `[AB, CD]`, sudá `[CD, AB]`."
  def order(1, _set), do: ["AB"]
  def order(2, set) when rem(set, 2) == 1, do: ["AB", "CD"]
  def order(2, _set), do: ["CD", "AB"]

  def active_preset(s, kind), do: Presets.find(s.presets, s.active[kind])

  @doc "Stav pro LiveView (rozesílá se přes PubSub)."
  def view_state(s) do
    s
    |> Map.take([:active, :qual, :elim, :fin, :run, :idle_display, :modal])
    |> Map.put(:display, if(s.run, do: nil, else: display_text(s)))
  end
end
