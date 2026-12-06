# Archery Clock gen3

Časomíra pro lukostřelecké závody: Raspberry Pi 3, třímístný 7segmentový displej
(řadiče číslic), bzučák a webové rozhraní přes Wi-Fi.

| Dokument | Obsah |
|---|---|
| `docs/popis_zavodu.md` | průběh závodu a požadavky |
| `docs/navrh_UI.md` | návrh uživatelského rozhraní |
| `docs/wireframes.html` | spustitelný prototyp – **referenční chování** |
| `docs/technicky_navrh.md` | technický návrh (architektura, časování, síť, PIN) |
| `docs/manual/Archery_Clock_gen3_manual.pdf` | uživatelský manuál |

## Struktura (Nerves „poncho“)

| Adresář | Co obsahuje |
|---|---|
| `arclock_core/` | logika závodu (`Arclock.Race.Core` – čistá funkce, `Arclock.Race.Server`), předvolby, nastavení a PIN, atomické ukládání, displej a bzučák (behaviour + simulace) |
| `arclock_ui/` | Phoenix + LiveView (`ArclockWeb`) |
| `arclock_firmware/` | Nerves pro RPi 3: GPIO ovladače, Wi-Fi přístupový bod, konfigurace |

## Vývoj na notebooku

Verze nástrojů jsou v `.tool-versions` (asdf): Erlang/OTP 29, Elixir 1.20 (OTP musí mít stejnou hlavní verzi jako systém Nerves pro Pi).

```sh
cd arclock_ui
mix deps.get
mix phx.server          # http://localhost:4000 – simulovaný displej a bzučák
```

Testy všech částí: `./test_all.sh`

Pro hostové testy `arclock_firmware` je potřeba systémová knihovna libmnl
(Fedora: `sudo dnf install libmnl-devel`, Debian: `apt install libmnl-dev`).

## Firmware

```sh
cd arclock_firmware
export MIX_TARGET=rpi3 MIX_ENV=prod
mix deps.get
mix firmware            # vyžaduje fwup
mix burn                # zápis na SD kartu
mix upload 192.168.4.1  # aktualizace po Wi-Fi (SSH klíč)
```

Wi-Fi: SSID **ArcheryClock**, adresa **http://192.168.4.1** nebo **http://casomira**.
Výchozí heslo Wi-Fi: **whiteblinkingdot** (při sestavení lze změnit
proměnnou `ARCLOCK_WIFI_PSK`).

## Stav

Hotová kostra (krok 1 postupu v `docs/technicky_navrh.md`, kap. 12):

* `arclock_core` – vestavěné předvolby a validace, nastavení (tón/mezera, PIN
  PBKDF2, `pin_version`), ukládání s verzí a CRC, kód znaků, displej (init „888“,
  test), neblokující bzučák, `Race.Core` (stav, displej v klidu, servisní povely),
  `Race.Server` (tiky na absolutní čas s epochou, efekty, PubSub).
* `arclock_ui` – zástupná stránka se zrcadlem displeje a testem bzučáku/displeje.
* `arclock_firmware` – GPIO ovladače, piny z v2, port 80, AP + DHCP + DNS.

Zbývá v dalších krocích: logika závodu (krok 2–3), obrazovky z prototypu a PIN
v UI (krok 4), vlastní `config.txt` – vypnout SPI a vestavěnou Wi-Fi, USB
adaptér, obnovení PINu z USB disku (krok 5).
