# Archery Clock gen3 – sestavení a správa firmwaru

Verze 0.1 · 6. 12. 2026 · navazuje na `technicky_navrh.md` (kap. 1.1 Proč Nerves, kap. 9)

Tento dokument popisuje, jak se z projektu vyrobí firmware pro Raspberry Pi, jak se
zapíše na SD kartu, jak se časomíra aktualizuje, zálohuje a opravuje.

> Části označené **(krok 5)** se dokončí při oživení na Pi: vlastní `config.txt`
> (vypnuté SPI), ovladač USB Wi-Fi adaptéru, obnovení PINu z USB disku. Bez adaptéru
> vysílá vestavěná Wi-Fi (`technicky_navrh.md`, kap. 8.3).

## 1. Co je firmware

Firmware je **jeden soubor** `arclock_firmware.fw` (desítky MB). Obsahuje minimální
Linux, Erlang/Elixir a celou aplikaci časomíry. Na Pi se nic dalšího neinstaluje
ani nenastavuje.

SD karta s firmwarem má tyto oddíly:

| Oddíl | Obsah | Zápis |
|---|---|---|
| boot A, rootfs A | firmware – verze A | jen při aktualizaci |
| boot B, rootfs B | firmware – verze B | jen při aktualizaci |
| `/data` (512 MB) | předvolby, nastavení, pozice závodu (`/data/arclock/*.etf`), nastavení Wi-Fi | aplikace, atomicky |

Systém běží **jen pro čtení**. Vytažení napájení ho proto nepoškodí. Jediné, co se
během provozu zapisuje, jsou malé soubory v `/data`, a to tak, že vždy zůstane
platná stará nebo nová verze (`technicky_navrh.md`, kap. 7).

Aktualizace zapíše novou verzi do **neaktivního** oddílu (A nebo B) a přepne na něj.
Předchozí verze tak na kartě zůstává jako záloha (kap. 6).

## 2. Příprava notebooku (jednou)

| Co | Jak |
|---|---|
| Erlang/OTP 29, Elixir 1.20 | `asdf install` v adresáři `gen3` (verze jsou v `.tool-versions`). Hlavní verze OTP musí odpovídat systému Nerves pro Pi (u `nerves_system_rpi3` 2.2 je to OTP 29). |
| Hex, rebar, Nerves | `mix local.hex --force && mix local.rebar --force && mix archive.install hex nerves_bootstrap` |
| fwup | Nástroj pro zápis firmwaru. Na Fedoře balíček `.rpm` z https://github.com/fwup-home/fwup/releases (`sudo dnf install ./fwup-*.rpm`). |
| squashfs-tools | `sudo dnf install squashfs-tools` (na tomto notebooku už je) |
| SSH klíč | `~/.ssh/id_rsa.pub`, `id_ecdsa.pub` nebo `id_ed25519.pub`. Při sestavení se vloží do firmwaru; jen s ním jde časomíru aktualizovat po Wi-Fi a přihlásit se do konzole. Bez klíče sestavení skončí chybou. |
| libmnl-devel | jen pro testy firmwaru na notebooku (`sudo dnf install libmnl-devel`) |

Při prvním sestavení si Nerves stáhne systém pro Raspberry Pi 3 a překladač
(několik set MB, do `~/.nerves`). Další sestavení už jsou rychlá.

## 3. Sestavení firmwaru

```sh
cd ~/archery/archery_clock/gen3

# 1. Testy na notebooku
./test_all.sh

# 2. Statické soubory webu (CSS, JS) v produkční podobě
cd arclock_ui
MIX_ENV=prod mix assets.deploy

# 3. Firmware
cd ../arclock_firmware
export MIX_TARGET=rpi3 MIX_ENV=prod
mix deps.get
mix firmware
```

Výsledek: `arclock_firmware/_build/rpi3_prod/nerves/images/arclock_firmware.fw`

Volitelné proměnné prostředí při sestavení:

| Proměnná | Význam | Výchozí |
|---|---|---|
| `ARCLOCK_WIFI_PSK` | heslo Wi-Fi sítě ArcheryClock | `whiteblinkingdot` |
| `SECRET_KEY_BASE` | klíč pro podpis relací prohlížečů | při každém sestavení nový. Po aktualizaci proto musí ovládající zadat PIN znovu. |

### Verze a archiv

* Číslo verze je v `arclock_firmware/mix.exs` (`@version`). Před každým vydáním
  ho zvyšte (např. `0.1.0` → `0.2.0`). Verzi časomíra ukazuje v Nastavení → Systém
  a v SSH konzoli.
* Vydanou verzi označte v gitu: `git tag v0.2.0`.
* Soubor `.fw` uložte mimo git, např. do `~/archery/archery_clock/firmware/arclock-0.2.0.fw`.
  Z archivu lze kdykoli zapsat kteroukoli starší verzi.

## 4. První instalace (nová nebo náhradní SD karta)

SD kartu vložte do čtečky v notebooku:

```sh
cd arclock_firmware
MIX_TARGET=rpi3 MIX_ENV=prod mix burn
```

`mix burn` kartu najde sám (při více kartách se zeptá, případně `mix burn -d /dev/sdX`),
požádá o heslo pro `sudo` a zapíše celý obsah.

**Pozor: `mix burn` (úloha `complete`) smaže i oddíl `/data`**, tedy vlastní předvolby
a nastavení. U karty, která už v časomíře byla a data chcete zachovat, použijte
`mix burn --task upgrade` (kap. 5.3).

Na jiném počítači bez vývojového prostředí stačí `fwup` a soubor firmwaru:

```sh
fwup arclock-0.2.0.fw          # najde SD kartu a zapíše (úloha complete)
```

Náhradní karta: libovolná karta od 1 GB + `mix burn`. Na velikosti karty nezáleží
(v2 měla problém s kartami různých velikostí).

Po vložení karty a zapnutí:

1. Za 10–15 s se na displeji objeví `888` (inicializace řadičů, 2 s) a pak pozice (`A 1`).
2. Telefon připojte k Wi-Fi **ArcheryClock** (heslo viz kap. 3).
3. Otevřete **http://casomira** nebo **http://192.168.4.1**.

## 5. Aktualizace

Aktualizace **zachová** předvolby, nastavení i PIN (oddíl `/data`).

Pi se po aktualizaci restartuje (asi 15 s, displej `888`). Je-li závod rozběhnutý,
otevře se dialog „Závod byl přerušen“. **Aktualizujte proto mezi závody**, ne během nich.

### 5.1 Po Wi-Fi (doporučeno)

1. Notebook připojte k Wi-Fi **ArcheryClock**.
2. Sestavte firmware (kap. 3) a nahrajte ho:

   ```sh
   cd arclock_firmware
   MIX_TARGET=rpi3 MIX_ENV=prod mix upload 192.168.4.1
   ```

3. Firmware se přenese přes SSH (ověří se váš klíč) a zapíše do neaktivního oddílu.
   Pi se restartuje do nové verze.

Novou aktualizaci lze nahrát, až je běžící verze **potvrzená**. To proběhne
automaticky po úspěšném startu aplikace (kap. 6).

### 5.2 Po Wi-Fi bez vývojového prostředí

Na vývojovém notebooku připravte skript a soubor:

```sh
MIX_TARGET=rpi3 MIX_ENV=prod mix firmware.gen.script     # vytvoří upload.sh
```

`upload.sh` a soubor `.fw` stačí zkopírovat na jiný počítač s SSH klíčem, který je
ve firmwaru, a spustit `./upload.sh 192.168.4.1 arclock-0.2.0.fw`.

### 5.3 Přes SD kartu

Kartu vyjměte z Pi, vložte do notebooku a spusťte:

```sh
MIX_TARGET=rpi3 MIX_ENV=prod mix burn --task upgrade     # zachová /data
```

## 6. Návrat k předchozí verzi

* **Automaticky:** nová verze se po startu potvrdí, až úspěšně naběhnou všechny
  části aplikace (`nerves_runtime`, kontrola startu). Pokud nenaběhnou, Pi se samo
  vrátí k předchozí verzi.
* **Ručně**, když nová verze běží, ale chová se špatně: v SSH konzoli (kap. 7)
  zadejte `Nerves.Runtime.revert()`. Pi se restartuje do předchozí verze.
* Na kartě je vždy jen **jedna** předchozí verze. Starší verze se zapíše z archivu
  (kap. 3) přes `mix upload` nebo `fwup`.

## 7. SSH konzole

```sh
ssh 192.168.4.1            # přihlásí se klíčem z ~/.ssh, otevře konzoli Elixiru (IEx)
```

| Příkaz | Co dělá |
|---|---|
| `Arclock.Settings.reset_pin()` | obnoví výchozí PIN 5678; ostatní nastavení zůstane |
| `Arclock.Race.Server.view_state()` | aktuální stav závodu |
| `RingLogger.next` | poslední záznamy logu |
| `Nerves.Runtime.revert()` | návrat k předchozí verzi firmwaru (kap. 6) |
| `reboot()` | restart Pi |
| `uptime()`, `ifconfig()` | doba běhu, síťová rozhraní |
| `exit` | odpojení |

Zapomenutý PIN jde obnovit i bez notebooku: USB flash disk s prázdným souborem
`arclock-reset-pin` zasuňte do Pi a časomíru zapněte **(krok 5)**.

## 8. Záloha a obnovení dat

Data jsou v `/data/arclock/`:

| Soubor | Obsah |
|---|---|
| `presets.etf` | vlastní předvolby, aktivní předvolby |
| `settings.etf` | délka tónu a mezery, PIN (hash) |
| `position.etf` | pozice závodu |

Záloha přes SFTP (notebook v síti ArcheryClock):

```sh
sftp 192.168.4.1
sftp> get /data/arclock/presets.etf
sftp> get /data/arclock/settings.etf
```

Obnovení: `put presets.etf /data/arclock/presets.etf` a restart (`reboot()` v konzoli).
Poškozený nebo neplatný soubor časomíra pozná podle kontrolního součtu a použije
výchozí hodnoty.

Typické použití: přenos předvoleb na náhradní kartu. Zálohujte je proto po každé
větší úpravě předvoleb.

## 9. Řešení problémů

| Příznak | Příčina a řešení |
|---|---|
| `mix firmware`: *No SSH public keys found in ~/.ssh* | chybí SSH klíč; vytvořit `ssh-keygen -t ed25519` |
| `mix firmware` / `mix burn`: *fwup not found* | nainstalovat fwup (kap. 2) |
| Varování o nesouladu verze Erlang/OTP | verze v `.tool-versions` neodpovídá systému Nerves; po aktualizaci `nerves_system_rpi3` ověřit jeho verzi OTP v CHANGELOG systému |
| `mix upload`: odmítnuto, firmware není potvrzený | předchozí aktualizace ještě nedoběhla nebo se nepotvrdila; restart Pi, případně `Nerves.Runtime.revert()` |
| `mix upload`: *host key verification failed* | po nové instalaci má Pi nový klíč hostitele; smazat záznam: `ssh-keygen -R 192.168.4.1` |
| Telefon nevidí síť ArcheryClock | Pi ještě startuje (15 s). S adaptérem: vytáhnout ho z USB – do pár sekund začne vysílat vestavěná Wi-Fi; pak zkontrolovat adaptér a anténu |
| Slabý signál, i když je adaptér připojený | poškozená anténa nebo kabel: Nastavení → Wi-Fi časomíry → **Jen vestavěná**, nebo adaptér vytáhnout. V konzoli: `Arclock.Net.Wifi.status()` |
| Stránka se neotevře | adresa `http://` (ne `https://`); zkusit `http://192.168.4.1` |
| Displej po startu ukazuje `---` | rozběhnutý závod před vypnutím – dialog „Závod byl přerušen“ v prohlížeči |
