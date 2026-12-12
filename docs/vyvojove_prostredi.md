# Archery Clock gen3 – vývojové prostředí na Linuxu

Postup přípravy počítače s Linuxem pro vývoj softwaru časomíry: od čistého
systému po sestavený firmware. Ověřeno na **Fedora 43** (prosinec 2026); pro
Debian/Ubuntu jsou uvedeny odpovídající balíčky.

Co s prostředím jde dělat:

* vyvíjet a testovat celou aplikaci na notebooku – displej a bzučák se
  simulují (`mix phx.server`, `./test_all.sh`),
* sestavit firmware pro Raspberry Pi, zapsat ho na SD kartu a nahrát po Wi-Fi
  (podrobně `docs/firmware.md`).

Architektura a kód: `docs/navrh_a_implementace.md`.

## 1. Přehled

| Součást | Verze | K čemu |
|---|---|---|
| asdf | 0.15 a novější | správce verzí – nainstaluje přesné verze z `.tool-versions` |
| Erlang/OTP | 29.0.3 | běhové prostředí; **hlavní verze musí odpovídat systému Nerves pro Pi** |
| Elixir | 1.20.2 (pro OTP 29) | jazyk aplikace |
| Node.js | 21.7.2 | jen kvůli `.tool-versions`; sestavení webu ho nepotřebuje (esbuild si stáhne vlastní program) |
| fwup | 1.17 | zápis firmwaru na SD kartu a po Wi-Fi |
| squashfs-tools | | sestavení obrazu systému |
| util-linux-script | | program `script` pro `mix burn` a `mix upload` (Fedora) |
| libmnl-devel | | testy firmwaru na notebooku |
| SSH klíč | RSA, ECDSA nebo Ed25519 | vkládá se do firmwaru; jen s ním jde časomíru aktualizovat a ovládat konzolí |

Místo na disku: asi 1 GB nástroje, 0,5 GB systém Nerves pro Pi (`~/.nerves`),
0,5 GB závislosti a sestavení v projektu.

## 2. Systémové balíčky

**Fedora:**

```sh
# překlad Erlangu (asdf ho překládá ze zdrojů)
sudo dnf install gcc gcc-c++ make autoconf m4 ncurses-devel openssl-devel

# Nerves a projekt
sudo dnf install git curl unzip squashfs-tools util-linux-script libmnl-devel inotify-tools
```

**Debian / Ubuntu:**

```sh
sudo apt install build-essential autoconf m4 libncurses-dev libssl-dev
sudo apt install git curl unzip squashfs-tools libmnl-dev inotify-tools
```

(`script` je v Debianu součástí základního systému.)

`inotify-tools` není nutný – umožní automatické načtení změn v prohlížeči při
vývoji.

## 3. fwup

Nástroj pro zápis firmwaru není v repozitářích distribucí. Stáhněte balíček
z https://github.com/fwup-home/fwup/releases (soubor `fwup-<verze>.x86_64.rpm`,
resp. `fwup_<verze>_amd64.deb`) a nainstalujte:

```sh
sudo dnf install ./fwup-1.17.2-1.x86_64.rpm      # Fedora
sudo apt install ./fwup_1.17.2_amd64.deb         # Debian/Ubuntu
fwup --version
```

## 4. asdf, Erlang a Elixir

1. **asdf** podle https://asdf-vm.com/guide/getting-started.html (jeden
   program; přidat do `PATH` a do `~/.bashrc` podle návodu). Ověření:
   `asdf --version`.
2. **Pluginy:**

   ```sh
   asdf plugin add erlang
   asdf plugin add elixir
   asdf plugin add nodejs
   ```

3. **Zdrojové kódy časomíry** – repozitář `gen3` (git), např.:

   ```sh
   mkdir -p ~/archery/archery_clock
   cd ~/archery/archery_clock
   git clone <adresa repozitáře> gen3
   ```

   Repozitář zatím nemá veřejnou kopii; zkopírujte ho z vývojového notebooku
   (`git clone <uživatel>@<notebook>:archery/archery_clock/gen3`) nebo ze zálohy.
4. **Verze z `.tool-versions`** – v adresáři projektu:

   ```sh
   cd ~/archery/archery_clock/gen3
   export KERL_CONFIGURE_OPTIONS="--without-javac --without-wx --without-odbc"
   asdf install
   ```

   Erlang se překládá ze zdrojů, trvá to 10–20 minut. Volby `KERL_…` vypnou
   části, které časomíra nepotřebuje (grafický debugger, Java, ODBC) – jinak
   by překlad chtěl další knihovny.
5. **Kontrola:**

   ```sh
   erl -noshell -eval 'io:format("~s~n", [erlang:system_info(otp_release)]), halt().'   # 29
   elixir --version                                                                     # 1.20.2
   ```

**Proč přesná verze OTP.** Firmware nese vlastní Erlang ze systému Nerves
(`nerves_system_rpi3` 2.2 → OTP 29). Kód přeložený na notebooku jinou hlavní
verzí OTP by na Pi nemusel běžet; sestavení na to upozorní varováním. Při
povýšení `nerves_system_rpi3` zjistěte jeho verzi OTP v CHANGELOG systému
a upravte `.tool-versions`.

## 5. Hex, rebar a Nerves

```sh
mix local.hex --force
mix local.rebar --force
mix archive.install hex nerves_bootstrap --force
```

Archivy se instalují k dané verzi Elixiru – po změně verze v `.tool-versions`
je nutné příkazy zopakovat.

## 6. SSH klíč

Firmware při sestavení převezme veřejné klíče `~/.ssh/id_rsa.pub`,
`id_ecdsa.pub` a `id_ed25519.pub` (jiné názvy ne). Bez nich sestavení skončí
chybou *No SSH public keys found*. Nemáte-li klíč:

```sh
ssh-keygen -t ed25519
```

Časomíru pak po Wi-Fi aktualizují a do její konzole se přihlásí jen počítače
s klíčem, který byl ve firmwaru – po přidání nového vývojáře je nutné firmware
sestavit znovu s jeho klíčem (stačí jeho `.pub` soubor zkopírovat do `~/.ssh`
na počítači, kde se sestavuje, pod jedním z názvů výše, nebo
`config/target.exs` rozšířit).

## 7. První spuštění a ověření

**Testy** (všechny tři části, simulovaný hardware):

```sh
cd ~/archery/archery_clock/gen3
./test_all.sh
```

Poprvé stáhne závislosti (`mix deps.get`). Výsledek: tři řádky `Result: … passed`.

**Aplikace na notebooku:**

```sh
cd arclock_ui
mix setup          # poprvé: závislosti a esbuild
mix phx.server
```

Otevřete http://localhost:4000. Zrcadlo displeje a bzučák se simulují
(log v terminálu); výchozí PIN 5678. Data se ukládají do `arclock_ui/_data`.

**Firmware** (poprvé stáhne systém Nerves pro Pi a překladač, asi 500 MB do
`~/.nerves`):

```sh
cd ~/archery/archery_clock/gen3/arclock_ui
MIX_ENV=prod mix assets.deploy
cd ../arclock_firmware
export MIX_TARGET=rpi3 MIX_ENV=prod
mix deps.get
mix firmware
```

Výsledek: `arclock_firmware/_build/rpi3_prod/nerves/images/arclock_firmware.fw`.
Dál pokračuje `docs/firmware.md` (výroba SD karty kap. 4.2, aktualizace kap. 5).

## 8. Práce s časomírou z notebooku

* **Wi-Fi a internet zároveň:** notebook připojte k internetu kabelem (nebo
  USB tetheringem z telefonu) a Wi-Fi k síti ArcheryClock. Kabel má přednost,
  internet jde dál po něm a časomíra je na 192.168.4.1.
* **Konzole:** `ssh 192.168.4.1` (bez hesla, klíčem); jednorázový příkaz
  `ssh 192.168.4.1 'RingLogger.grep(~r/error/)'`. Po výměně karty smazat starý
  klíč hostitele: `ssh-keygen -R 192.168.4.1`.
* **Aktualizace:** `MIX_TARGET=rpi3 MIX_ENV=prod mix upload 192.168.4.1`.

## 9. Pomocné nástroje (`docs/tools`)

| Skript | Co dělá |
|---|---|
| `lvprobe.py` | připojí se k rozhraní jako prohlížeč a měří, jak plynule chodí aktualizace displeje (zamrzání přes Wi-Fi, `firmware.md` kap. 9) |
| `uishots.py` | vyfotí všechny obrazovky v headless Chromu (`google-chrome`) v zadané velikosti okna a změří, kolik se na nich posouvá – kontrola rozvržení pro telefon, tablet a notebook |

Oba jsou v čistém Pythonu 3 bez dalších knihoven; použití je v hlavičce skriptu.

## 10. Editor

Libovolný. Pro VS Code rozšíření **ElixirLS** (doplňování, chyby při psaní);
formátování drží `mix format` (kontroluje ho i `./test_all.sh`).

## 11. Řešení problémů

| Příznak | Řešení |
|---|---|
| `asdf install`: překlad Erlangu skončí chybou o `ncurses` nebo `openssl` | chybí vývojové balíčky z kap. 2 |
| `mix firmware`: *No SSH public keys found in ~/.ssh* | kap. 6 |
| `mix firmware` / `mix burn`: *fwup not found* | kap. 3 |
| `mix firmware`: chyba `mksquashfs` | chybí `squashfs-tools` |
| `mix burn` / `mix upload`: *script: command not found* | chybí `util-linux-script` (Fedora) |
| Varování o nesouladu verze Erlang/OTP | verze v `.tool-versions` neodpovídá systému Nerves (kap. 4) |
| `mix test` ve firmwaru: chyba překladu kvůli `libmnl` | chybí `libmnl-devel` / `libmnl-dev` |
| `mix: command not found` mimo adresář projektu | asdf zná verze jen podle `.tool-versions`; pracujte v adresáři `gen3`, nebo nastavte globální verze (`asdf set -u …`, ve starším asdf `asdf global …`) |
