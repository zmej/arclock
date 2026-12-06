defmodule Arclock.Net.ApChoice do
  @moduledoc """
  Které Wi-Fi rozhraní má vysílat síť časomíry (technický návrh, kap. 8.3).
  Čisté funkce, bez vedlejších účinků.

  Rozhraní: `%{ifname: "wlan1", usb: true}`. Síť vysílá vždy nejvýš jedno.

  * `:auto` – USB adaptér (externí anténa), když je připojený; jinak vestavěná Wi-Fi.
  * `:builtin` – vestavěná Wi-Fi; USB adaptér jen tehdy, když vestavěná chybí.
  """

  @type iface :: %{ifname: String.t(), usb: boolean()}
  @type mode :: :auto | :builtin

  @doc "Rozhraní, které má podle volby vysílat (`nil`, když žádné není)."
  @spec target([iface], mode) :: String.t() | nil
  def target(ifaces, mode) do
    {usb, builtin} = ifaces |> Enum.sort_by(& &1.ifname) |> Enum.split_with(& &1.usb)
    order = if mode == :auto, do: usb ++ builtin, else: builtin ++ usb

    case order do
      [first | _] -> first.ifname
      [] -> nil
    end
  end

  @doc """
  Co udělat teď.

  * `:keep` – vysílá už správné rozhraní,
  * `{:switch, ifname | nil}` – přepnout hned,
  * `:defer` – přepnout až po skončení odpočtu.

  Odkládá se jen dobrovolná změna (např. znovu připojený adaptér), když současné
  rozhraní dál funguje a běží odpočet: přepnutí přeruší spojení na několik sekund.
  Zmizí-li vysílající rozhraní, nebo změnu volby udělal rozhodčí sám
  (`user: true`), přepne se hned.
  """
  @spec decide([iface], mode, String.t() | nil, boolean(), boolean()) ::
          :keep | :defer | {:switch, String.t() | nil}
  def decide(ifaces, mode, active, running, user \\ false) do
    t = target(ifaces, mode)
    present = active != nil and Enum.any?(ifaces, &(&1.ifname == active))

    cond do
      t == active -> :keep
      not present -> {:switch, t}
      user -> {:switch, t}
      running -> :defer
      true -> {:switch, t}
    end
  end
end
