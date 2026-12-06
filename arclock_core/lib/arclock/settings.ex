defmodule Arclock.Settings do
  @moduledoc """
  Nastavení: délka tónu a mezery bzučáku, PIN pro ovládání a volba Wi-Fi
  (`wifi_mode`: `:auto` = USB adaptér, jinak vestavěná; `:builtin` = jen vestavěná).

  PIN se ukládá jen jako PBKDF2 hash se solí. `pin_version` se zvýší při každé
  změně PINu – relace ovládajících s jinou verzí ztratí oprávnění (kap. 8a).
  Při poškozeném nebo chybějícím souboru platí `default/0`.
  """

  @file_name "settings"
  @schema 1

  @default_pin "5678"
  @beep_range 100..2000//50
  @iterations 20_000

  @wifi_modes [:auto, :builtin]

  defstruct tone_ms: 600,
            gap_ms: 400,
            pin_salt: nil,
            pin_hash: nil,
            pin_version: 1,
            wifi_mode: :auto

  @type t :: %__MODULE__{}

  def default do
    {:ok, s} = put_pin(%__MODULE__{pin_version: 0}, @default_pin)
    s
  end

  def default_pin, do: @default_pin

  @doc "Načte nastavení z disku, při chybě výchozí."
  def load do
    case Arclock.Persist.read(@file_name, @schema) do
      # struct/2 doplní pole přidaná v novější verzi (soubor ze starší verze).
      {:ok, %__MODULE__{} = s} ->
        s |> Map.from_struct() |> then(&struct(__MODULE__, &1)) |> checked()

      _ ->
        default()
    end
  end

  def save(%__MODULE__{} = s), do: Arclock.Persist.write(@file_name, @schema, s)

  @doc "Délka tónu a mezery: 100–2000 ms po 50 ms."
  def put_beep(s, tone_ms, gap_ms) do
    if tone_ms in @beep_range and gap_ms in @beep_range,
      do: {:ok, %{s | tone_ms: tone_ms, gap_ms: gap_ms}},
      else: {:error, :range}
  end

  def beep_range, do: @beep_range

  @doc "Volba Wi-Fi: `:auto` nebo `:builtin`."
  def put_wifi_mode(s, mode) when mode in @wifi_modes, do: {:ok, %{s | wifi_mode: mode}}
  def put_wifi_mode(_s, _mode), do: {:error, :wifi_mode}

  @doc "Nastaví nový PIN (4–8 číslic) a zvýší `pin_version`."
  def put_pin(s, pin) do
    if valid_pin?(pin) do
      salt = :crypto.strong_rand_bytes(16)
      {:ok, %{s | pin_salt: salt, pin_hash: hash(pin, salt), pin_version: s.pin_version + 1}}
    else
      {:error, :pin_format}
    end
  end

  @doc """
  Sůl a hash nového PINu (4–8 číslic). Výpočet je záměrně pomalý (PBKDF2), proto
  ho dělá volající proces, ne `Race.Server`, aby nezdržel odpočet.
  """
  def hash_new_pin(pin) do
    if valid_pin?(pin) do
      salt = :crypto.strong_rand_bytes(16)
      {:ok, salt, hash(pin, salt)}
    else
      {:error, :pin_format}
    end
  end

  @doc """
  Obnoví výchozí PIN 5678 v běžící časomíře a uloží ho (SSH konzole:
  `Arclock.Settings.reset_pin()`; při startu také USB flash disk se souborem
  `arclock-reset-pin`). Ostatní nastavení zůstane.
  """
  def reset_pin, do: Arclock.Race.Server.reset_pin()

  @doc "Výchozí PIN v daném nastavení (čistá funkce)."
  def reset_pin(s), do: put_pin(s, @default_pin)

  def check_pin(%__MODULE__{pin_salt: salt, pin_hash: h}, pin) when is_binary(pin) do
    valid_pin?(pin) and :crypto.hash_equals(hash(pin, salt), h)
  end

  def valid_pin?(pin), do: is_binary(pin) and String.match?(pin, ~r/\A\d{4,8}\z/)

  defp hash(pin, salt), do: :crypto.pbkdf2_hmac(:sha256, pin, salt, @iterations, 32)

  defp checked(s), do: if(valid?(s), do: s, else: default())

  defp valid?(s) do
    s.wifi_mode in @wifi_modes and s.tone_ms in @beep_range and s.gap_ms in @beep_range and
      is_binary(s.pin_salt) and
      is_binary(s.pin_hash) and is_integer(s.pin_version)
  end
end
