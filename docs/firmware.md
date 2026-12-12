# Archery Clock – sestavení a správa firmwaru

Verze 0.1 · 6. 12. 2026 · navazuje na `technicky_navrh.md` (kap. 1.1 Proč Nerves, kap. 9)

Tento dokument popisuje, jak se z projektu vyrobí firmware pro Raspberry Pi, jak se
zapíše na SD kartu, jak se časomíra aktualizuje, zálohuje a opravuje.

> Ovladač USB Wi-Fi adaptéru přibude s vlastním sestavením systému Nerves
> (`technicky_navrh.md`, kap. 8.2). Do té doby vysílá vestavěná Wi-Fi (kap. 8.3).

## 1. Co je firmware

Firmware je **jeden soubor** `arclock_firmware.fw` (desítky MB). Obsahuje minimální
Linux, Erlang/Elixir a celou aplikaci časomíry. Na Pi se nic dalšího neinstaluje
ani nenastavuje.

SD karta s firmwarem má tyto oddíly:

| Oddíl | Obsah | Zápis |
|---|---|---|
| boot A, rootfs A | firmware – verze A | jen při aktualizaci |
| boot B, rootfs B | firmware – verze B | jen při aktualizaci |
| `/data` (zbytek karty) | předvolby, nastavení, pozice závodu (`/data/arclock/*.etf`), nastavení Wi-Fi | aplikace, atomicky |

Systém běží **jen pro čtení**. Vytažení napájení ho proto nepoškodí. Jediné, co se
během provozu zapisuje, jsou malé soubory v `/data`, a to tak, že vždy zůstane
platná stará nebo nová verze (`technicky_navrh.md`, kap. 7).

Aktualizace zapíše novou verzi do **neaktivního** oddílu (A nebo B) a přepne na něj.
Předchozí verze tak na kartě zůstává jako záloha (kap. 6).

## 2. Příprava notebooku (jednou)

Podrobný postup od čistého systému: příručka programátora `docs/navrh_a_implementace.md`, příloha A. Stručně:

| Co | Jak |
|---|---|
| Erlang/OTP 29, Elixir 1.20 | `asdf install` v adresáři projektu (`~/github/arclock`) (verze jsou v `.tool-versions`). Hlavní verze OTP musí odpovídat systému Nerves pro Pi (u `nerves_system_rpi3` 2.2 je to OTP 29). |
| Hex, rebar, Nerves | `mix local.hex --force && mix local.rebar --force && mix archive.install hex nerves_bootstrap` |
| fwup | Nástroj pro zápis firmwaru. Na Fedoře balíček `.rpm` z https://github.com/fwup-home/fwup/releases (`sudo dnf install ./fwup-*.rpm`). |
| squashfs-tools | `sudo dnf install squashfs-tools` (na tomto notebooku už je) |
| util-linux-script | `sudo dnf install util-linux-script` – program `script`, který potřebují `mix burn` a `mix upload` (na tomto notebooku od 12. 12. 2026 je) |
| SSH klíč | `~/.ssh/id_rsa.pub`, `id_ecdsa.pub` nebo `id_ed25519.pub`. Při sestavení se vloží do firmwaru; jen s ním jde časomíru aktualizovat po Wi-Fi a přihlásit se do konzole. Bez klíče sestavení skončí chybou. |
| libmnl-devel | jen pro testy firmwaru na notebooku (`sudo dnf install libmnl-devel`) |

Při prvním sestavení si Nerves stáhne systém pro Raspberry Pi 3 a překladač
(několik set MB, do `~/.nerves`). Další sestavení už jsou rychlá.

## 3. Sestavení firmwaru

```sh
cd ~/github/arclock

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

`mix deps.get` s `MIX_TARGET=rpi3` poprvé stáhne systém Nerves pro Pi a překladač
(asi 500 MB do `~/.nerves`). `mix assets.deploy` vytvoří i kopie souborů s otiskem
v názvu (`priv/static`); git je ignoruje.

### Vlastní config.txt

Raspberry Pi při zapnutí čte `config.txt` ze zaváděcího oddílu. Časomíra má vlastní
`arclock_firmware/config/rpi3/config.txt` – výchozí soubor systému s jedinou změnou
`dtparam=spi=off` (GPIO 9, 10 a 11 jsou piny SPI0 a displej je používá jako
výstupy). Do firmwaru ho dostane kopie `config/rpi3/fwup.conf` ze systému, která se
od originálu liší jen cestou ke `config.txt`.

**Při povýšení `nerves_system_rpi3`** zkopírujte nový
`~/.nerves/artifacts/nerves_system_rpi3-portable-<verze>/images/fwup.conf` do
`config/rpi3/fwup.conf` a zopakujte změnu řádku `file-resource config.txt`
(i komentář na začátku). Zastaralou kopii odhalí `./test_all.sh`.

Volitelné proměnné prostředí při sestavení:

| Proměnná | Význam | Výchozí |
|---|---|---|
| `ARCLOCK_WIFI_PSK` | heslo Wi-Fi sítě ArcheryClock | `whiteblinkingdot` |
| `SECRET_KEY_BASE` | klíč pro podpis relací prohlížečů | při každém sestavení nový. Po aktualizaci proto musí ovládající zadat PIN znovu. |

### Verze a archiv

**Číslo verze** má tvar `hlavní.vedlejší.oprava` (např. `3.0.0`) a je jedno pro
celý projekt: soubor `VERSION` v kořeni repozitáře. Čtou ho `mix.exs` všech tří
částí, takže stejné číslo nese firmware (metadata `.fw`, `nerves_fw_version`)
i rozhraní (Nastavení → Systém). Hlavní číslo je generace časomíry: 2 byla verze
z roku 2021 (větev `v2`), 3 je tento projekt.

| Změna | Příklad | Zvýšit |
|---|---|---|
| oprava chyby, drobná úprava vzhledu | 3.0.0 → 3.0.1 | opravu |
| nová funkce, nová předvolba, změna ovládání | 3.0.1 → 3.1.0 | vedlejší (oprava = 0) |
| zásadně nová generace (jiný hardware, nekompatibilní uložená data) | 3.1.0 → 4.0.0 | hlavní |

Starší tagy `v0.1.4`–`v0.1.7` pocházejí z oživení na Pi (před přečíslováním na 3.0.0).

**Vydání nové verze** (příklad pro 3.0.1):

1. Zvyšte číslo v `VERSION`, commitněte a označte tagem – `test_all.sh` hlídá,
   že tag souhlasí se souborem `VERSION`:

   ```sh
   echo 3.0.1 > VERSION
   git commit -am "Verze 3.0.1: <co je nového>"
   git tag v3.0.1
   ./test_all.sh
   ```

2. Sestavte firmware (kap. 3) a zkopírujte ho do adresáře `firmware/` v repozitáři
   (git ho ignoruje; drží se v něm jen poslední verze – předchozí soubor smažte):

   ```sh
   cp arclock_firmware/_build/rpi3_prod/nerves/images/arclock_firmware.fw firmware/arclock-3.0.1.fw
   ```

3. Pošlete commit s tagem na GitHub a vystavte vydání; předchozí vydání smažte
   (tag v gitu zůstane, starší verzi lze z něj kdykoli sestavit):

   ```sh
   git push origin main v3.0.1
   gh release create v3.0.1 firmware/arclock-3.0.1.fw --verify-tag --title "3.0.1 – <co je nového>" --notes "<popis>"
   gh release delete v3.0.0 --yes
   ```

   Na https://github.com/zmej/arclock/releases je tak vždy jen aktuální firmware;
   odtud ho lze zapsat na kartu i z jiného počítače.

4. Nahrajte firmware do časomíry (kap. 5.1).

## 4. První instalace a oživení

### 4.1 SD karta – výběr a nákup

Raspberry Pi 3 používá kartu **microSD**. Firmware potřebuje necelých **900 MB**:

| Oddíl | Velikost |
|---|---|
| zaváděcí oddíly a systém, dvakrát (A/B pro bezpečné aktualizace, kap. 1) | ~350 MB |
| data časomíry `/data` (předvolby, nastavení, pozice) | nejméně 512 MB |
| **celkem** | **~870 MB** |

Oddíl `/data` se při zápisu roztáhne přes celý zbytek karty (u karty 16 GB má
asi 14,5 GB). Časomíra ale zapisuje jen malé soubory, takže stačí jakákoli karta
**od 1 GB**; větší nic nepřinese.

Doporučení pro nákup:

* **8–32 GB** – kvůli ceně a dostupnosti (menší se skoro neprodávají).
  I karty 64 GB a větší fungují: `mix burn` přepíše celou kartu včetně
  formátování z výroby.
* **Odolnější typ** – „High Endurance“ nebo průmyslová (např. SanDisk High
  Endurance, Samsung PRO Endurance). Kvalitnější řadič lépe snáší náhlé odpojení
  napájení, které se na střelnici stává.
* **Značková karta od důvěryhodného prodejce** – padělky s falešnou kapacitou jsou
  u microSD běžné.
* **Rychlost nehraje roli** – časomíra zapisuje jen malé soubory.
* **Kupte dvě**: jednu do časomíry, druhou se stejným firmwarem jako zálohu
  (výměna trvá minutu). Kartu s v2 si nechte navíc a označte ji.
* Notebook potřebuje čtečku microSD (nebo adaptér microSD → SD / USB).

### 4.2 Výroba SD karty

Ověřený postup (12. 12. 2026, Fedora, vestavěná čtečka notebooku, karta 16 GB).
Zápis přepíše celou kartu.

**Co potřebujete:** soubor firmwaru a program `fwup` (kap. 2).

* **Firmware z archivu** (doporučeno, hlavně pro záložní kartu):
  `~/github/arclock/firmware/arclock-<verze>.fw`, nebo stažený z
  https://github.com/zmej/arclock/releases (`gh release download v<verze> -R zmej/arclock`)
  – verze, která právě běží v časomíře (Nastavení → Systém).
* **Nově sestavený firmware** (kap. 3):
  `~/github/arclock/arclock_firmware/_build/rpi3_prod/nerves/images/arclock_firmware.fw`.

**Postup:**

1. **Vložte kartu do čtečky.** Fedora ji může sama připojit a otevřít v okně
   správce souborů.
2. **Zavřete okno správce souborů (Nautilus) s kartou.** Dokud je otevřené,
   kartu nejde odpojit a zápis skončí chybou `umount: … target is busy`.
3. **Zjistěte, které zařízení je karta:**

   ```sh
   lsblk -o NAME,SIZE,TRAN,MODEL,LABEL
   ```

   Hledejte velikost vložené karty: vestavěná čtečka ji má jako `mmcblk0`,
   USB čtečka jako `sdb`, `sdc`… (16GB karta ukáže asi 14,8G, 32GB asi 29,7G).
   **Pozor na připojené USB disky** – mají také jména `sdX`; zapsání na
   nesprávné zařízení ho celé smaže.
4. **Zapište firmware** – v normálním terminálu (ptá se na heslo pro `sudo`);
   za `-d` zařízení z bodu 3.

   *Soubor z archivu* (za `-i` soubor firmwaru):

   ```sh
   sudo fwup -a -t complete -d /dev/mmcblk0 \
     -i ~/github/arclock/firmware/arclock-3.0.0.fw
   ```

   *Právě sestavený firmware* (kap. 3) – totéž přes Mix:

   ```sh
   cd ~/github/arclock/arclock_firmware
   MIX_TARGET=rpi3 MIX_ENV=prod mix burn -d /dev/mmcblk0
   ```

   `mix burn` se ještě zeptá `Use 14.77 GiB memory card found at /dev/mmcblk0? [Yn]`
   – zkontrolujte velikost a potvrďte `Y`. Zápis trvá asi minutu a skončí
   výpisem `Success!`.
5. **Kontrola:** `lsblk /dev/mmcblk0` musí ukázat 7 oddílů (`AUTOBOOT`,
   `BOOT-A`, … a největší oddíl `/data` přes zbytek karty).
6. **Kartu vytáhněte** (po `Success!` jsou data zapsaná) a **popište ji verzí**
   firmwaru, např. „časomíra 3.0.0“.
7. **Záložní karta:** stejný postup s druhou kartou a stejným souborem.

Nová karta má výchozí nastavení: PIN 5678, vestavěné předvolby. Vlastní
předvolby a PIN z běžící časomíry přenese záloha dat (kap. 8). Při prvním
spojení přes SSH ohlásí notebook změněný klíč hostitele (kap. 7).

**Pozor: úloha `complete` smaže i oddíl `/data`**, tedy vlastní předvolby
a nastavení. U karty, která už v časomíře byla a data chcete zachovat, použijte
úlohu `upgrade` (kap. 5.3), nebo data předem zálohujte (kap. 8).

`mix burn` potřebuje program `script` (balíček `util-linux-script`, kap. 2);
bez něj skončí `script: command not found` – pak použijte `fwup` výše.

### 4.3 Oživení časomíry s novou kartou

Postup pro první zapnutí nové karty i po výměně karty. Zapisujte si, co
funguje a co ne; při problému pošlete výsledek i výpis logu (bod 7).

Potřebujete: časomíru, kartu s firmwarem, telefon, notebook se SSH klíčem, ze
kterého byl firmware sestaven, stopky (telefon) a USB flash disk FAT32
s prázdným souborem `arclock-reset-pin` (pro bod 10).

1. **Vložení karty.** Časomíra vypnutá, kartu v2 vyndejte a odložte, vložte novou
   kartu.
2. **Zapnutí.** Během prvních 10–15 s může displej ukazovat cokoli nebo nic
   (piny ještě neřídí časomíra). Potom ukáže `888` (inicializace řadičů, 2 s)
   a pak pozici závodu (`A 1`).
   *Když `888` nepřijde do minuty:* Pi nenaběhlo – zkontrolovat napájení
   a kartu, případně ji zapsat znovu.
3. **Wi-Fi.** Asi 20 s po zapnutí se v telefonu objeví síť **ArcheryClock**
   (heslo `whiteblinkingdot`, nebo jiné zadané při sestavení – kap. 3). Telefon
   může hlásit „bez internetu“ – zůstaňte připojeni. Otevřete
   **http://192.168.4.1** (nebo http://casomira). Nahoře musí být zelené
   **● spojeno** a štítek **🔒 Sledování**; zrcadlo displeje ukazuje totéž co
   časomíra.
4. **PIN.** Klepněte na **Ovládat – zadat PIN**, zadejte **5678**. Štítek se změní
   na **🔓 Ovládání**. V Nastavení → Přístup – PIN hned nastavte vlastní PIN.
5. **Displej.** Nastavení → Test displeje → **Projít všechny znaky**. Na všech
   třech číslicích musí postupně svítit `8`, `0`–`9`, `A`–`D`, `-` a prázdno,
   stejně jako na zrcadle v prohlížeči.
   *Některá číslice nereaguje nebo ukazuje nesmysly:* zapojení vodičů (piny
   v `technicky_navrh.md`, kap. 2.1), nebo zapnuté SPI (kap. 9 – číslice
   uprostřed používá GPIO 9/10/11).
6. **Bzučák.** Nastavení → Bzučák → tlačítka **1× 2× 3×**. Případně upravte délku
   tónu a mezery. Vyzkoušejte přepínač **🔇 Vypnutý** (červená lišta nahoře)
   a zase ho zapněte.
7. **SSH konzole.** Notebook připojte k Wi-Fi ArcheryClock a spusťte
   `ssh 192.168.4.1`. V konzoli:

   | Příkaz | Očekávaný výsledek |
   |---|---|
   | `Nerves.Runtime.firmware_valid?()` | `true` – firmware je potvrzený, půjdou aktualizace po Wi-Fi |
   | `Path.wildcard("/dev/spidev*")` | `[]` – SPI je vypnuté |
   | `Arclock.Net.Wifi.status()` | `active: "wlan0"`, `active_usb: false` – vysílá vestavěná Wi-Fi |
   | `RingLogger.next` | výpis logu; hledejte `[error]` |

   Konzoli opustíte příkazem `exit`.
8. **Časování.** Na Závodu stiskněte **START** a zároveň spusťte stopky. Nástup
   (10 s) a sada (180 s) musí skončit 3 pípnutími po **190 s**; odchylka víc
   než půl sekundy je chyba. Během sady vyzkoušejte **Pauza / Pokračovat**.
9. **Výpadek napájení.** V Předvolbách duplikujte vestavěnou předvolbu
   a uložte ji pod novým názvem. Spusťte sadu a uprostřed ní **vytáhněte
   napájení**. Po zapnutí musí displej ukazovat `---` a prohlížeč dialog
   **Závod byl přerušen** se správnou pozicí; **Pokračovat** vrátí pozici na
   displej. Nová předvolba i vlastní PIN musí zůstat.
   *Prohlížeč se nepřipojí:* telefon nebo tablet při výpadku sítě přešel na jinou
   Wi-Fi nebo mobilní data a k síti bez internetu se sám nevrátil – znovu ho
   připojit k ArcheryClock (viz kap. 9).
10. **Obnovení PINu z USB disku.** Časomíru vypněte, zasuňte flash disk se
    souborem `arclock-reset-pin`, zapněte. Do 20 s po startu časomíry zazní
    **5 pípnutí** a platí PIN 5678. Disk vytáhněte a nastavte zase vlastní PIN.
11. **Aktualizace po Wi-Fi.** Na notebooku znovu sestavte firmware a nahrajte ho
    podle kap. 5.1 (`mix upload 192.168.4.1`). Časomíra se restartuje a předvolby
    i nastavení musí zůstat. Ověří se tím postup, kterým se časomíra bude dál
    aktualizovat bez vyndávání karty.
12. **Dosah Wi-Fi na střelnici.** S telefonem obejděte časomíru – před displejem,
    po stranách, **za displejem** – a ve vzdálenostech, kde stojí stolek
    rozhodčího. Zapište, kde se objeví **● spojení přerušeno**. Výsledek rozhodne,
    jak naléhavý je USB adaptér s anténou (`technicky_navrh.md`, kap. 8.2).

Když vše projde, je časomíra připravená ke zkušebnímu provozu na tréninku
(`technicky_navrh.md`, kap. 12, krok 7). Kartu v2 si nechte jako zálohu.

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

Výpis skončí `Success!` (hláška `stty: … Inappropriate ioctl` při spuštění
mimo terminál nevadí) a Pi se restartuje. `mix upload` potřebuje program
`script` (kap. 2); bez něj skončí *Required program not found: script*.
Náhrada bez něj – totéž, co dělá `upload.sh` – nahraje i soubor z archivu:

```sh
cat _build/rpi3_prod/nerves/images/arclock_firmware.fw | ssh -s 192.168.4.1 fwup
```

Po restartu ověřte v konzoli verzi
a potvrzení: `Nerves.Runtime.KV.get_active("nerves_fw_version")`,
`Nerves.Runtime.firmware_valid?()`. Když nová verze nenaběhne celá (např. chyba
v konfiguraci webového serveru), zůstane nepotvrzená a další nahrání se odmítne
hlášením *It doesn't look like either the A or B partitions are active*. Pak
`Nerves.Runtime.revert(reboot: true)` vrátí předchozí verzi a opravenou lze nahrát znovu.

**Notebook u časomíry s internetem:** připojte ho k domácí síti kabelem (nebo
USB tetheringem z telefonu) a Wi-Fi k ArcheryClock. Kabel má ve Fedoře přednost,
internet tedy jde dál po kabelu.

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

Bez `util-linux-script` (Fedora, kap. 4.2) totéž přímo přes `fwup`, zařízení
karty zjistí `lsblk`:

```sh
sudo fwup -a -t upgrade -d /dev/mmcblk0 -i ~/github/arclock/firmware/arclock-<verze>.fw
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

Heslo se nezadává – jen klíč, se kterým byl firmware sestaven. Po výměně karty
(nebo když na 192.168.4.1 dřív odpovídala časomíra v2) hlásí SSH
*REMOTE HOST IDENTIFICATION HAS CHANGED*: Pi má nový klíč hostitele. Starý
záznam smaže `ssh-keygen -R 192.168.4.1`, při dalším připojení potvrďte `yes`.

Jednorázový příkaz bez interaktivní konzole: `ssh 192.168.4.1 'RingLogger.grep(~r/error/)'`.

| Příkaz | Co dělá |
|---|---|
| `Arclock.Settings.reset_pin()` | obnoví výchozí PIN 5678; ostatní nastavení zůstane |
| `Arclock.Race.Server.view_state()` | aktuální stav závodu |
| `RingLogger.next` | poslední záznamy logu |
| `Nerves.Runtime.revert()` | návrat k předchozí verzi firmwaru (kap. 6) |
| `reboot()` | restart Pi |
| `uptime()`, `ifconfig()` | doba běhu, síťová rozhraní |
| `exit` | odpojení |

### Zapomenutý PIN bez notebooku

1. Na USB flash disk naformátovaný **FAT32** (exFAT ani NTFS Pi nepřečte; disky do
   32 GB bývají z výroby FAT32) uložte prázdný soubor `arclock-reset-pin`
   (bez přípony – pozor, Windows rády přidají `.txt`).
2. Disk zasuňte do Pi a časomíru zapněte.
3. Do 20 s po startu časomíry zazní **5 pípnutí** – PIN je 5678. Ostatní nastavení
   i předvolby zůstanou.
4. Disk vytáhněte. Dokud je zasunutý, obnoví se PIN při každém startu.

Disk se připojuje jen pro čtení, nic se na něj nezapisuje. Bez 5 pípnutí: disk
není FAT32, soubor má jiný název, nebo byl zasunut až po startu.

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
| `mix firmware` / `mix burn`: *fwup not found* / *fwup is required* | nainstalovat fwup (kap. 2) |
| `mix assets.deploy`: *Could not resolve "phoenix-colocated/arclock_ui"* | starší verze aliasu bez `compile`; aktualizovat `arclock_ui/mix.exs` |
| Displej nesvítí nebo některá číslice nereaguje | nejdřív test displeje v Nastavení; je-li zapnuté SPI, piny 9/10/11 nefungují. V konzoli `Path.wildcard("/dev/spidev*")` musí vrátit `[]` (jinak firmware nevznikl s `config/rpi3/config.txt`) |
| Obnovení PINu z USB disku nefunguje | disk musí být FAT32 a soubor přesně `arclock-reset-pin`; log v konzoli: `RingLogger.grep(~r/USB/)` |
| Varování o nesouladu verze Erlang/OTP | verze v `.tool-versions` neodpovídá systému Nerves; po aktualizaci `nerves_system_rpi3` ověřit jeho verzi OTP v CHANGELOG systému |
| `mix upload`: odmítnuto, firmware není potvrzený | předchozí aktualizace ještě nedoběhla nebo se nepotvrdila; restart Pi, případně `Nerves.Runtime.revert()` |
| `mix upload`: *host key verification failed* | po nové instalaci má Pi nový klíč hostitele; smazat záznam: `ssh-keygen -R 192.168.4.1` |
| Telefon nevidí síť ArcheryClock | Pi ještě startuje (15 s). S adaptérem: vytáhnout ho z USB – do pár sekund začne vysílat vestavěná Wi-Fi; pak zkontrolovat adaptér a anténu |
| Slabý signál, i když je adaptér připojený | poškozená anténa nebo kabel: Nastavení → Wi-Fi časomíry → **Jen vestavěná**, nebo adaptér vytáhnout. V konzoli: `Arclock.Net.Wifi.status()` |
| Stránka se neotevře | adresa `http://` (ne `https://`); zkusit `http://192.168.4.1` |
| Po restartu nebo výpadku časomíry se prohlížeč nepřipojí | zařízení přešlo na jinou síť. Znovu připojit k ArcheryClock; v nastavení sítě zapnout automatické připojení a (Android) „zůstat připojeno bez internetu“. V konzoli `cat "/proc/net/arp"` ukáže zařízení, která jsou v síti |
| Zrcadlo displeje v prohlížeči zamrzá na sekundy, časomíra sama běží správně | viz *Zamrzání rozhraní přes Wi-Fi* níže. Kontrola v konzoli: `RingLogger.grep(~r/Transport/)` musí ukazovat `:websocket`, ne `:longpoll`; `RingLogger.grep(~r/sporn/u)` hlášku „úsporný režim na wlan0 vypnut“ |

### Zamrzání rozhraní přes Wi-Fi (vyřešeno ve verzi 0.1.4)

Při oživení (12. 12. 2026, Pi 3 B+, Wi-Fi BCM4345/6) rozhraní reagovalo velmi
pomalu a zrcadlo displeje stálo i desítky sekund, ačkoli Pi bylo nevytížené
(load 0,1). Měřeno klientem, který se k LiveView připojí jako prohlížeč
a zapisuje čas každé zprávy (časomíra posílá během sady 2 zprávy za sekundu):

| Stav | Zaseknutí > 1,5 s | Nejdelší |
|---|---|---|
| původní stav | 5 za minutu | 25 s |
| klient posílá ping každých 0,2 s | 1 za 100 s | 3 s |
| Pi: úsporný režim Wi-Fi vypnutý | 10 za 200 s | 20 s |
| + `tcp_thin_linear_timeouts` | 16 za 200 s | 6 s |
| **0.1.4: vše + prohlížeč posílá ping každých 250 ms** | **0** | **1,2 s** |

Příčiny a opatření:

1. **Long-polling místo WebSocketu.** Když se WebSocket nespojil do 2,5 s,
   prohlížeč přešel na long-polling a pamatoval si to (`sessionStorage`).
   Záloha je vypnutá (`arclock_ui/assets/js/app.js`) – v síti časomíry
   WebSocket vždy funguje.
2. **Ztráty rámců pro klienta v úsporném režimu.** Notebook i telefon mezi
   přenosy „spí“; vestavěná Wi-Fi Pi jim mezitím rámce ztrácí (čítače TCP v Pi:
   stovky vypršení). TCP pak opakuje s exponenciálně rostoucí pauzou a data
   dorazí najednou, až klient sám něco odešle. Opatření:
   * prohlížeč posílá každých 250 ms malou zprávu (`socket.ping`), klient tak
     nespí – hlavní účinek. Heartbeat Phoenixu se zkrátit nedá: jeho interval
     je zároveň timeout a krátké zdržení by shodilo spojení;
   * Pi má vypnutý úsporný režim Wi-Fi (`ArclockFirmware.WifiPowerSave`,
     program `priv/wifi_ps`, protože systém Nerves nemá `iw`);
   * `tcp_thin_linear_timeouts=1` – ztracený paket se opakuje v pravidelných
     intervalech. (Strop `tcp_rto_max_ms` by vyžadoval volbu naslouchajícího
     socketu, kterou Thousand Island nepodporuje; bez něj to stačí.)

USB adaptér s anténou (`technicky_navrh.md`, kap. 8.2) může mít jiný čip; po jeho
zprovoznění měření zopakovat (skript `docs/tools/lvprobe.py`).
| Displej po startu ukazuje `---` | rozběhnutý závod před vypnutím – dialog „Závod byl přerušen“ v prohlížeči |
