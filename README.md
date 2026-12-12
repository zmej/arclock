# Archery Clock

Časomíra pro lukostřelecké závody: Raspberry Pi 3, třímístný 7segmentový displej
(řadiče číslic), bzučák a webové rozhraní přes Wi-Fi.

| Dokument | Obsah |
|---|---|
| `docs/popis_zavodu.md` | průběh závodu a požadavky |
| `docs/navrh_UI.md` | návrh uživatelského rozhraní |
| `docs/wireframes.html` | spustitelný prototyp – **referenční chování** |
| `docs/technicky_navrh.md` | technický návrh (proč Nerves, architektura, časování, síť, PIN, testy a invarianty) |
| `docs/navrh_a_implementace.md` | **příručka programátora**: architektura, algoritmy, komunikace modulů, úryvky a odkazy do kódu |
| `docs/firmware.md` | sestavení firmwaru, instalace, aktualizace, záloha, SSH konzole |
| `docs/manual/Archery_Clock_manual.pdf` | uživatelský manuál |
| `docs/Archery_Clock_popis_zavodu.pdf` | popis závodu k rozeslání spolu s manuálem (vytváří `docs/tools/popis_pdf.py` z `popis_zavodu.md`) |

**Verze** je v souboru `VERSION` (tvar `hlavní.vedlejší.oprava`; hlavní číslo je
generace časomíry). Vydání a pravidla číslování: `docs/firmware.md`, kap. 3 „Verze a archiv“.
Aktuální firmware: https://github.com/zmej/arclock/releases/latest.

**Předchozí verze (v2, 2021):** jednoduchá aplikace Phoenix na Raspberry Pi OS,
větev [`v2`](../../tree/v2) – přesně verze, která běžela na kartě časomíry;
větev [`v2-2025`](../../tree/v2-2025) – pokusy z června 2025 (běh na notebooku,
volba sekund na šíp). Elektronika: https://github.com/Athwale/Archery-clock.

## Struktura (Nerves „poncho“)

| Adresář | Co obsahuje |
|---|---|
| `arclock_core/` | logika závodu (`Arclock.Race.Core` – čistá funkce, `Arclock.Race.Server`), předvolby, nastavení a PIN, atomické ukládání, displej a bzučák (behaviour + simulace) |
| `arclock_ui/` | Phoenix + LiveView (`ArclockWeb`) |
| `arclock_firmware/` | Nerves pro RPi 3: GPIO ovladače, Wi-Fi přístupový bod, konfigurace |

## Vývoj na notebooku

Příprava počítače s Linuxem (balíčky, asdf, Nerves, SSH klíč): příručka programátora `docs/navrh_a_implementace.md`, příloha A.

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

Podrobně v `docs/firmware.md`. Zkráceně:

```sh
cd arclock_ui && MIX_ENV=prod mix assets.deploy && cd ..
cd arclock_firmware
export MIX_TARGET=rpi3 MIX_ENV=prod
mix deps.get
mix firmware                  # vyžaduje fwup
mix burn                      # nová SD karta (smaže i /data)
mix upload 192.168.4.1        # aktualizace po Wi-Fi, data zůstanou
```

`mix burn` a `mix upload` potřebují ve Fedoře balíček `util-linux-script`.
Přímo přes `fwup` (i pro soubor z archivu; výroba karty krok za krokem:
`docs/firmware.md`, kap. 4.2):

```sh
sudo fwup -a -t complete -d /dev/mmcblk0 -i <soubor.fw>          # nová SD karta
cat <soubor.fw> | ssh -s 192.168.4.1 fwup                         # aktualizace po Wi-Fi
```

Wi-Fi: SSID **ArcheryClock**, adresa **http://192.168.4.1** nebo **http://casomira**.
Výchozí heslo Wi-Fi: **whiteblinkingdot** (při sestavení lze změnit
proměnnou `ARCLOCK_WIFI_PSK`).

## Stav

Hotovo (kroky 1, 2 a 4 postupu v `docs/technicky_navrh.md`, kap. 12, a podstatná část kroku 3):

* `arclock_core` – celá logika závodu v `Race.Core` (kvalifikace s 1–2 řadami,
  trénink, nabídka přestávky, rozstřel po kvalifikaci, dostřel, přestávka,
  eliminace, finále jednotlivců i týmů, pauza, ukončení, předvolby, obnovení po
  restartu); `Race.Server` s tiky na absolutní čas, ukládáním pozice
  a předvoleb a nastavením bzučáku. Testy scénářů z kap. 10.1 a vlastnostní
  testy (StreamData).
* `arclock_ui` – všechny obrazovky z prototypu (Závod, Dostřel, Přestávka,
  Eliminace, Finále, Předvolby s editorem, Nastavení) v LiveView, role
  sledující/ovládající s PINem, dialog po restartu, zvuk v prohlížeči. Testy
  LiveView.
* Wi-Fi: síť vysílá USB adaptér, a když chybí nebo selže, vestavěná Wi-Fi;
  volba Automaticky / Jen vestavěná v Nastavení (kap. 8.3).
* `arclock_firmware` – GPIO ovladače, piny z v2, port 80, AP + DHCP + DNS.

Krok 5: vlastní `config.txt` (vypnuté SPI) a obnovení PINu z USB disku jsou hotové.
Zbývá vlastní systém Nerves s ovladačem USB Wi-Fi adaptéru (kap. 8.2), až bude
adaptér koupený, a oživení na Pi (krok 6) – výběr a výroba SD karty a postup
oživení jsou v `docs/firmware.md`, kap. 4.
