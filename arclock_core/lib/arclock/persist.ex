defmodule Arclock.Persist do
  @moduledoc """
  Ukládání do `data_dir` (na Pi `/data/arclock`).

  Formát souboru: `"AC3"`, verze schématu (1 B), CRC32 obsahu (4 B),
  `:erlang.term_to_binary/1`. Při chybě CRC, neznámé verzi nebo poškozeném
  obsahu vrací `{:error, _}` a volající použije výchozí hodnoty.

  Zápis je atomický: `name.tmp` → fsync → rename. Při výpadku napájení
  zůstane vždy platná stará nebo nová verze.
  """

  @magic "AC3"

  def data_dir, do: Application.get_env(:arclock_core, :data_dir, Path.expand("_data"))

  def path(name), do: Path.join(data_dir(), "#{name}.etf")

  @spec write(String.t(), non_neg_integer, term) :: :ok | {:error, term}
  def write(name, version, term) when version in 0..255 do
    payload = :erlang.term_to_binary(term)
    data = [@magic, <<version, :erlang.crc32(payload)::32>>, payload]
    target = path(name)
    tmp = target <> ".tmp"

    with :ok <- File.mkdir_p(Path.dirname(target)),
         {:ok, io} <- :file.open(tmp, [:write, :raw, :binary]),
         :ok <- write_sync(io, data),
         :ok <- File.rename(tmp, target) do
      :ok
    end
  end

  @spec read(String.t(), non_neg_integer) :: {:ok, term} | {:error, term}
  def read(name, version) do
    with {:ok, bin} <- File.read(path(name)) do
      decode(bin, version)
    end
  end

  @doc false
  def decode(<<@magic, v, crc::32, payload::binary>>, version) do
    cond do
      v != version -> {:error, {:version, v}}
      :erlang.crc32(payload) != crc -> {:error, :crc}
      true -> safe_binary_to_term(payload)
    end
  end

  def decode(_, _), do: {:error, :format}

  defp write_sync(io, data) do
    try do
      with :ok <- :file.write(io, data), do: :file.sync(io)
    after
      :file.close(io)
    end
  end

  defp safe_binary_to_term(payload) do
    {:ok, :erlang.binary_to_term(payload, [:safe])}
  rescue
    ArgumentError -> {:error, :term}
  end
end
