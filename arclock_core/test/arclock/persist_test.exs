defmodule Arclock.PersistTest do
  use ExUnit.Case
  alias Arclock.Persist

  setup do
    name = "t#{System.unique_integer([:positive])}"
    on_exit(fn -> File.rm(Persist.path(name)) end)
    %{name: name}
  end

  test "zápis a čtení", %{name: name} do
    assert :ok = Persist.write(name, 1, %{set: 7, list: [1, 2]})
    assert {:ok, %{set: 7, list: [1, 2]}} = Persist.read(name, 1)
    refute File.exists?(Persist.path(name) <> ".tmp")
  end

  test "jiná verze schématu", %{name: name} do
    :ok = Persist.write(name, 1, :x)
    assert {:error, {:version, 1}} = Persist.read(name, 2)
  end

  test "poškozený obsah", %{name: name} do
    :ok = Persist.write(name, 1, %{a: 1})
    bin = File.read!(Persist.path(name))
    n = byte_size(bin) - 1
    <<head::binary-size(^n), last>> = bin
    File.write!(Persist.path(name), <<head::binary, Bitwise.bxor(last, 1)>>)
    assert {:error, :crc} = Persist.read(name, 1)
    File.write!(Persist.path(name), "nesmysl")
    assert {:error, :format} = Persist.read(name, 1)
  end

  test "chybějící soubor", %{name: name} do
    assert {:error, :enoent} = Persist.read(name, 1)
  end
end
