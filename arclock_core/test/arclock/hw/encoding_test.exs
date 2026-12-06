defmodule Arclock.HW.EncodingTest do
  use ExUnit.Case, async: true
  alias Arclock.HW.Encoding

  test "kódová tabulka z v2" do
    assert Enum.map(~c"0123456789", &Encoding.code/1) == Enum.to_list(0..9)

    assert Enum.map(~c"ABCD- ", &Encoding.code/1) == [
             0b1010,
             0b1011,
             0b1100,
             0b1101,
             0b1110,
             0b1111
           ]
  end

  test "text se zarovná na 3 znaky" do
    assert Encoding.encode("A 7") == [0b1010, 0b1111, 7]
    assert Encoding.encode("7") == [0b1111, 0b1111, 7]
    assert Encoding.encode("1234") == [2, 3, 4]
    assert Encoding.normalize("a 7") == "A 7"
  end

  test "neznámý znak je zhasnutý" do
    assert Encoding.code(?X) == 0b1111
  end

  test "bity a–d" do
    assert Encoding.bits(0b1010) == [1, 0, 1, 0]
    assert Encoding.bits(9) == [1, 0, 0, 1]
  end
end
