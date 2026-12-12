# Archery Clock gen3 – návrh a implementace

*Příručka programátora*

Verze 1 · 6. 12. 2026 · popisuje kód ve stavu po kroku 5 (commit `40c0e68` a následující)

---

## Obsah

0. [Jak číst tuto příručku](#0-jak-číst-tuto-příručku)
1. [Úvod: co systém dělá a co určuje jeho tvar](#1-úvod-co-systém-dělá-a-co-určuje-jeho-tvar)
2. [Architektura v kostce](#2-architektura-v-kostce)
3. [Minimum z Elixiru a OTP](#3-minimum-z-elixiru-a-otp)
4. [Jádro závodu – `Race.Core`](#4-jádro-závodu--racecore)
5. [Server závodu – `Race.Server`](#5-server-závodu--raceserver)
6. [Čas a časování](#6-čas-a-časování)
7. [Hardware: displej a bzučák](#7-hardware-displej-a-bzučák)
8. [Ukládání a obnova po výpadku](#8-ukládání-a-obnova-po-výpadku)
9. [Webové rozhraní – LiveView](#9-webové-rozhraní--liveview)
10. [Přístup: role a PIN](#10-přístup-role-a-pin)
11. [Wi-Fi: přístupový bod a náhrada za USB adaptér](#11-wi-fi-přístupový-bod-a-náhrada-za-usb-adaptér)
12. [Firmware pro Raspberry Pi (Nerves)](#12-firmware-pro-raspberry-pi-nerves)
13. [Testování](#13-testování)
14. [Jak systém rozšířit – recepty](#14-jak-systém-rozšířit--recepty)
15. [Rejstřík modulů a zpráv](#15-rejstřík-modulů-a-zpráv)

Příloha A. [Příprava vývojového prostředí na Linuxu](#příloha-a-příprava-vývojového-prostředí-na-linuxu)

---

## 0. Jak číst tuto příručku

Příručka vysvětluje **proč** je kód napsaný tak, jak je, a **jak** spolu jeho části
mluví. Nenahrazuje čtení kódu – vede k němu. Postupuje zdola nahoru: nejdřív čisté
jádro závodu (kapitola 4), pak vrstva, která ho oživuje v čase a připojuje
k hardwaru (5–8), pak webové rozhraní (9–10) a nakonec síť a firmware (11–12).

**Odkazy do kódu** mají tvar [`core.ex:342`](../arclock_core/lib/arclock/race/core.ex#L342)
(soubor a řádek). Čísla řádků platí pro verzi, ke které příručka vznikla; po
pozdějších změnách hledejte podle názvu funkce, ten se mění zřídka.

**Úryvky kódu** jsou zkrácené (`…`), ale jinak doslovné.

**Příprava počítače pro vývoj** (Linux, balíčky, asdf, Nerves, SSH klíč) je
v [příloze A](#příloha-a-příprava-vývojového-prostředí-na-linuxu).

**Související dokumenty:**

| Dokument | Obsah |
|---|---|
| `popis_zavodu.md` | pravidla a průběh závodu – *co* má časomíra dělat |
| `navrh_UI.md`, `wireframes.html` | návrh obrazovek a klikací prototyp – referenční chování |
| `technicky_navrh.md` | technická rozhodnutí, hardware, síť, invarianty |
| `firmware.md` | sestavení, instalace, aktualizace, oživení |
| `manual/` | uživatelský manuál |

Slovník pojmů z lukostřelby, které se v kódu objevují:

| Pojem | V kódu | Význam |
|---|---|---|
| sada | `set` | jedno střílení všech šípů (např. 6 šípů za 180 s) |
| řada AB / CD | `shift`, `"AB"`, `"CD"` | při dvou řadách střílí střelci ve dvou skupinách po sobě |
| perioda | `period` | pořadí řady v rámci sady (0 = první, 1 = druhá) |
| nástup | `stage: :prep` | čas na příchod k čáře (10 s), displej odpočítává |
| dostřel | `dost` | dodatečný čas pro nedostřelené šípy (porucha, odražený šíp) |
| rozstřel | `so` (shoot-off) | rozhodnutí shody, 1 šíp (jednotlivci) nebo 1 šíp na člena |
| finále | `fin` | střídavá střelba dvou stran, „banky“ času |

---

## 1. Úvod: co systém dělá a co určuje jeho tvar

Archery Clock je časomíra pro lukostřelecké závody: velký trojmístný displej
(stovky, desítky, jednotky), bzučák a Raspberry Pi 3, které obojí řídí. Rozhodčí ji
ovládá z mobilu, tabletu nebo notebooku přes Wi-Fi, kterou časomíra sama vysílá.
Časomíra zná průběh celého závodu: trénink, kvalifikaci v jedné nebo dvou řadách,
přestávku, dostřely, rozstřely, eliminaci a finále se střídavou střelbou.

Tvar kódu určilo pět požadavků. Na každý z nich odpovídá konkrétní návrhové
rozhodnutí; v textu se k nim budeme vracet.

| # | Požadavek | Rozhodnutí | Kapitola |
|---|---|---|---|
| P1 | **Logika závodu musí být správně** – je jí hodně (desítky povelů, stavů a výjimek) a chyba se projeví až na závodě | čisté funkční jádro bez vedlejších účinků, testované se simulovaným časem a náhodnými scénáři | 4, 13 |
| P2 | **Přesný čas** – sada 180 s nesmí ujet ani o desetiny sekundy | tiky plánované na absolutní monotónní čas, nikdy „za sekundu od teď“ | 6 |
| P3 | **Výpadek napájení** nesmí ztratit pozici v závodě ani předvolby | malé soubory zapisované atomicky; systém jen pro čtení | 8, 12 |
| P4 | **Více zařízení najednou** (ovládající + sledující) musí vidět totéž | jediný zdroj pravdy na serveru, prohlížeče jen zobrazují (LiveView + PubSub) | 9 |
| P5 | **Žádná údržba na Pi** – žádné balíčky, žádné ruční nastavování | celý systém včetně sítě je jedna aplikace v jednom souboru firmwaru (Nerves) | 12 |

**Technologie.** Vše je napsané v jazyce **Elixir** nad virtuálním strojem Erlangu
(BEAM) a knihovnou **OTP** (procesy, dohled nad procesy). Webové rozhraní používá
**Phoenix LiveView**, firmware pro Pi vzniká nástrojem **Nerves**. Proč právě
Nerves, vysvětluje `technicky_navrh.md`, kap. 1.1.

---

## 2. Architektura v kostce

### 2.1 Vrstvy

```
 ┌──────────────────────────────────────────────────────────────────────┐
 │ Prohlížeč (mobil / tablet / notebook)                                │
 │   HTML + CSS z prototypu, app.js: 2 háky (token, zvuk)               │
 └───────────────▲──────────────────────────────┬───────────────────────┘
                 │ diffy HTML (websocket)       │ události phx-click
 ┌───────────────┴──────────────────────────────▼───────────────────────┐
 │ arclock_ui      ArclockWeb.ClockLive  (1 proces na připojené okno)   │
 │                 Screens, Texts (komponenty a texty), Presence        │
 └───────────────▲──────────────────────────────┬───────────────────────┘
                 │ PubSub: {:race, view}, …     │ Server.command/1, …
 ┌───────────────┴──────────────────────────────▼───────────────────────┐
 │ arclock_core    Race.Server  ── volá ──►  Race.Core (čistá funkce)   │
 │                   │ efekty                                           │
 │        ┌──────────┼───────────────┬──────────────┐                   │
 │        ▼          ▼               ▼              ▼                   │
 │   HW.Display   HW.Buzzer      Persist        Net.Wifi                │
 │        │          │          (/data)            │                    │
 └────────┼──────────┼─────────────────────────────┼────────────────────┘
          ▼          ▼                             ▼
 ┌──────────────────────────────────────────────────────────────────────┐
 │ arclock_firmware  GPIODisplay  GPIOBuzzer   WifiVintageNet  PinReset │
 │ (jen na Pi)       Circuits.GPIO             VintageNet               │
 └──────────────────────────────────────────────────────────────────────┘
          ▼          ▼                             ▼
     3 řadiče     bzučák                   Wi-Fi (vestavěná / USB)
     číslic       GPIO 21
```

Vrstvy komunikují jen **shora dolů voláním funkcí** a **zdola nahoru zprávami přes
PubSub**. Jádro nic neví o webu ani o hardwaru; hardware nic neví o závodě.

### 2.2 Projekt: tři aplikace („poncho“)

Repozitář obsahuje tři samostatné Mix projekty, které na sebe odkazují cestou
(`path:` závislost). Nerves tomuto uspořádání říká *poncho*.

| Projekt | Obsah | Závislosti | Běží |
|---|---|---|---|
| `arclock_core` | logika závodu, časování, ukládání, ovladače jako rozhraní (behaviour) a jejich simulace, výběr Wi-Fi | `phoenix_pubsub` | všude |
| `arclock_ui` | Phoenix + LiveView, obrazovky, PIN a role | `arclock_core`, `phoenix`, `phoenix_live_view`, `bandit` | všude |
| `arclock_firmware` | Nerves: GPIO ovladače, síť, obnova PINu, `config.txt` | `arclock_core`, `arclock_ui`, `nerves`, `circuits_gpio`, `nerves_pack` | Pi (testy i na notebooku) |

Proč tři projekty, a ne jeden: jádro a web se vyvíjejí a testují na notebooku
(`mix test`, `mix phx.server`) bez jakékoli závislosti na Nerves. Firmware je tenká
vrstva navíc, která jen **dosadí skutečné ovladače** místo simulací – přes
konfiguraci ([`target.exs`](../arclock_firmware/config/target.exs)):

```elixir
config :arclock_core,
  display_driver: ArclockFirmware.GPIODisplay,
  buzzer_driver: ArclockFirmware.GPIOBuzzer,
  data_dir: "/data/arclock",
  …
config :arclock_core, wifi_driver: ArclockFirmware.WifiVintageNet
```

### 2.3 Strom procesů

Elixirová aplikace je strom procesů pod dohledem *supervisorů* (kap. 3). Spadne-li
proces, supervisor ho znovu spustí. Po startu Pi běží:

```
arclock_core   Arclock.Core.Supervisor (one_for_one)            application.ex:6
 ├─ Phoenix.PubSub   (name: Arclock.PubSub)  – rozesílání zpráv
 ├─ Arclock.HW.Display                       – displej, „888“ při startu
 ├─ Arclock.HW.Buzzer                        – přehrávač pípnutí
 ├─ Arclock.Race.Server                      – stav závodu, tiky, PIN
 └─ Arclock.Net.Wifi                         – výběr Wi-Fi rozhraní (po Serveru)

arclock_ui     ArclockWeb.Supervisor                            application.ex:8
 ├─ ArclockWeb.Telemetry
 ├─ ArclockWeb.Presence                      – kdo je připojený a v jaké roli
 └─ ArclockWeb.Endpoint                      – HTTP server Bandit, port 80
     └─ ArclockWeb.ClockLive (×N)            – jeden proces na okno prohlížeče

arclock_firmware  ArclockFirmware.Supervisor                     application.ex:35
 ├─ ArclockFirmware.PinReset (Task)          – 20 s hledá USB disk, pak skončí
 └─ ArclockFirmware.WifiPowerSave            – drží vypnutý úsporný režim Wi-Fi
```

**Pořadí je důležité.** `Race.Server` při startu volá `Display` a `Buzzer`, takže
musí startovat po nich; `Net.Wifi` při startu čte nastavení ze `Race.Server`.
Aplikace se spouštějí v pořadí závislostí (core → ui → firmware), takže webový
server přijímá spojení, až když stav závodu existuje
([`core/application.ex:6`](../arclock_core/lib/arclock/core/application.ex#L6)):

```elixir
children = [
  {Phoenix.PubSub, name: Arclock.PubSub},
  Arclock.HW.Display,
  Arclock.HW.Buzzer,
  Arclock.Race.Server,
  # Po Race.Server: při startu čte volbu Wi-Fi a stav odpočtu.
  Arclock.Net.Wifi
]
```

### 2.4 Cesta jedné události: rozhodčí stiskne START

Nejlépe architekturu ukáže jedna událost, sledovaná celým systémem:

```
Prohlížeč      ClockLive          Race.Server              Race.Core     Display/Buzzer   ostatní ClockLive
   │ phx-click     │                    │                       │              │                │
   │ "startq" ────►│ handle_event       │                       │              │                │
   │               │ ev("startq")       │                       │              │                │
   │               │ Server.command ───►│ handle_call {:cmd,…}  │              │                │
   │               │ (:start_qual)      │ Core.handle ─────────►│ command/3    │                │
   │               │                    │◄── {stav, efekty} ────│ start_cd/7   │                │
   │               │                    │ run_effects:          │              │                │
   │               │                    │  {:display," 10"} ───────────────────►│ show          │
   │               │                    │  {:beep,2} ──────────────────────────►│ play          │
   │               │                    │  {:schedule_tick,t} → send_after(abs) │                │
   │               │                    │  {:persist,:position,…} → Persist.write               │
   │               │                    │ broadcast {:race, view} ──────────────────────────────►│
   │               │◄─ :ok ─────────────│                       │              │                │
   │◄── diff HTML ─│ (i on dostane {:race, view} a překreslí)   │              │                │
   │               │                    │                       │              │                │
   │               │      … za 1000 ms přijde {:tick, epoch, t} a vše se opakuje s událostí {:tick, t}
```

Všimněte si:

1. **ClockLive nic nepočítá** – jen přeloží klepnutí na povel a čeká na nový stav.
2. **Race.Core nic nedělá** – jen vrátí nový stav a *seznam toho, co se má udělat*.
3. **Race.Server nic nerozhoduje** – jen provede efekty a rozešle výsledek.
4. Všechna okna (i to, které klepnulo) se překreslí ze **stejné zprávy**
   `{:race, view}`. Proto vidí totéž (P4).

---

## 3. Minimum z Elixiru a OTP

Tato kapitola shrnuje pojmy, bez kterých se kód špatně čte. Kdo Elixir zná, může ji
přeskočit.

**Neměnná data.** Hodnoty se nemění; „změna“ vytvoří novou hodnotu.
`%{s | run: nil}` je *nová* mapa, která se od `s` liší klíčem `run`.

**Vzory (pattern matching).** Funkce může mít více klauzulí; vybere se první, jejíž
vzor odpovídá argumentům. Kód časomíry toho hojně využívá jako „rozhodovací
tabulky“:

```elixir
defp command(%{run: %{}} = s, :pause, now), do: pause(s, now)   # běží odpočet
defp command(%{run: %{}} = s, _cmd, _now), do: {s, []}          # cokoli jiného během odpočtu
defp command(s, {:go, screen}, _now), do: {go(s, screen), []}   # už nic neběží
```

**Procesy.** BEAM spouští stovky tisíc lehkých procesů. Procesy nesdílejí paměť,
komunikují **zprávami** (`send/2`, `receive`). Každý proces zpracovává své zprávy
postupně, jednu po druhé – proto proces, který drží stav, nepotřebuje zámky.

**GenServer** je standardní tvar procesu se stavem: `init/1` vytvoří stav,
`handle_call/3` obslouží synchronní dotaz (volající čeká na odpověď),
`handle_cast/2` asynchronní povel, `handle_info/2` ostatní zprávy (např. časovač).

**Supervisor** hlídá procesy a po pádu je znovu spustí. Strategie `one_for_one`
restartuje jen spadlý proces.

**Behaviour** je rozhraní: seznam funkcí (`@callback`), které modul musí mít.
Ovladače hardwaru jsou behaviour, aby šlo simulaci a GPIO zaměnit konfigurací.

**PubSub** (`Phoenix.PubSub`) je rozesílání zpráv podle témat: proces se přihlásí
(`subscribe("race")`) a dostává vše, co kdokoli pošle (`broadcast`) na téma `"race"`.

**Monotónní čas** (`System.monotonic_time/1`) jen roste, nezávisle na změně
hodin (NTP, ruční nastavení). Pi nemá hodiny reálného času, a proto se pro odpočty
používá výhradně monotónní čas.

---

## 4. Jádro závodu – `Race.Core`

Soubor: [`arclock_core/lib/arclock/race/core.ex`](../arclock_core/lib/arclock/race/core.ex)
(≈ 820 řádků) – největší a nejdůležitější modul.

### 4.1 Princip: funkční jádro, imperativní slupka

Celá logika závodu je **jedna čistá funkce**
([`core.ex:130`](../arclock_core/lib/arclock/race/core.ex#L130)):

```elixir
@spec handle(t, term, integer) :: {t, [effect]}
def handle(s, event, now) do
  {s2, fx} = event(s, event, now)
  display = if display_text(s2) != display_text(s), do: [{:display, display_text(s2)}], else: []
  {s2, display ++ fx ++ persist_fx(s, s2)}
end
```

*Vstup:* stav, událost a aktuální čas v ms. *Výstup:* nový stav a seznam **efektů**
– popisů toho, co se má stát ve světě (rozsvítit displej, zapípat, naplánovat tik,
uložit soubor). Funkce sama nic z toho neudělá. Nečte hodiny (čas dostane jako
parametr), nepíše na disk, neposílá zprávy.

Tento vzor se jmenuje *functional core, imperative shell*. Efekty provádí slupka –
`Race.Server` (kapitola 5). Výhody pro časomíru:

* **Testovatelnost (P1).** Test může „přetočit čas“ o hodinu bez čekání
  (kap. 13.2), spustit tisíce náhodných scénářů za sekundy a porovnat přesně, jaké
  efekty vznikly.
* **Jedno místo pravdy.** Displej, bzučák i ukládání plynou ze stejného výpočtu,
  nemohou se rozejít.
* **Determinismus.** Stejný stav + stejná událost + stejný čas = vždy stejný výsledek.

Dva efekty počítá `handle/3` sám, *rozdílem* starého a nového stavu, takže je
jednotlivé povely nemusí hlásit:

* `{:display, text}` – jen když se změnil text displeje,
* `{:persist, …}` – jen když se změnila pozice nebo předvolby
  ([`persist_fx/2`, `core.ex:140`](../arclock_core/lib/arclock/race/core.ex#L140)).

Díky tomu se na kartu nezapisuje každou sekundu odpočtu – pozice se během sady
nemění (P3, životnost karty).

### 4.2 Stav

Stav je struktura `%Race.Core{}` ([`core.ex:36`](../arclock_core/lib/arclock/race/core.ex#L36)):

```elixir
defstruct presets: [],
          active: %{q: "terc", e: "e-ind", f: "f-ind"},
          qual: %{phase: :training, set: 1, period: 0, done: false, qso: 0, offer_break: false},
          elim: %{phase: :training, set: 1},
          fin: %{set: 1, starter: 0},
          dost: %{from: :zavod, ended: false},
          brk: %{ended: false},
          run: nil,
          idle_display: :program,
          modal: nil
```

| Pole | Význam |
|---|---|
| `presets` | vlastní předvolby (vestavěné jsou v kódu, `Presets.builtin/0`) |
| `active` | id aktivní předvolby pro kvalifikaci (`q`), eliminaci (`e`) a finále (`f`) |
| `qual` | **pozice v kvalifikaci**: fáze (trénink / kvalifikace), sada, perioda (pořadí řady), `done` = kvalifikace dokončena, `qso` = počet odstřílených rozstřelů, `offer_break` = nabídnout přestávku |
| `elim` | pozice v eliminaci: fáze (`:training` / `:match`), sada |
| `fin` | finále: číslo sady, která strana začíná (0/1) |
| `dost` | dostřel: odkud byl vyvolán (`:zavod` / `:eliminace`), zda doběhl |
| `brk` | přestávka doběhla |
| `run` | **běžící odpočet** (nebo `nil`) – mapa, viz 4.5 |
| `idle_display` | co ukazuje displej, když nic neběží: `:program` (pozice), `:blank`, `:dash` |
| `modal` | `:restart` = po restartu se čeká na potvrzení rozhodčího |

Stav má dvě části s odlišným životem: **pozice** (`qual`, `elim`, `fin`) se ukládá
na disk a přežije výpadek; **běh** (`run`) se neukládá – po restartu se odpočet
nenavazuje, rozhodčí ho spustí znovu (kap. 8.4).

### 4.3 Události a efekty

Jádro zná dvě události:

| Událost | Odkud | Význam |
|---|---|---|
| `{:cmd, povel}` | rozhodčí (přes ClockLive a Server) | např. `:start_qual`, `{:qual_step, 1}`, `{:save_preset, p}` |
| `{:tick, at_ms}` | časovač Serveru | tik naplánovaný efektem `{:schedule_tick, at_ms}` |

a sedm efektů:

| Efekt | Provede Server | Poznámka |
|---|---|---|
| `{:display, text}` | `HW.Display.show/1` | 3 znaky, jen při změně |
| `{:beep, n}` | `HW.Buzzer.play/1` + broadcast do prohlížečů | nový signál přeruší starý |
| `:cancel_ticks` | zvýší epochu (kap. 6.3) | zneplatní naplánované tiky |
| `{:schedule_tick, at}` | `Process.send_after(…, at, abs: true)` | tik v absolutním čase |
| `:display_test` | `HW.Display.test/0` | projde všechny znaky |
| `{:reply, term}` | vrátí se volajícímu | jinak `:ok` |
| `{:persist, :position \| :presets, data}` | `Persist.write/3` | jen při změně |

Úplný seznam povelů je v `technicky_navrh.md`, kap. 4.3.

### 4.4 Rozhodování o povelech: pořadí klauzulí jako stavový automat

Funkce `command/3` ([`core.ex:168`](../arclock_core/lib/arclock/race/core.ex#L168)–297)
má přes 40 klauzulí. **Pořadí klauzulí je logika** – první odpovídající vyhrává.
Klauzule jsou seřazené od nejsilnějších omezení k nejslabším:

```
1. servis (test bzučáku, test displeje)            – platí vždy
2. dialog po restartu: Pokračovat / Začít znovu    – jen s modal: :restart
3. BĚŽÍ ODPOČET (run ≠ nil):
     pause, resume, end, switch, brk_add, go       – povolené
     cokoli jiného  → {s, []}                       – zahodit
4. DIALOG PO RESTARTU (bez odpočtu):
     jen úprava pozice (position_cmd?)              – povolené, dialog zůstane
     cokoli jiného  → {s, []}                       – zahodit
5. běžné povely (start_qual, load_preset, …)
6. poslední klauzule: cokoli neznámého → {s, []}
```

Úryvek kroku 3 ([`core.ex:179`](../arclock_core/lib/arclock/race/core.ex#L179)):

```elixir
defp command(%{run: %{}} = s, :pause, now), do: pause(s, now)
defp command(%{run: %{}} = s, :resume, now), do: resume(s, now)
defp command(%{run: %{}} = s, :end, now), do: end_run(s, now)
defp command(%{run: %{owner: :fin}} = s, :switch, now), do: fin_switch(s, now)
…
defp command(%{run: %{}} = s, _cmd, _now), do: {s, []}
```

**Neplatný povel se tiše zahodí.** To není lenost, ale zásada: povel může přijít
pozdě (dvojité klepnutí, dvě zařízení najednou, zpožděná síť). Jádro ho posoudí
podle *aktuálního* stavu, a když nedává smysl, nic se nestane. Uživatelské rozhraní
ani nemusí bránit všem nesmyslům – tlačítka jen nabízejí to rozumné.

Výjimkou je navigace během odpočtu: rozhraní potřebuje vědět, že se přechod
nepovedl, aby ukázalo hlášku. Jádro proto vrátí odpověď:

```elixir
defp command(%{run: %{owner: owner}} = s, {:go, screen}, _now) do
  if @owner_screen[owner] == screen, do: {s, []}, else: {s, [{:reply, {:error, :running}}]}
end
```

### 4.5 Odpočet sady: nástup → střelba → konec

Odpočty kvalifikace, rozstřelu, dostřelu a eliminace mají společný tvar – tři
etapy. Odpočet vytvoří `start_cd/7` ([`core.ex:320`](../arclock_core/lib/arclock/race/core.ex#L320)):

```elixir
defp start_cd(s, owner, secs, on_end, prep, now, extra \\ %{}) do
  run =
    Map.merge(
      %{owner: owner, stage: :prep, rem: prep, prep_len: prep,
        secs: secs, on_end: on_end, so: false}
      |> base_run(now),                 # paused: false, left_ms: nil, next_at: now + 1000
      extra)

  {%{s | run: run}, [{:beep, 2}, {:schedule_tick, run.next_at}]}
end
```

| Pole `run` | Význam |
|---|---|
| `owner` | čí odpočet: `:qual`, `:dost`, `:elim`, `:brk`, `:fin` |
| `stage` | `:prep` (nástup), `:shoot` (střelba), `:end` (zobrazena 0, čeká se na ukončení) |
| `rem` | zbývající sekundy – **to je číslo na displeji** |
| `secs`, `prep_len` | délka střelby a nástupu |
| `next_at` | monotónní čas příštího tiku (ms) |
| `paused`, `left_ms` | pauza a zbytek do tiku (kap. 4.6) |
| `on_end` | co udělat s pozicí po konci (atom, viz níže) |
| `so` | jde o rozstřel |

Stavový automat jednoho tiku ([`tick_cd/3`, `core.ex:353`](../arclock_core/lib/arclock/race/core.ex#L353)):

```
          START: 2 pípnutí
               │
               ▼
   ┌────────────────────┐ rem = 0 ┌─────────────────────┐ rem = 0 ┌───────────────┐ další tik ┌────────────┐
   │ :prep  rem=10..1   │────────►│ :shoot rem=secs..1  │────────►│ :end  rem = 0 │──────────►│ run = nil  │
   │                    │1 pípnutí│                     │3 pípnutí│ (displej 0)   │           │ on_end(…)  │
   └────────────────────┘         └─────────────────────┘         └───────────────┘           └────────────┘
```

```elixir
defp tick_cd(s, %{stage: :end} = r, _at), do: {on_end(%{s | run: nil}, r.on_end), []}

defp tick_cd(s, r, at) do
  r = %{r | rem: r.rem - 1, next_at: at + @tick}

  cond do
    r.stage == :prep and r.rem == 0 ->
      continue(s, %{r | stage: :shoot, rem: r.secs}, [{:beep, 1}])

    # 3 pípnutí přesně při změně 1 → 0 (ve stejném kroku jako displej 0)
    r.stage == :shoot and r.rem == 0 ->
      continue(s, %{r | stage: :end}, [{:beep, 3}])

    true ->
      continue(s, r, [])
  end
end
```

Dvě jemnosti:

* **Nový tik se plánuje od `at`, ne od `now`:** `next_at: at + @tick`. Tik, který
  přišel o pár ms pozdě, tedy nezpozdí ty další (kap. 6).
* **Etapa `:end` trvá jeden tik.** Displej ukáže „0“ a 3 pípnutí zazní přesně ve
  chvíli, kdy čas vyprší. Teprve o sekundu později se odpočet uklidí a displej
  přejde na další pozici – diváci tak vidí nulu.

**`on_end` jako data, ne funkce.** Co se stane po konci sady, se do `run` neukládá
jako anonymní funkce, ale jako atom (`:advance`, `:qso`, `:dost`, `:el_advance`,
`:el_so`), který přeloží `on_end/2` ([`core.ex:373`](../arclock_core/lib/arclock/race/core.ex#L373)):

```elixir
defp on_end(s, :advance), do: qual_advance(s)
defp on_end(s, :qso), do: %{s | qual: %{s.qual | qso: s.qual.qso + 1}, idle_display: :blank}
defp on_end(s, :dost), do: %{s | dost: %{s.dost | ended: true}, idle_display: :dash}
…
```

Atomy lze porovnávat, vypsat v logu, otestovat a v případě potřeby uložit; funkce ne.

**Ukončení sady** ([`end_run/2`, `core.ex:402`](../arclock_core/lib/arclock/race/core.ex#L402))
má dva případy. Ukončení **v nástupu** je zrušení – pozice se neposune.
Ukončení **ve střelbě** je předčasný konec sady (všichni dostříleli) – pozice se
posune stejně, jako by čas vypršel. V obou případech zazní 3 pípnutí, pokud už
nezazněla při nule. „Každý konec sady = 3 pípnutí“ je jeden z invariantů, které
hlídají vlastnostní testy (kap. 13.3).

### 4.6 Pauza se zlomkem sekundy

Pauza musí zachovat i zlomek sekundy do příštího tiku. Kdyby se zahodil, každá
pauza by odpočet o kus sekundy prodloužila nebo zkrátila
([`core.ex:380`](../arclock_core/lib/arclock/race/core.ex#L380)):

```elixir
defp pause(%{run: %{paused: false, stage: stage} = r} = s, now) when stage != :end do
  {%{s | run: %{r | paused: true, left_ms: max(r.next_at - now, 0)}},
   [{:beep, 3}, :cancel_ticks]}
end

defp resume(%{run: %{paused: true} = r} = s, now) do
  r = %{r | paused: false, left_ms: nil, next_at: now + r.left_ms}
  {%{s | run: r}, [{:beep, 1}, {:schedule_tick, r.next_at}]}
end
```

Příklad: tik je naplánovaný na 12 000 ms, pauza přijde v 11 700 ms → `left_ms = 300`.
Pokračování v čase 50 000 ms naplánuje tik na 50 300 ms. Displej mezitím ukazuje
stále stejné číslo.

Výjimka (pravidla WA): pauza **v nástupu** se po pokračování nevrací na zbytek, ale
nástup běží **celý znovu** se 2 pípnutími (`resume` pro `stage: :prep`,
[`core.ex:388`](../arclock_core/lib/arclock/race/core.ex#L388)).

### 4.7 Přestávka: minuty, pak sekundy

Přestávka (1–999 minut) se počítá v sekundách, ale displej má jen 3 místa. Nad
120 s proto ukazuje **minuty zaokrouhlené nahoru**, od 120 s sekundy
([`core.ex:773`](../arclock_core/lib/arclock/race/core.ex#L773)):

```elixir
def display_text(%{run: %{owner: :brk, rem: rem}}) when rem > 120, do: num(div(rem + 59, 60))
```

`div(rem + 59, 60)` je celočíselné dělení se zaokrouhlením nahoru: 121–180 s → „3“,
181 s → „4“. Zaokrouhlení nahoru zaručí, že displej nikdy neukáže méně, než
skutečně zbývá. Signály ([`tick_brk/3`, `core.ex:427`](../arclock_core/lib/arclock/race/core.ex#L427)):
120 s = 1 pípnutí, 60 s = 2, konec = 3.

### 4.8 Finále: dvě banky času

Ve finále střílejí dvě strany střídavě. Každá má svou **banku** času; běží jen
banka strany, která právě střílí. Rozhodčí po každém šípu (jednotlivci) nebo po
polovině šípů (týmy) stiskne PŘEPNOUT.

Konfigurace ([`fin_cfg/2`, `core.ex:447`](../arclock_core/lib/arclock/race/core.ex#L447)):

```elixir
def fin_cfg(f, so) do
  n = if so, do: Presets.so_arrows(f), else: f.apset

  if f.cat == :ind,
    do: %{reset: true, time: f.spa, arrows: n, chunk: 1},
    else: %{reset: false, time: n * f.spa, arrows: n, chunk: if(so, do: n, else: div(n + 1, 2))}
end
```

| Kategorie | `time` | `reset` | `chunk` | Chování |
|---|---|---|---|---|
| jednotlivci | čas na šíp (20 s) | ano | 1 | každý šíp má celých 20 s, banka se při přepnutí obnoví |
| týmy, mix | šípů × čas (6 × 20 = 120 s) | ne | polovina šípů | banka se čerpá, po přepnutí pokračuje, kde skončila |

Stav finálového `run` navíc obsahuje `banks: [b0, b1]`, `shot: [s0, s1]` (počet
vystřelených šípů každé strany) a `active` (kdo střílí).

**Výběr další strany** ([`fin_next/1`, `core.ex:499`](../arclock_core/lib/arclock/race/core.ex#L499)):

```elixir
defp fin_next(r) do
  a = r.cfg.arrows

  if Enum.all?(r.shot, &(&1 >= a)) do
    {%{r | stage: :end, rem: 0}, [{:beep, 3}]}                      # obě strany dostřílely
  else
    other = 1 - r.active
    active = if Enum.at(r.shot, other) < a, do: other, else: r.active  # střídat, pokud má druhá co
    banks = if r.cfg.reset, do: List.replace_at(r.banks, active, r.cfg.time), else: r.banks
    {%{r | active: active, banks: banks, rem: Enum.at(banks, active)}, []}
  end
end
```

`fin_next/1` volají dvě místa: **PŘEPNOUT** (rozhodčí) a **vypršení banky** (tik
s `rem == 0`, [`core.ex:489`](../arclock_core/lib/arclock/race/core.ex#L489)) –
šípy, na které nezbyl čas, propadají a přepne se bez signálu.

**Ochrana proti dvojitému klepnutí.** PŘEPNOUT je nejčastěji mačkané tlačítko
a na dotykové obrazovce snadno padne dvakrát. Druhé klepnutí do 800 ms se ignoruje
([`fin_switch/2`, `core.ex:513`](../arclock_core/lib/arclock/race/core.ex#L513)):

```elixir
if r.last_switch && now - r.last_switch < @switch_guard_ms do
  {s, []}
else
  …
  {%{s | run: r}, fx ++ [:cancel_ticks, {:schedule_tick, r.next_at}]}
end
```

Po přepnutí se tik **přeplánuje** na `now + 1000`: nová strana má na displeji celou
první sekundu, ne zbytek sekundy předchozí strany.

### 4.9 Pozice v kvalifikaci

Kvalifikace je posloupnost (fáze, sada, perioda). Při **dvou řadách** se pořadí
řad v sadě střídá, aby žádná řada nebyla trvale znevýhodněná
([`order/2`, `core.ex:548`](../arclock_core/lib/arclock/race/core.ex#L548)):

```elixir
def order(1, _set), do: ["AB"]
def order(2, set) when rem(set, 2) == 1, do: ["AB", "CD"]
def order(2, _set), do: ["CD", "AB"]
```

Displej ukazuje první písmeno řady a číslo sady: `A 1`, `C 1`, `C 2`, `A 2`, `A 3`…

**Posun po sadě** ([`qual_advance/1`, `core.ex:566`](../arclock_core/lib/arclock/race/core.ex#L566))
je kaskáda pravidel – první platné vyhrává:

```elixir
cond do
  q.period + 1 < length(q_order(s, q.set)) -> další řada ve stejné sadě
  q.phase == :training and q.set >= p.t_sets -> konec tréninku → kvalifikace, sada 1
  q.phase == :training                      -> další tréninková sada
  q.set >= p.q_sets                         -> kvalifikace dokončena (done: true)
  true -> další sada; po sadě p.brk nabídnout přestávku (offer_break)
end
```

**Ruční úprava pozice** (rozhodčí se spletl, nebo se navazuje po restartu) má
stejnou logiku obráceně: `qual_step/2` posouvá sadu ±1 přes hranice fází
a `keep_shift/2` zajistí, že **zvolená řada zůstane stejná** i ve chvíli, kdy se
v nové sadě změní pořadí řad – perioda se dopočítá z dvojice (sada, řada)
([`core.ex:561`](../arclock_core/lib/arclock/race/core.ex#L561)):

```elixir
defp keep_shift(s, sh) do
  i = s |> q_order(s.qual.set) |> Enum.find_index(&(&1 == sh))
  put_in(s.qual.period, i || 0)
end
```

### 4.10 Eliminace

Eliminace je jednodušší: fáze `:training` (zahřívací sady) nebo `:match` (zápasy)
a číslo sady bez horní meze – kolik zápasů se odstřílí, rozhoduje průběh turnaje.
Po tréninku se přejde na zápasy, sada 1 ([`elim_advance/1`, `core.ex:647`](../arclock_core/lib/arclock/race/core.ex#L647)).
Rozstřel v eliminaci má počet šípů podle kategorie (`Presets.so_arrows/1`:
jednotlivci 1, týmy 3, mix 2).

### 4.11 Předvolby

Předvolba je obyčejná mapa – parametry části závodu
([`presets.ex`](../arclock_core/lib/arclock/presets.ex)):

```elixir
@q_base %{kind: :q, shifts: 1, spa: 30, apset: 6, t_sets: 3, q_sets: 12, brk: 6, prep: 10}
```

`spa` = sekund na šíp, `apset` = šípů v sadě; délka sady se **nikde neukládá**,
vždy se počítá jako `spa * apset`. Tak nemůže vzniknout nesoulad.

* **Vestavěné předvolby** (`@builtin`) jsou v kódu, nedají se změnit ani smazat
  a na disk se neukládají. Vlastní předvolby jsou v `s.presets` a ukládají se.
* **Validace** (`Presets.validate/1`) kontroluje meze polí podle tabulky `@limits`
  a vrací seznam chybných polí. Editor v UI hodnoty omezuje taky, ale jádro to
  nespoléhá – data mohou přijít odkudkoli.
* **Id** vlastních předvoleb jsou `"u1"`, `"u2"`… (`new_id/1` vezme maximum + 1).
  Id se nikdy nepoužije znovu ani po smazání – tím se vyloučí záměna.
* **Aktivní předvolba, která chybí** (smazaná, poškozený soubor), se nahradí
  vestavěnou výchozí ([`active_preset/2`, `core.ex:683`](../arclock_core/lib/arclock/race/core.ex#L683)).
  Jádro tak nikdy nepracuje s `nil`.
* Uložení nebo smazání *aktivní* předvolby resetuje pozici dané části závodu –
  stará pozice by v nových parametrech nemusela dávat smysl.

### 4.12 Co ukazuje displej

Text displeje je **odvozený ze stavu** – nikde se neukládá. `display_text/1`
([`core.ex:773`](../arclock_core/lib/arclock/race/core.ex#L773)) je opět rozhodovací
tabulka seřazená podle priority:

```elixir
def display_text(%{run: %{owner: :brk, rem: rem}}) when rem > 120, do: num(div(rem + 59, 60))
def display_text(%{run: %{rem: rem}}), do: num(rem)                 # běží odpočet
def display_text(%{modal: :restart}), do: "---"                      # čeká se na potvrzení
def display_text(%{idle_display: :blank}), do: "   "
def display_text(%{idle_display: :dash}), do: "---"
def display_text(%{qual: %{done: true, qso: qso}}), do: if(qso > 0, do: "   ", else: "---")
def display_text(s), do: String.first(cur_shift(s)) <> String.pad_leading(Integer.to_string(s.qual.set), 2)
```

Protože je displej funkcí stavu, nemůže se stát, že by ukazoval něco jiného, než
co jádro „ví“.

### 4.13 Pohled pro rozhraní

`view_state/1` ([`core.ex:789`](../arclock_core/lib/arclock/race/core.ex#L789))
vybere ze stavu to, co potřebuje UI, a přidá odvozené hodnoty (`shift`, `started`,
`display`, `dost.max`). Vnitřní údaje časování (`next_at`, `left_ms`, `on_end`)
do prohlížečů nejdou. Tato mapa se rozesílá jako `{:race, view}` po každé události.

---

## 5. Server závodu – `Race.Server`

Soubor: [`arclock_core/lib/arclock/race/server.ex`](../arclock_core/lib/arclock/race/server.ex)

`Race.Server` je *imperativní slupka* kolem jádra: GenServer, který drží stav
`Race.Core`, přijímá události, provádí efekty a rozesílá výsledek. Je to **jediné
místo, kde se mění stav závodu.** Protože proces zpracovává zprávy postupně, povely
ze dvou telefonů nikdy nekolidují – zpracují se jeden po druhém (P4).

### 5.1 Stav serveru

```elixir
st = %{
  core: core,             # %Race.Core{}
  settings: settings,     # %Arclock.Settings{} – bzučák, PIN, Wi-Fi
  epoch: 0,               # číslo „generace“ tiků (kap. 6.3)
  pin_fails: 0,           # počet chybných PINů v řadě
  pin_lock_until: nil,    # blokace zadávání PINu (monotónní ms)
  buzzer_muted: false     # ztlumení – záměrně se neukládá
}
```

Nastavení (`Settings`) drží server, ne jádro. Délka tónu nebo PIN nemají vliv na
logiku závodu, a jádro tak zůstává menší.

### 5.2 Dispatch a provádění efektů

Srdce serveru má šest řádků ([`server.ex:234`](../arclock_core/lib/arclock/race/server.ex#L234)):

```elixir
defp dispatch(st, event) do
  {core, effects} = Core.handle(st.core, event, now())
  {st, reply} = run_effects(%{st | core: core}, effects)
  Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:race, Core.view_state(core)})
  {st, reply}
end
```

`run_effects/2` projde seznam efektů a každý provede; efekt `{:reply, r}` si
zapamatuje jako odpověď volajícímu ([`server.ex:241`](../arclock_core/lib/arclock/race/server.ex#L241)):

```elixir
defp effect({:display, text}, st), do: tap(st, fn _ -> Display.show(text) end)
defp effect({:beep, n}, st) do
  Buzzer.play(n)
  Phoenix.PubSub.broadcast(Arclock.PubSub, @topic, {:beep, n, st.settings.tone_ms, st.settings.gap_ms})
  st
end
defp effect(:cancel_ticks, st), do: %{st | epoch: st.epoch + 1}
defp effect({:schedule_tick, at}, st) do
  Process.send_after(self(), {:tick, st.epoch, at}, at, abs: true)
  st
end
defp effect({:persist, what, data}, st) do … Arclock.Persist.write(…) … end
```

`Display.show/1` a `Buzzer.play/1` jsou **asynchronní** (`GenServer.cast`): server
nečeká, až se rozsvítí segmenty nebo dozní tón. Tik se tak nikdy nezdrží kvůli
hardwaru.

### 5.3 Veřejné rozhraní

| Funkce | Typ | Použití |
|---|---|---|
| `command/1` | call | povel z UI, vrací `:ok` nebo odpověď jádra |
| `view_state/0` | call | aktuální pohled (při připojení okna) |
| `settings/0` | call | nastavení |
| `set_beep/2`, `set_wifi_mode/1`, `set_buzzer_muted/1` | call | Nastavení |
| `verify_pin/1`, `change_pin/1`, `reset_pin/0`, `pin_version/0`, `pin_locked_ms/0` | call | PIN (kap. 10) |
| `subscribe/0` | – | přihlášení k tématu `"race"` |

### 5.4 Start serveru

`init/1` ([`server.ex:92`](../arclock_core/lib/arclock/race/server.ex#L92)) načte
nastavení, předvolby a pozici z disku, sestaví stav (`Core.restore/2`, kap. 8.4)
a provede efekty startu (`Core.boot/1` = ukázat text na displeji).

---

## 6. Čas a časování

### 6.1 Problém: kumulace zpoždění

Naivní odpočet „každou sekundu odečti 1 a naplánuj další za 1000 ms“ ujíždí.
Každá zpráva časovače přijde o pár ms později, než měla (plánovač, zpracování
předchozí zprávy, garbage collector), a zpoždění se **sčítá**: po 190 tikách
s průměrným zpožděním 2 ms je sada o 0,4 s delší.

### 6.2 Řešení: absolutní čas

Časomíra počítá okamžik každého tiku **od začátku odpočtu**, ne od předchozího
tiku:

1. start v čase `t0` naplánuje tik na `t0 + 1000`,
2. tik naplánovaný na `at` (bez ohledu na to, kdy skutečně přišel) naplánuje další
   na `at + 1000` (`tick_cd/3`: `next_at: at + @tick`),
3. server ho předá časovači s volbou `abs: true` – zpráva přijde v **absolutním**
   monotónním čase, ne za interval.

```elixir
Process.send_after(self(), {:tick, st.epoch, at}, at, abs: true)
```

Jednotlivý tik se může opozdit o pár ms, ale chyba se nepřenáší: tik č. 190 je
naplánovaný přesně na `t0 + 190 000`. Test serveru ověřuje skutečné časování
s tolerancí ±50 ms ([`server_test.exs`](../arclock_core/test/arclock/race/server_test.exs)).

### 6.3 Rušení tiků: epocha

Erlangový časovač lze zrušit, ale zrušení může přijít pozdě – zpráva už může být ve
frontě. Místo rušení proto server **zneplatňuje**: každý tik nese číslo epochy
a efekt `:cancel_ticks` epochu zvýší. Tik se starou epochou se zahodí
([`server.ex:210`](../arclock_core/lib/arclock/race/server.ex#L210)):

```elixir
def handle_info({:tick, epoch, at}, %{epoch: epoch} = st) do   # epocha sedí
  {st, _reply} = dispatch(st, {:tick, at})
  {:noreply, st}
end

def handle_info({:tick, _stale, _n}, st), do: {:noreply, st}   # starý tik → zahodit
```

Jádro má navíc vlastní pojistku: tik, jehož `at` neodpovídá `run.next_at`, ignoruje
([`core.ex:342`](../arclock_core/lib/arclock/race/core.ex#L342) – vzor
`%{next_at: at}` a `at` se musí shodovat). Dvě nezávislé ochrany: epocha řeší
zrušené tiky, kontrola `at` řeší cokoli jiného (např. tik po pauze a pokračování).

### 6.4 Bzučák a čas

Pípnutí je součást času: „3 pípnutí“ znamená *teď skončil čas*. Jádro proto vydá
`{:beep, 3}` ve **stejném kroku** jako `{:display, "  0"}` a server oba efekty
provede hned za sebou. Délky tónů a mezer odměřuje až `HW.Buzzer` (kap. 7.3)
a odpočet na ně nečeká.

---

## 7. Hardware: displej a bzučák

### 7.1 Ovladače jako behaviour

Každé hardwarové zařízení má proces v `arclock_core` a **ovladač** za rozhraním:

```elixir
defmodule Arclock.HW.Display.Driver do
  @callback init(opts :: keyword) :: {:ok, state :: term}
  @callback write(state :: term, codes :: [0..15]) :: state :: term
end

defmodule Arclock.HW.Buzzer.Driver do
  @callback init(opts :: keyword) :: {:ok, state :: term}
  @callback set(state :: term, on :: boolean) :: state :: term
end
```

| Zařízení | Na notebooku | Na Pi |
|---|---|---|
| displej | `HW.Display.Sim` – loguje, v testech posílá zprávu | `ArclockFirmware.GPIODisplay` – 12 pinů GPIO |
| bzučák | `HW.Buzzer.Sim` | `ArclockFirmware.GPIOBuzzer` – GPIO 21 |
| Wi-Fi | `Net.Wifi.Sim` | `ArclockFirmware.WifiVintageNet` |

Ovladač je záměrně **hloupý**: umí jen „zapiš tyto kódy“ nebo „zapni/vypni“.
Veškerá logika (inicializace, test, časování pípnutí) je v `arclock_core`, a tedy
testovatelná na notebooku.

### 7.2 Displej

**Kódování znaků.** Řadič každé číslice má 4 vodiče a–d a znak se zadává 4bitovým
kódem (beze změny z v2) – [`encoding.ex`](../arclock_core/lib/arclock/hw/encoding.ex):

| Znak | `0`–`9` | `A` | `B` | `C` | `D` | `-` | mezera |
|---|---|---|---|---|---|---|---|
| kód abcd | 0000–1001 | 1010 | 1011 | 1100 | 1101 | 1110 | 1111 |

```elixir
def bits(code) when code in 0..15 do
  <<a::1, b::1, c::1, d::1>> = <<code::4>>    # rozklad na bity binárním vzorem
  [a, b, c, d]
end
```

Neznámý znak se zobrazí zhasnutý. Text se vždy normalizuje na přesně 3 znaky
(zarovnání doprava).

**Proces `HW.Display`** ([`display.ex`](../arclock_core/lib/arclock/hw/display.ex)):

* **Start:** pošle všem řadičům `888` a 2 s (`display_init_ms`) nic jiného
  nezobrazí – inicializace řadičů jako ve v2 a zároveň kontrola segmentů. Texty,
  které mezitím přijdou, si jen zapamatuje (`busy: true`) a po skončení ukáže
  poslední ([`display.ex:32`](../arclock_core/lib/arclock/hw/display.ex#L32)).
* **Test znaků:** projde `0123456789ABCD- ` po 400 ms (`{:test_step, …}`) a vrátí
  poslední text.
* **Zápis jen při změně:** `write/2` s textem, který už svítí, nic neudělá.
* **Zrcadlo:** každý skutečný zápis rozešle `{:hw_display, text}` na téma
  `"display"`. Zrcadlo v prohlížeči proto ukazuje **přesně to, co svítí**, včetně
  `888` při startu a testu znaků – ne to, co si myslí jádro.

**GPIO ovladač** ([`gpio_display.ex`](../arclock_firmware/lib/arclock_firmware/gpio_display.ex))
otevře 12 pinů a zapisuje bity:

```elixir
def write(st, codes) do
  for {refs, code} <- Enum.zip(st.digits, codes),
      {ref, bit} <- Enum.zip(refs, Arclock.HW.Encoding.bits(code)),
      do: GPIO.write(ref, bit)
  st
end
```

Piny (BCM): stovky 4, 17, 27, 22; desítky 10, 9, 11, 5; jednotky 6, 13, 19, 26.
GPIO 9/10/11 jsou piny SPI – proto vlastní `config.txt` s `dtparam=spi=off`
(kap. 12.3).

### 7.3 Bzučák: generace a krokování

`HW.Buzzer` ([`buzzer.ex`](../arclock_core/lib/arclock/hw/buzzer.ex)) přehrává
*n* pípnutí: tón (600 ms) – mezera (400 ms) – tón… Musí splnit tři věci:

1. neblokovat (žádné `Process.sleep`),
2. nový signál okamžitě přeruší rozehraný (pauza během 3 pípnutí konce),
3. ztlumení nesmí rozbít časování.

**Krokování časovači.** Stav je `on` (zní tón), `left` (zbývající tóny) a `gen`
(generace). Každý krok naplánuje další ([`buzzer.ex:67`](../arclock_core/lib/arclock/hw/buzzer.ex#L67)):

```elixir
defp step(%{on: true} = st) do                     # dozněl tón → mezera
  Process.send_after(self(), {:step, st.gen}, st.gap)
  set(st, false)
end

defp step(%{left: 0} = st), do: st                 # hotovo

defp step(st) do                                   # další tón
  Process.send_after(self(), {:step, st.gen}, st.tone)
  set(%{st | left: st.left - 1}, true)
end
```

**Generace místo rušení časovačů** – stejný trik jako epocha tiků (kap. 6.3).
Nový signál zvýší `gen`; kroky staré generace se zahodí:

```elixir
def handle_cast({:play, n}, st) do
  st = %{st | gen: st.gen + 1, left: n} |> set(false)
  {:noreply, step(st)}
end

def handle_info({:step, gen}, %{gen: gen} = st), do: {:noreply, step(st)}
def handle_info({:step, _old}, st), do: {:noreply, st}
```

**Ztlumení** odděluje *logický* stav `on` od *fyzického* výstupu `out`
([`buzzer.ex:83`](../arclock_core/lib/arclock/hw/buzzer.ex#L83)):

```elixir
defp output(st) do
  out = st.on and not st.muted
  if out == st.out, do: st, else: %{st | out: out, drv: st.driver.set(st.drv, out)}
end
```

Časování běží dál i ztlumené; ovladač dostane jen změny výstupu. Ztlumení uprostřed
tónu ho hned vypne, odztlumení uprostřed tónu ho dohraje.

---

## 8. Ukládání a obnova po výpadku

### 8.1 Co se ukládá

Na Pi v `/data/arclock/` (oddíl pro data, kap. 12.2):

| Soubor | Obsah | Kdy se zapisuje |
|---|---|---|
| `presets.etf` | vlastní předvolby, aktivní předvolby | při změně (efekt `{:persist, :presets, …}`) |
| `position.etf` | pozice `qual`, `elim`, `fin`; zda něco běželo | při změně pozice nebo začátku/konci odpočtu |
| `settings.etf` | tón, mezera, hash PINu, verze PINu, volba Wi-Fi | při změně v Nastavení |

Zbývající čas odpočtu se **neukládá** – po výpadku se sada neobnovuje, rozhodčí ji
spustí znovu (pravidla to tak řeší i bez elektroniky).

### 8.2 Formát a atomický zápis

[`persist.ex`](../arclock_core/lib/arclock/persist.ex):

```
┌──────┬─────────┬──────────────┬───────────────────────────────┐
│ "AC3"│ verze   │ CRC32 obsahu │ :erlang.term_to_binary(data)  │
│ 3 B  │ 1 B     │ 4 B          │ …                             │
└──────┴─────────┴──────────────┴───────────────────────────────┘
```

```elixir
def write(name, version, term) when version in 0..255 do
  payload = :erlang.term_to_binary(term)
  data = [@magic, <<version, :erlang.crc32(payload)::32>>, payload]
  …
  with :ok <- File.mkdir_p(Path.dirname(target)),
       {:ok, io} <- :file.open(tmp, [:write, :raw, :binary]),
       :ok <- write_sync(io, data),          # zápis + fsync
       :ok <- File.rename(tmp, target) do    # atomická výměna
    :ok
  end
end
```

**Proč je to bezpečné při výpadku (P3):** nový obsah se zapíše do `name.tmp`
a `fsync` zaručí, že je fyzicky na kartě. Teprve potom `rename` nahradí starý
soubor novým. Přejmenování je v souborovém systému atomické: po výpadku existuje
buď celý starý, nebo celý nový soubor, nikdy napůl zapsaný.

Čtení ověří značku, verzi schématu a CRC; cokoli nesedí → `{:error, _}` a volající
použije výchozí hodnoty. Poškozený soubor tedy časomíru nezastaví.

> **Omezení:** po `rename` se nedělá `fsync` adresáře. Při výpadku přesně v tu chvíli
> může přejmenování „nezůstat“ – pak platí stará verze, což je přijatelné
> (`technicky_navrh.md`, kap. 7.2).

### 8.3 Bezpečné dekódování a atomy

`binary_to_term(payload, [:safe])` odmítne vytvořit **nové atomy** (atomy se v BEAM
neuvolňují, takže by podvržený soubor mohl zahltit paměť). Má to ale háček: atom,
který ještě v běžícím systému neexistuje, dekódování odmítne i v platném souboru.
Atomy jako `:offer_break` vzniknou až načtením modulu `Race.Core`. Na Pi se moduly
načítají předem, při vývoji ale líně – proto `Race.Server` před čtením načte moduly
jádra explicitně ([`server.ex:96`](../arclock_core/lib/arclock/race/server.ex#L96)):

```elixir
Enum.each([Core, Arclock.Presets, Settings], &Code.ensure_loaded!/1)
```

### 8.4 Obnova po startu

`Core.restore/2` ([`core.ex:78`](../arclock_core/lib/arclock/race/core.ex#L78))
sestaví stav z předvoleb a pozice. Byl-li závod rozběhnutý nebo běžel odpočet,
nastaví `modal: :restart`:

* displej ukazuje `---` (jasný signál „časomíra se restartovala“),
* ovládající vidí dialog *Závod byl přerušen* s pozicí,
* povoleny jsou jen úpravy pozice a dvě tlačítka (Pokračovat / Začít znovu) –
  pravidlo 4 v kap. 4.4.

**Vývoj formátu.** Přibude-li do struktury nové pole (např. `wifi_mode`
v `Settings`), starý soubor ho nemá. `Settings.load/0` proto data prožene přes
`struct/2`, který chybějící pole doplní výchozí hodnotou
([`settings.ex:37`](../arclock_core/lib/arclock/settings.ex#L37)):

```elixir
{:ok, %__MODULE__{} = s} ->
  s |> Map.from_struct() |> then(&struct(__MODULE__, &1)) |> checked()
```

Při nekompatibilní změně se zvýší číslo schématu (`@schema`) a starý soubor se
zahodí jako neznámá verze.

---

## 9. Webové rozhraní – LiveView

### 9.1 Model LiveView

Phoenix LiveView generuje HTML **na serveru**. Pro každé otevřené okno běží na Pi
jeden proces `ClockLive`, spojený s prohlížečem websocketem. Když se změní data
procesu (*assigns*), LiveView spočítá, co se v HTML změnilo, a pošle prohlížeči jen
rozdíl (diff). Klepnutí na tlačítko s `phx-click="startq"` pošle serveru událost
`"startq"`.

Pro časomíru to znamená:

* **žádná logika v JavaScriptu** – rozhraní nemůže být s jádrem v rozporu,
* aktualizace displeje každou sekundu stojí desítky bajtů,
* po výpadku Wi-Fi se prohlížeč sám znovu připojí a dostane aktuální stav.

### 9.2 Sdílený a lokální stav

[`clock_live.ex`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex) rozlišuje dva
druhy dat:

| Sdílené (ze serveru, stejné pro všechny) | Lokální (jen toto okno) |
|---|---|
| `view` – stav závodu (`Core.view_state`) | `screen` – zobrazená obrazovka |
| `hw_display` – co svítí na displeji | `pos_open` – rozbalené „Upravit pozici“ |
| `beep_cfg`, `wifi`, `buzzer_muted` | `edit` – rozepsaná předvolba v editoru |
| `clients` – počet připojených | `pin_in` – zadávaný PIN, `modal`, `toast` |
| | `operator` – je toto okno ovládající? |

Sdílená data ClockLive **nikdy nemění sám** – jen pošle povel a počká, až přijde
nový stav broadcastem. Lokální data mění přímo.

### 9.3 Připojení (`mount/3`)

[`clock_live.ex:31`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex#L31):

```elixir
def mount(_params, _session, socket) do
  if connected?(socket) do
    Server.subscribe()                                   # "race"
    Arclock.HW.Display.subscribe()                       # "display"
    Phoenix.PubSub.subscribe(Arclock.PubSub, @clients_topic)
    Arclock.Net.Wifi.subscribe()                         # "wifi"
  end
  …
  |> put_view(Server.view_state())
  |> restore_operator()                                  # token → role (kap. 10)
```

`mount` běží dvakrát: poprvé při HTTP požadavku (statické HTML, aby stránka hned
něco ukázala), podruhé po připojení websocketu. Přihlášení k tématům má smysl jen
v druhém běhu – proto `connected?/1`.

### 9.4 Zprávy ze serveru

| Zpráva | Téma | Reakce ClockLive |
|---|---|---|
| `{:race, view}` | `race` | `put_view/2` – nový stav, přepočet aktivních předvoleb |
| `{:hw_display, text}` | `display` | zrcadlo displeje |
| `{:beep, n, tone, gap}` | `race` | odznak „♪×n“ + `push_event("beep")` pro zvuk v prohlížeči |
| `{:beep_settings, t, g}` | `race` | hodnoty v Nastavení |
| `{:pin_version, v}` | `race` | jiná verze → odhlásit ovládání (kap. 10) |
| `{:buzzer_muted, b}` | `race` | červená lišta |
| `{:wifi, status}` | `wifi` | stav Wi-Fi v Nastavení |
| `%{event: "presence_diff"}` | `clients` | počet připojených |

### 9.5 Události z prohlížeče

Všechny události procházejí jednou branou ([`clock_live.ex:202`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex#L202)):

```elixir
@viewer_events ~w(go pinopen pinclose pinkey popen)

def handle_event(event, params, socket) do
  if socket.assigns.operator or event in @viewer_events,
    do: {:noreply, ev(event, params, socket)},
    else: {:noreply, socket}
end
```

Sledující smí jen přepínat obrazovky, otevřít PIN a rozbalit kartu předvolby.
Kontrola je **na serveru**: skrytí tlačítek v HTML je jen pohodlí, ne ochrana –
upravený prohlížeč může poslat jakoukoli událost.

Funkce `ev/3` má klauzuli pro každou událost a většinou jen přeloží událost na
povel jádra:

```elixir
defp ev("startq", _, s), do: cmd(s, :start_qual)
defp ev("pos-set", %{"d" => d}, s), do: cmd(s, {:qual_step, int(d)})
defp ev("fisw", _, s), do: cmd(s, :switch)
```

Parametry z prohlížeče jsou řetězce a nedůvěryhodné: obrazovka se převádí na atom
jen ze seznamu povolených (`when s in @screens`), čísla přes `String.to_integer`,
kategorie porovnáním s pevným seznamem. `String.to_atom` na vstup z prohlížeče se
nepoužívá nikde (atomy se neuvolňují, kap. 8.3).

### 9.6 Navigace během odpočtu

Během odpočtu smí ovládající jen na obrazovku, které odpočet patří. Pravidlo hlídá
ClockLive (`go/2`, [`clock_live.ex:459`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex#L459))
i jádro (kap. 4.4). Přechod ovládajícího na Závod, Eliminaci nebo Finále je zároveň
povel `{:go, screen}` – mění, co displej ukazuje v klidu (Závod = pozice,
Eliminace/Finále = zhasnuto). Sledující přepínají obrazovky volně a displej
neovlivní.

### 9.7 Obrazovky: funkční komponenty

[`screens.ex`](../arclock_ui/lib/arclock_ui_web/screens.ex) obsahuje obrazovky jako
*funkční komponenty* – funkce, které z assigns vrátí HEEx šablonu. Jsou to přímé
převody funkcí `scr*` z prototypu `wireframes.html`; HTML i CSS třídy jsou stejné,
CSS ([`app.css`](../arclock_ui/assets/css/app.css)) je zkopírované z prototypu.

```elixir
def zavod(assigns) do
  v = assigns.view
  r = if v.run && v.run.owner == :qual, do: v.run
  …
  ~H"""
  <h1>{@title}</h1>
  <p class="sub">{pos_text(@view, @qp)}</p>
  …
  <button :if={!@r and !@q.done} class="btn primary huge" phx-click="startq" disabled={@any_run}>
    START
  </button>
  """
end
```

Texty odvozené ze stavu („Kvalifikace · sada 7 · řada CD“, souhrn předvolby,
skloňování „1 sada / 2 sady / 5 sad“) jsou v samostatném modulu
[`texts.ex`](../arclock_ui/lib/arclock_ui_web/texts.ex) – čisté funkce, snadno
testovatelné.

Responzivita (mobil / tablet / notebook) je čistě v CSS přes *container queries*
(`@container (min-width: 760px)`), šablony jsou pro všechny šířky stejné.

### 9.8 JavaScript

[`app.js`](../arclock_ui/assets/js/app.js) má asi 60 řádků a dva háky (*hooks*):

* **`Clock`** – uloží / smaže token ovládajícího v `localStorage` (událost
  `op-token`) a přehraje pípnutí přes WebAudio (událost `beep`), pokud to uživatel
  zapnul.
* **`Sound`** – zaškrtávátko „Pípání přehrávat i v tomto zařízení“; volba je
  v `localStorage`, tedy pro každé zařízení zvlášť.

Při každém (i opakovaném) připojení websocketu se posílá token:

```javascript
const liveSocket = new LiveSocket("/live", Socket, {
  params: () => ({_csrf_token: csrfToken, op: localStorage.getItem(TOKEN_KEY)}),
  …
})
```

`params` je **funkce**, ne objekt – vyhodnotí se při každém připojení, takže po
přihlášení a výpadku Wi-Fi se pošle už nový token.

### 9.9 Presence

`ArclockWeb.Presence` eviduje připojená okna a jejich roli (`:op` / `:viewer`).
Při změně role (přihlášení, odhlášení) ClockLive zavolá `Presence.update/4`.
Nastavení → Systém ukazuje „1 ovládá, 2 sledují“.

---

## 10. Přístup: role a PIN

### 10.1 Požadavky

* ovládat smí jen ten, kdo zná PIN; ostatní sledují,
* po obnovení stránky nebo výpadku Wi-Fi uprostřed sady **nesmí** být nutné PIN
  zadávat znovu,
* změna PINu musí okamžitě odebrat oprávnění všem ostatním,
* PIN nejde uhodnout zkoušením.

### 10.2 Uložení PINu

PIN se nikde neukládá v čitelné podobě. `Settings` drží sůl, hash a **verzi PINu**
([`settings.ex:102`](../arclock_core/lib/arclock/settings.ex#L102)):

```elixir
defp hash(pin, salt), do: :crypto.pbkdf2_hmac(:sha256, pin, salt, @iterations, 32)
```

PBKDF2 s 20 000 iteracemi je záměrně pomalý (desítky ms na Pi), aby byl pokus
o hrubou sílu drahý. Porovnání hashů používá `:crypto.hash_equals/2` (konstantní
čas).

**Hash se počítá mimo `Race.Server`.** Pomalý výpočet uvnitř serveru by zdržel tik
odpočtu. Proto `verify_pin/1` ([`server.ex:57`](../arclock_core/lib/arclock/race/server.ex#L57))
probíhá ve třech krocích:

```elixir
def verify_pin(pin) do
  case GenServer.call(__MODULE__, :pin_check_data) do     # 1. rychle: data + kontrola blokace
    {:locked, ms} -> {:error, {:locked, ms}}
    {:ok, settings} ->
      ok = Settings.check_pin(settings, pin)               # 2. pomalu: v procesu volajícího
      GenServer.call(__MODULE__, {:pin_attempt, ok, settings.pin_version})  # 3. rychle: výsledek
  end
end
```

Krok 3 nese verzi PINu, pro kterou se ověřovalo. Kdyby se PIN mezi kroky 1 a 3
změnil, verze nesouhlasí a pokus neprojde (klauzule `{:pin_attempt, true, version}`
vyžaduje shodu s aktuální verzí). Stejně `change_pin/1` spočítá hash v procesu
volajícího a server jen uloží výsledek.

**Blokace:** po 5 chybných pokusech se zadávání na 30 s zablokuje – pro celou
časomíru, ne pro jedno zařízení (zařízení se snadno odpojí a připojí s jinou adresou).

### 10.3 Token ovládajícího

Po správném PINu ClockLive podepíše **verzi PINu** a pošle ji prohlížeči:

```elixir
defp sign(version), do: Phoenix.Token.sign(ArclockWeb.Endpoint, @token_salt, version)
…
|> push_event("op-token", %{token: sign(v)})        # JS hák Clock → localStorage
```

Při každém připojení ([`restore_operator/1`, `clock_live.ex:76`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex#L76)):

```elixir
with token when is_binary(token) <- token,
     {:ok, version} <- Phoenix.Token.verify(ArclockWeb.Endpoint, @token_salt, token, max_age: @token_max_age),
     true <- version == Server.pin_version() do
  assign(socket, operator: true, op_version: version)
```

Token je podepsaný klíčem `secret_key_base` – prohlížeč ho nemůže podvrhnout ani
změnit. Platí, dokud se nezmění PIN: změna zvýší verzi a staré tokeny přestanou
odpovídat.

**Proč ne cookie relace?** Phoenix umí roli uložit do podepsané cookie, ale
LiveView cookie za běhu změnit nemůže (běží po websocketu, ne po HTTP). Token
v `localStorage` posílaný jako parametr připojení tento problém nemá.

### 10.4 Změna PINu za běhu

Server po změně rozešle `{:pin_version, v}`. Každý ovládající ClockLive porovná
s verzí, se kterou se přihlásil ([`clock_live.ex:173`](../arclock_ui/lib/arclock_ui_web/live/clock_live.ex#L173)):

```elixir
def handle_info({:pin_version, v}, %{assigns: %{operator: true, op_version: v}} = socket),
  do: {:noreply, socket}                       # moje vlastní změna – ovládám dál

def handle_info({:pin_version, _v}, %{assigns: %{operator: true}} = socket) do
  socket |> logout() |> toast("PIN byl změněn. Pro ovládání zadejte nový PIN.")
  …
```

Okno, které PIN změnilo, si nejdřív nastaví novou `op_version` a dostane nový token,
takže zůstane ovládajícím.

### 10.5 Zapomenutý PIN

Dvě cesty: SSH konzole (`Arclock.Settings.reset_pin()`) a USB flash disk se
souborem `arclock-reset-pin` (kap. 12.4). Obě volají `Race.Server.reset_pin/0`,
který nastaví 5678 a zvýší verzi.

---

## 11. Wi-Fi: přístupový bod a náhrada za USB adaptér

### 11.1 Úloha

Časomíra vysílá vlastní síť **ArcheryClock** (192.168.4.1, DHCP, DNS). Vysílat ji
má USB adaptér s anténou na skříni; když chybí nebo selže, vestavěná Wi-Fi Pi.
Návrat na adaptér nesmí přerušit spojení uprostřed sady.

### 11.2 Rozhodovací funkce

Logika je opět oddělená do čistých funkcí
([`ap_choice.ex`](../arclock_core/lib/arclock/net/ap_choice.ex)). Nejdřív *kam* chceme
([`target/2`](../arclock_core/lib/arclock/net/ap_choice.ex#L17)):

```elixir
def target(ifaces, mode) do
  {usb, builtin} = ifaces |> Enum.sort_by(& &1.ifname) |> Enum.split_with(& &1.usb)
  order = if mode == :auto, do: usb ++ builtin, else: builtin ++ usb
  case order do
    [first | _] -> first.ifname
    [] -> nil
  end
end
```

Pak *zda a kdy* přepnout ([`decide/5`](../arclock_core/lib/arclock/net/ap_choice.ex#L41)):

```elixir
cond do
  t == active -> :keep             # vysílá správné rozhraní
  not present -> {:switch, t}      # vysílající rozhraní zmizelo → hned
  user -> {:switch, t}             # rozhodčí změnil volbu → hned
  running -> :defer                # dobrovolná změna během odpočtu → počkat
  true -> {:switch, t}
end
```

| Situace | `decide` |
|---|---|
| adaptér vytažen během odpočtu | `{:switch, "wlan0"}` – hned, jinak by nebylo spojení vůbec |
| adaptér znovu zapojen během odpočtu | `:defer` – přepnutí by přerušilo spojení všem |
| totéž po skončení odpočtu | `{:switch, "wlan1"}` |
| rozhodčí zvolil „Jen vestavěná“ během odpočtu | `{:switch, "wlan0"}` – sám to chtěl |

### 11.3 Proces `Net.Wifi`

[`wifi.ex`](../arclock_core/lib/arclock/net/wifi.ex) každé 2 s zjistí rozhraní přes
ovladač, sleduje téma `"race"` (běží odpočet? změnila se volba?) a podle `decide/5`
přepíná. Události, na které reaguje:

| Zpráva | Význam |
|---|---|
| `:poll` (časovač, 2 s) | znovu načíst rozhraní |
| `{:race, view}` | změnil se stav `run` → přehodnotit (konec odpočtu uvolní čekající přepnutí) |
| `{:wifi_mode, mode}` | rozhodčí změnil volbu → přehodnotit s `user: true` |

Přepnutí ([`switch/2`, `wifi.ex:95`](../arclock_core/lib/arclock/net/wifi.ex#L95))
nejdřív **vypne staré** rozhraní a pak zapne nové – obě by jinak měla adresu
192.168.4.1 a síť by se rozbila. Stav rozesílá jako `{:wifi, status}` jen při změně.

Proč dotazování (polling) a ne události o připojení USB: dotaz na `/sys` každé 2 s
nic nestojí a je jednoduchý a spolehlivý; vytažení adaptéru se projeví do 2–4 s.

### 11.4 Ovladač na Pi

[`wifi_ap.ex`](../arclock_firmware/lib/arclock_firmware/wifi_ap.ex) zjistí rozhraní
z `/sys/class/net`:

```elixir
for name <- Enum.sort(names), File.dir?(Path.join([root, name, "wireless"])) do
  bus =
    case File.read_link(Path.join([root, name, "device", "subsystem"])) do
      {:ok, link} -> Path.basename(link)
      _ -> nil
    end
  %{ifname: name, usb: bus == "usb"}
end
```

USB adaptér se pozná podle **sběrnice** (`usb`), vestavěná Wi-Fi Pi 3 je na
sběrnici `sdio`. Podle jmen `wlan0` / `wlan1` to nejde: pořadí závisí na tom, který
ovladač jádra se načte dřív.

Samotné zapnutí přístupového bodu dělá VintageNet
([`wifi_vintage_net.ex`](../arclock_firmware/lib_target/wifi_vintage_net.ex)) –
`VintageNet.configure(ifname, WifiAp.config(), persist: false)`. `persist: false`
znamená, že se konfigurace neukládá: po startu vždy rozhoduje `Net.Wifi` podle
toho, co je skutečně připojené.

---

## 12. Firmware pro Raspberry Pi (Nerves)

### 12.1 Co Nerves dělá

Nerves sestaví z projektu **jeden soubor firmwaru** (`.fw`, ~36 MB): minimální
Linux (jádro, BusyBox), virtuální stroj Erlangu a release naší aplikace. Na Pi
neběží žádná distribuce, systemd ani správce balíčků – po startu jádra se rovnou
spustí BEAM a v něm naše aplikace (P5). Podrobnosti v `technicky_navrh.md`, kap. 1.1.

### 12.2 Oddíly karty

| Oddíl | Obsah | Zápis |
|---|---|---|
| boot A / rootfs A | firmware verze A (squashfs, jen pro čtení) | při aktualizaci |
| boot B / rootfs B | firmware verze B | při aktualizaci |
| `/data` (zbytek karty, ext4) | naše soubory `.etf` | aplikace |

Aktualizace zapíše novou verzi do neaktivní poloviny a přepne. Když nová verze
nenaběhne, Pi se vrátí ke staré. Systém jen pro čtení nemůže výpadek napájení
poškodit.

### 12.3 Konfigurace a `config.txt`

[`target.exs`](../arclock_firmware/config/target.exs) nastaví vše specifické pro Pi:
ovladače, adresář dat, port 80, vypnuté přesměrování na HTTPS (časomíra nemá
certifikát), síťová rozhraní bez Wi-Fi (tu řídí `Net.Wifi`) a heslo sítě.

Raspberry Pi čte při zapnutí `config.txt`. Systém Nerves má v něm zapnuté SPI, které
by obsadilo GPIO 9/10/11 displeje. Proto vlastní
[`config/rpi3/config.txt`](../arclock_firmware/config/rpi3/config.txt)
s `dtparam=spi=off`, zavedený kopií
[`fwup.conf`](../arclock_firmware/config/rpi3/fwup.conf), která se od originálu
liší jen cestou k `config.txt`. Test hlídá, že kopie odpovídá aktuální verzi
systému (`firmware.md`, kap. 3).

**Kód jen pro Pi.** `WifiVintageNet` volá VintageNet, který na notebooku není.
Leží proto v adresáři `lib_target/`, který se překládá jen pro cíl `rpi3`
([`mix.exs`](../arclock_firmware/mix.exs)):

```elixir
defp elixirc_paths(:host), do: ["lib"]
defp elixirc_paths(_target), do: ["lib", "lib_target"]
```

Vše, co jde testovat na notebooku (čtení `/sys`, konfigurace přístupového bodu),
je v `lib/` (`WifiAp`), v `lib_target/` je jen tenké volání knihovny.

**Program v C jen pro Pi.** `WifiPowerSave` (`lib_target/`) vypíná úsporný režim
Wi-Fi a zapíná `tcp_thin_linear_timeouts` – bez toho zrcadlo displeje
v prohlížeči zamrzalo na sekundy (rozbor a měření v `firmware.md`, kap. 9).
Systém Nerves nemá `iw`, proto stav mění malý program
[`c_src/wifi_ps.c`](../arclock_firmware/c_src/wifi_ps.c) přes nl80211 (libnl,
která v systému je). Překládá ho `elixir_make` podle
[`Makefile`](../arclock_firmware/Makefile) do `priv/wifi_ps`, a to jen při
křížovém překladu (Nerves nastaví `CROSSCOMPILE`); na notebooku se nepřekládá nic.
Druhou polovinu opatření dělá prohlížeč: `app.js` posílá každých 250 ms
`socket.ping`, aby klient Wi-Fi neusnul, a nepoužívá záložní long-polling.

### 12.4 Obnova PINu z USB disku

[`pin_reset.ex`](../arclock_firmware/lib/arclock_firmware/pin_reset.ex) je `Task`,
který po startu až 20 s hledá USB disk:

```
každou 1 s:
  zařízení = /sys/block/sd* → oddíly (sda1, sda2…) nebo celý disk
  žádné?          → čekat (do 20 s), pak skončit (:no_disk)
  nějaké          → pro každé: mount -t vfat -o ro → existuje arclock-reset-pin?
                     ano → Settings.reset_pin() + 5 pípnutí (:reset)
                     ne  → skončit (:no_file)
```

SD karta je `mmcblk0`, takže se mezi `sd*` neplete. Disk se připojuje jen pro čtení
a hned se odpojí. Funkce `run/1` přijímá v parametrech cestu k `/sys/block`, funkci
pro připojení a akci po nalezení – testy tak celý algoritmus prověří na notebooku
s falešným adresářem.

---

## 13. Testování

### 13.1 Vrstvy testů

| Vrstva | Co testuje | Soubory | Rychlost |
|---|---|---|---|
| jádro – scénáře | konkrétní průběhy podle pravidel | `qual_test.exs`, `other_test.exs` | ms |
| jádro – vlastnosti | invarianty v tisících náhodných scénářů | `property_test.exs` | s |
| server | skutečné časování, PubSub, PIN | `server_test.exs` | s |
| HW procesy | kódování, displej, bzučák (se simulací) | `test/arclock/hw/` | ms |
| Wi-Fi | rozhodování, proces se simulovaným ovladačem | `test/arclock/net/` | ms |
| UI | LiveView: role, PIN, obrazovky, předvolby | `clock_live_test.exs` | s |
| firmware | konfigurace, `config.txt`, `/sys`, obnova PINu | `arclock_firmware_test.exs` | ms |

Vše spustí `./test_all.sh` (formát, překlad bez varování, testy všech tří projektů).

### 13.2 Simulovaný čas: `RaceSim`

Jádro je čistá funkce, takže test nemusí čekat. [`race_sim.ex`](../arclock_core/test/support/race_sim.ex)
drží stav jádra, „hodiny“ a naplánovaný tik a zaznamenává efekty:

```elixir
def step(sim, event) do
  {core, fx} = Core.handle(sim.core, event, sim.now)
  next = Enum.reduce(fx, sim.next, fn
    :cancel_ticks, _ -> nil
    {:schedule_tick, at}, _ -> at
    _, n -> n
  end)
  …
end

def ticks(sim, n), do: ticks(step(%{sim | now: sim.next}, {:tick, sim.next}), n - 1)
```

`RaceSim` se chová jako `Race.Server` (provádí `:cancel_ticks` a `:schedule_tick`),
jen místo čekání posune hodiny rovnou na čas tiku. Celá kvalifikace (stovky tiků)
proběhne v milisekundách. Typický test:

```elixir
test "dvě řady: A 1 → C 1 → (kvalifikace) A 1 → C 1 → C 2 → A 2 → A 3 → C 3 → ---" do
  sim = two()
  {_, seq} =
    Enum.reduce(1..8, {sim, [display(sim)]}, fn _, {s, acc} ->
      s = s |> cmd(:start_qual) |> run_out()
      {s, acc ++ [display(s)]}
    end)
  assert seq == ["A 1", "C 1", "A 1", "C 1", "C 2", "A 2", "A 3", "C 3", "---"]
end
```

### 13.3 Vlastnostní testy

Scénářové testy prověří to, na co autor pomyslel. [`property_test.exs`](../arclock_core/test/arclock/race/property_test.exs)
(knihovna StreamData) generuje **náhodné posloupnosti** až 400 akcí – povely
v nesmyslném pořadí, tiky, čekání – a po každém kroku ověří invarianty:

* displej má vždy přesně 3 znaky ze zobrazitelné sady,
* **každý konec sady (i zrušení) = 3 pípnutí**, při ukončení nebo už při nule,
* displej se mění jen s efektem `{:display, …}`,
* pozice je v rozsahu předvolby (sada 1…max, perioda < počet řad),
* zbývající čas není záporný.

Druhá vlastnost uloží libovolný stav, obnoví ho přes `Core.restore/2` (simulace
výpadku) a ověří, že invarianty platí i po restartu. Najde-li StreamData chybu,
**zmenší** scénář na nejkratší posloupnost, která ji ještě vyvolá. Seznam
invariantů je i v `technicky_navrh.md`, kap. 10.2.

### 13.4 Testy LiveView

`Phoenix.LiveViewTest` připojí ClockLive bez prohlížeče a umí klepat
(`render_click`) a číst HTML. Jedna past: povel jde přes `Race.Server` a nový stav
přijde broadcastem, který LiveView zpracuje až **po** vyřízení klepnutí. HTML
vrácené z `render_click` je tedy ještě starý stav. Testy proto používají pomocnou
funkci ([`clock_live_test.exs`](../arclock_ui/test/arclock_ui_web/live/clock_live_test.exs)):

```elixir
defp click(view, event, params \\ %{}) do
  render_click(view, event, params)
  render(view)          # druhý dotaz se vyřídí až po broadcastu ve frontě
end
```

`render/1` je synchronní dotaz na proces LiveView; protože zpráva `{:race, view}`
už čeká ve frontě před ním, odpověď obsahuje nový stav.

Testy UI sdílejí jeden `Race.Server` (proto `async: false`) a každý začíná
restartem serveru se smazanými daty.

---

## 14. Jak systém rozšířit – recepty

### 14.1 Nový povel

1. **Jádro:** přidejte klauzuli `command/3` na správné místo podle pravidel
   v kap. 4.4 (smí během odpočtu? během dialogu po restartu?). Vraťte
   `{nový_stav, efekty}`; displej a ukládání se dopočítají samy.
2. **Test jádra:** scénář s `RaceSim` a přidání povelu do generátoru akcí
   v `property_test.exs`.
3. **UI:** tlačítko `phx-click="muj-povel"` ve `Screens` a klauzule
   `ev("muj-povel", …)` v ClockLive, která zavolá `cmd(s, :muj_povel)`.
   Má-li ho smět i sledující, přidejte ho do `@viewer_events` (obvykle ne).
4. **Dokumentace:** tabulka povelů v `technicky_navrh.md`, kap. 4.3; prototyp
   `wireframes.html`, pokud jde o viditelnou změnu.

### 14.2 Nové pole předvolby

1. `Presets`: výchozí hodnota ve vestavěných předvolbách a mez v `@limits`.
2. `Screens`: řádek v `@q_fields` / `@e_fields` / `@f_fields` – editor ho vykreslí
   sám.
3. Jádro: použití pole (např. v `start_cd`).
4. Uložené vlastní předvolby pole nemají – použijte `Map.get(p, :pole, výchozí)`,
   nebo doplňte migraci při načtení (kap. 8.4).

### 14.3 Nové nastavení

1. Pole v `defstruct` modulu `Settings` (výchozí hodnota doplní starým souborům
   chybějící pole, kap. 8.4), funkce `put_…` s validací a kontrola ve `valid?/1`.
2. `Race.Server`: `handle_call` a `store_settings/3` s novou zprávou pro PubSub.
3. ClockLive: assign v `mount`, `handle_info` pro zprávu, událost v `ev/3`.
4. Má-li se nastavení neukládat (jako ztlumení bzučáku), držte ho ve stavu serveru,
   ne v `Settings`.

### 14.4 Nový hardware

1. Behaviour ovladače a simulace v `arclock_core/lib/arclock/hw/`.
2. Proces (GenServer) s logikou, ovladač z konfigurace (`Application.get_env`).
3. Skutečný ovladač v `arclock_firmware/lib/` a nastavení v `target.exs`.
4. Potřebuje-li knihovnu, která na notebooku není, dejte jen tenké volání do
   `lib_target/` (kap. 12.3).

---

## 15. Rejstřík modulů a zpráv

### 15.1 Moduly

| Modul | Soubor | Úloha |
|---|---|---|
| `Arclock.Race.Core` | `arclock_core/lib/arclock/race/core.ex` | logika závodu, čistá funkce |
| `Arclock.Race.Server` | `…/race/server.ex` | stav, efekty, tiky, PIN |
| `Arclock.Presets` | `…/presets.ex` | vestavěné předvolby, validace |
| `Arclock.Settings` | `…/settings.ex` | nastavení, hash PINu |
| `Arclock.Persist` | `…/persist.ex` | formát souborů, atomický zápis |
| `Arclock.HW.Display` | `…/hw/display.ex` | displej: inicializace, test, zrcadlo |
| `Arclock.HW.Encoding` | `…/hw/encoding.ex` | kód znaků řadičů |
| `Arclock.HW.Buzzer` | `…/hw/buzzer.ex` | přehrávač pípnutí, ztlumení |
| `Arclock.HW.*.Driver`, `*.Sim` | `…/hw/*_driver.ex` | rozhraní ovladačů, simulace |
| `Arclock.Net.ApChoice` | `…/net/ap_choice.ex` | výběr Wi-Fi rozhraní, čistá funkce |
| `Arclock.Net.Wifi` | `…/net/wifi.ex` | proces výběru Wi-Fi |
| `ArclockWeb.ClockLive` | `arclock_ui/lib/arclock_ui_web/live/clock_live.ex` | jediná stránka, role, události |
| `ArclockWeb.Screens` | `…/screens.ex` | obrazovky a dialogy |
| `ArclockWeb.Texts` | `…/texts.ex` | texty odvozené ze stavu |
| `ArclockWeb.Presence` | `…/presence.ex` | připojená zařízení |
| `ArclockFirmware.GPIODisplay` | `arclock_firmware/lib/arclock_firmware/gpio_display.ex` | displej na GPIO |
| `ArclockFirmware.GPIOBuzzer` | `…/gpio_buzzer.ex` | bzučák na GPIO 21 |
| `ArclockFirmware.WifiAp` | `…/wifi_ap.ex` | rozhraní z `/sys`, konfigurace AP |
| `ArclockFirmware.WifiVintageNet` | `arclock_firmware/lib_target/wifi_vintage_net.ex` | ovladač Wi-Fi (VintageNet) |
| `ArclockFirmware.PinReset` | `…/pin_reset.ex` | obnova PINu z USB disku |
| `ArclockFirmware.WifiPowerSave` | `arclock_firmware/lib_target/wifi_power_save.ex` | vypnutý úsporný režim Wi-Fi (program `c_src/wifi_ps.c`) |

### 15.2 Témata a zprávy PubSub

| Téma | Zpráva | Odesílá | Přijímá |
|---|---|---|---|
| `race` | `{:race, view}` | Race.Server po každé události | ClockLive, Net.Wifi |
| `race` | `{:beep, n, tone, gap}` | Race.Server (efekt `:beep`) | ClockLive |
| `race` | `{:beep_settings, tone, gap}` | Race.Server (Nastavení) | ClockLive |
| `race` | `{:pin_version, v}` | Race.Server (změna PINu) | ClockLive |
| `race` | `{:wifi_mode, mode}` | Race.Server (Nastavení) | Net.Wifi |
| `race` | `{:buzzer_muted, bool}` | Race.Server | ClockLive |
| `display` | `{:hw_display, text}` | HW.Display při každém zápisu | ClockLive |
| `wifi` | `{:wifi, status}` | Net.Wifi při změně | ClockLive |
| `clients` | `presence_diff` | Phoenix.Presence | ClockLive |

### 15.3 Časovače a jejich zneplatnění

| Proces | Zpráva | Zneplatnění |
|---|---|---|
| Race.Server | `{:tick, epoch, at}` | epocha (`:cancel_ticks`) + kontrola `at` v jádře |
| HW.Buzzer | `{:step, gen}` | generace (nový signál) |
| HW.Display | `:init_done`, `{:test_step, …}` | příznak `busy` |
| Net.Wifi | `:poll` | – (běží stále) |
| ClockLive | `{:beep_off, ref}`, `{:toast_off, ref}` | reference (novější odznak / hláška) |
| ClockLive | `:pin_unlock` | – |

Všimněte si opakujícího se vzoru: **časovač se neruší, ale zneplatní** číslem nebo
referencí, kterou proces porovná při doručení. Je to jednodušší a spolehlivější než
rušení, protože zpráva zrušeného časovače už může být ve frontě.

---

## Příloha A. Příprava vývojového prostředí na Linuxu

Postup přípravy počítače s Linuxem pro vývoj softwaru časomíry: od čistého
systému po sestavený firmware. Ověřeno na **Fedora 43** (prosinec 2026); pro
Debian/Ubuntu jsou uvedeny odpovídající balíčky.

Co s prostředím jde dělat:

* vyvíjet a testovat celou aplikaci na notebooku – displej a bzučák se
  simulují (`mix phx.server`, `./test_all.sh`),
* sestavit firmware pro Raspberry Pi, zapsat ho na SD kartu a nahrát po Wi-Fi
  (podrobně `docs/firmware.md`).

### A.1 Přehled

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

### A.2 Systémové balíčky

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

### A.3 fwup

Nástroj pro zápis firmwaru není v repozitářích distribucí. Stáhněte balíček
z https://github.com/fwup-home/fwup/releases (soubor `fwup-<verze>.x86_64.rpm`,
resp. `fwup_<verze>_amd64.deb`) a nainstalujte:

```sh
sudo dnf install ./fwup-1.17.2-1.x86_64.rpm      # Fedora
sudo apt install ./fwup_1.17.2_amd64.deb         # Debian/Ubuntu
fwup --version
```

### A.4 asdf, Erlang a Elixir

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

### A.5 Hex, rebar a Nerves

```sh
mix local.hex --force
mix local.rebar --force
mix archive.install hex nerves_bootstrap --force
```

Archivy se instalují k dané verzi Elixiru – po změně verze v `.tool-versions`
je nutné příkazy zopakovat.

### A.6 SSH klíč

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

### A.7 První spuštění a ověření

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

### A.8 Práce s časomírou z notebooku

* **Wi-Fi a internet zároveň:** notebook připojte k internetu kabelem (nebo
  USB tetheringem z telefonu) a Wi-Fi k síti ArcheryClock. Kabel má přednost,
  internet jde dál po něm a časomíra je na 192.168.4.1.
* **Konzole:** `ssh 192.168.4.1` (bez hesla, klíčem); jednorázový příkaz
  `ssh 192.168.4.1 'RingLogger.grep(~r/error/)'`. Po výměně karty smazat starý
  klíč hostitele: `ssh-keygen -R 192.168.4.1`.
* **Aktualizace:** `MIX_TARGET=rpi3 MIX_ENV=prod mix upload 192.168.4.1`.

### A.9 Pomocné nástroje (`docs/tools`)

| Skript | Co dělá |
|---|---|
| `lvprobe.py` | připojí se k rozhraní jako prohlížeč a měří, jak plynule chodí aktualizace displeje (zamrzání přes Wi-Fi, `firmware.md` kap. 9) |
| `uishots.py` | vyfotí všechny obrazovky v headless Chromu (`google-chrome`) v zadané velikosti okna a změří, kolik se na nich posouvá – kontrola rozvržení pro telefon, tablet a notebook |

Oba jsou v čistém Pythonu 3 bez dalších knihoven; použití je v hlavičce skriptu.

### A.10 Editor

Libovolný. Pro VS Code rozšíření **ElixirLS** (doplňování, chyby při psaní);
formátování drží `mix format` (kontroluje ho i `./test_all.sh`).

### A.11 Řešení problémů

| Příznak | Řešení |
|---|---|
| `asdf install`: překlad Erlangu skončí chybou o `ncurses` nebo `openssl` | chybí vývojové balíčky z přílohy A.2 |
| `mix firmware`: *No SSH public keys found in ~/.ssh* | příloha A.6 |
| `mix firmware` / `mix burn`: *fwup not found* | příloha A.3 |
| `mix firmware`: chyba `mksquashfs` | chybí `squashfs-tools` |
| `mix burn` / `mix upload`: *script: command not found* | chybí `util-linux-script` (Fedora) |
| Varování o nesouladu verze Erlang/OTP | verze v `.tool-versions` neodpovídá systému Nerves (příloha A.4) |
| `mix test` ve firmwaru: chyba překladu kvůli `libmnl` | chybí `libmnl-devel` / `libmnl-dev` |
| `mix: command not found` mimo adresář projektu | asdf zná verze jen podle `.tool-versions`; pracujte v adresáři `gen3`, nebo nastavte globální verze (`asdf set -u …`, ve starším asdf `asdf global …`) |
