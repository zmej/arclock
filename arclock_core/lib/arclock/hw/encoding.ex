defmodule Arclock.HW.Encoding do
  @moduledoc """
  Kód znaků řadiče číslic (beze změny z v2). Každá číslice má 4 vodiče a–d;
  hodnota je 4bitové číslo, bit 3 = a … bit 0 = d.

  | znak | abcd |
  |---|---|
  | `0`–`9` | 0000–1001 |
  | `A` `B` `C` `D` | 1010 1011 1100 1101 |
  | `-` | 1110 |
  | mezera (zhasnuto) | 1111 |
  """

  @codes %{
           ?A => 0b1010,
           ?B => 0b1011,
           ?C => 0b1100,
           ?D => 0b1101,
           ?- => 0b1110,
           ?\s => 0b1111
         }
         |> Map.merge(Map.new(0..9, &{?0 + &1, &1}))

  @blank 0b1111

  @doc "Znaky, které displej umí zobrazit."
  def chars, do: ~c"0123456789ABCD- "

  @doc "Kód jednoho znaku. Neznámý znak se zobrazí zhasnutý."
  def code(char) when is_integer(char), do: Map.get(@codes, char, @blank)

  @doc """
  Převede text na přesně 3 kódy (stovky, desítky, jednotky).
  Kratší text se zarovná doprava, delší se zkrátí na poslední 3 znaky.
  """
  def encode(text) when is_binary(text),
    do: text |> normalize() |> String.to_charlist() |> Enum.map(&code/1)

  @doc "Text upravený na 3 znaky, jak ho displej skutečně ukáže."
  def normalize(text) when is_binary(text) do
    text = String.upcase(text)
    len = String.length(text)
    if len >= 3, do: String.slice(text, (len - 3)..-1//1), else: String.pad_leading(text, 3)
  end

  @doc "Hodnoty vodičů a, b, c, d pro jeden kód (1 = log. 1)."
  def bits(code) when code in 0..15 do
    <<a::1, b::1, c::1, d::1>> = <<code::4>>
    [a, b, c, d]
  end
end
