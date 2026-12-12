# Archery Clock gen3 – technický návrh

Verze 0.1 · 6. 12. 2026 · navazuje na `navrh_UI.md`, `popis_zavodu.md` a prototyp `wireframes.html`

## 1. Cíle a výchozí rozhodnutí

| Rozhodnutí | Volba |
|---|---|
| Hardware | **Beze změny z v2**: Raspberry Pi 3, tři řadiče číslic (4bitový kód na GPIO), bzučák na GPIO 21, 12V zdroj. |
| Platforma | **Elixir + Phoenix LiveView na Nerves** (Elixir 1.20 / OTP 29 – stejná hlavní verze OTP jako systém Nerves pro RPi 3, Phoenix 1.8, LiveView 1.2). |
| Ovládání | Webový prohlížeč (mobil, tablet, notebook) přes Wi-Fi přístupový bod časomíry. Nic se neinstaluje. |
| Zdroj pravdy | **Server (Pi).** Celý stav závodu i odpočet běží na Pi; prohlížeč je jen ovladač a zobrazení. Odpojení telefonu závod neovlivní. |
| Specifikace chování | `navrh_UI.md` + prototyp `wireframes.html` (spustitelná reference logiky) + uživatelský manuál. |

### Poučení z v2, která gen3 řeší

| Problém v2 | Příčina | Řešení v gen3 |
|---|---|---|
| Odpočet se časem zpožďuje | `Process.send_after(self(), :tick, 1000)` po každém kroku – zpoždění se sčítá | Tiky plánované k **absolutním okamžikům** z monotónních hodin (kap. 5.1) |
| 3 pípnutí přišla o 1 s později než `0` | Konec se vyhodnotil až tikem po zobrazení `0` | Zobrazení `0` a start 3 pípnutí v **jednom kroku** stavového automatu |
| Pípání blokuje proces na sekundy | `Process.sleep` v `Buzzer` | Neblokující přehrávač vzorů s časovači; nový signál přeruší starý (kap. 5.3) |
| Riziko poškození SD karty při vytažení ze zásuvky | Raspbian s RW systémem | Nerves: systém jen pro čtení, data v malém oddílu s atomickým zápisem (kap. 7) |
| Po výpadku se ztratí pozice závodu | Stav jen v paměti | Uložení pozice po každé změně, dialog „Závod byl přerušen“ (kap. 7) |
| Safari zapomínalo nastavení | Část stavu v prohlížeči | Veškerý stav na serveru, LiveView jen vykresluje |
| Ruční instalace, záloha přes `image-backup` | Raspbian | Firmware jako jeden soubor `.fw`, nahrání přes `mix burn` / `mix upload`, A/B oddíly s návratem (kap. 1.1, 9, `firmware.md`) |

### 1.1 Proč Nerves

[Nerves](https://nerves-project.org) z Elixirové aplikace vyrobí celý systém pro Raspberry Pi. Nevzniká
Raspberry Pi OS s doinstalovanými programy, ale jeden soubor firmwaru: minimální Linux,
Erlang/Elixir a naše aplikace, nic dalšího.

**Proč právě pro časomíru:**

| Výhoda | Co to znamená v provozu |
|---|---|
| Systém jen pro čtení | Časomíra se vypíná vytažením ze zásuvky. Systémový oddíl se nikdy nezapisuje, takže se nepoškodí. Data jsou v malém samostatném oddílu `/data` s atomickým zápisem (kap. 7). Raspberry Pi OS v2 tímto riskoval poškození karty. |
| Rychlý a stále stejný start | Naběhne za 10–15 s. Nespouštějí se žádné zbytečné služby a nic se samo neaktualizuje: časomíra se za rok chová stejně jako dnes. |
| Bezpečné aktualizace A/B | Nová verze se zapíše do druhého oddílu. Když nenaběhne, Pi se samo vrátí ke staré. Aktualizace jde po Wi-Fi jedním příkazem a předvolby zůstanou. |
| Firmware = jeden soubor | Náhradní SD karta je jen zápis souboru `.fw`. Žádná ruční instalace ani záloha celé karty (`image-backup` z v2). Starší verze jde kdykoli zapsat z archivu. |
| Vše v jednom projektu | Ovladače pinů, Wi-Fi přístupový bod, DHCP, DNS, web i logika jsou v Elixiru a v konfiguraci projektu (v gitu). Žádné ruční úpravy systémových souborů na Pi. |
| Vývoj na notebooku | Logika i rozhraní se vyvíjejí a testují na notebooku se simulovaným displejem a bzučákem. Na Pi jde až hotová verze. |
| Samoopravný běh | Erlang/OTP hlídá procesy: když spadne např. ovladač bzučáku, sám se restartuje a odpočet běží dál. |
| Vzdálená konzole | Přes SSH se lze připojit přímo do běžící aplikace: stav závodu, log, obnovení PINu, návrat verze. |

**Nevýhody a jak je řešíme:**

* První sestavení stahuje systém pro Pi a překladač (stovky MB) a potřebuje nástroj `fwup`. Jde o jednorázovou přípravu notebooku (`firmware.md`, kap. 2).
* Na Pi nejde jen tak doinstalovat program nebo ovladač. Ovladač USB Wi-Fi adaptéru musí být v systému Nerves pro RPi 3, proto je pro adaptér potřeba vlastní sestavení systému (kap. 8.2). Do té doby vysílá vestavěná Wi-Fi (kap. 8.3).
* Hlavní verze Erlang/OTP na notebooku musí odpovídat systému Nerves (nyní OTP 29).
* Ladí se přes SSH konzoli Elixiru, ne přes běžný linuxový shell.

## 2. Hardware (beze změny)

### 2.1 Zapojení GPIO (číslování BCM)

| Signál | Bit a | Bit b | Bit c | Bit d |
|---|---|---|---|---|
| Stovky | GPIO 4 | GPIO 17 | GPIO 27 | GPIO 22 |
| Desítky | GPIO 10 | GPIO 9 | GPIO 11 | GPIO 5 |
| Jednotky | GPIO 6 | GPIO 13 | GPIO 19 | GPIO 26 |
| Bzučák | GPIO 21 (1 = zní) | | | |

> **Pozor – SPI:** GPIO 9, 10, 11 jsou piny SPI0. Systém Nerves pro RPi 3 má v `config.txt` SPI zapnuté, proto má firmware vlastní `config/rpi3/config.txt` s `dtparam=spi=off` (zavádí ho kopie `config/rpi3/fwup.conf`, viz `firmware.md`, kap. 3). Ověřit při oživení (kap. 12).

### 2.2 Kód znaků řadiče číslic (z v2)

| Znak | a b c d | Znak | a b c d |
|---|---|---|---|
| 0 | 0 0 0 0 | 8 | 1 0 0 0 |
| 1 | 0 0 0 1 | 9 | 1 0 0 1 |
| 2 | 0 0 1 0 | A | 1 0 1 0 |
| 3 | 0 0 1 1 | B | 1 0 1 1 |
| 4 | 0 1 0 0 | C | 1 1 0 0 |
| 5 | 0 1 0 1 | D | 1 1 0 1 |
| 6 | 0 1 1 0 | `-` | 1 1 1 0 |
| 7 | 0 1 1 1 | prázdno | 1 1 1 1 |

Tabulka i čísla pinů budou v konfiguraci (`config/target.exs`), ne v kódu.

### 2.3 Inicializace řadičů

Jako ve v2: po startu se na všechny tři řadiče pošle kód `8` (inicializační příkaz, současně vizuální kontrola – rozsvítí se `888`) a po **2 s** se zobrazí první skutečný obsah. Pořadí zápisu bitů jednoho znaku je nepodstatné (řadič čte stav vstupů); přechodový stav trvá mikrosekundy.

### 2.4 Bzučák

GPIO 21 spíná bzučák (přes stávající spínací obvod). Software řídí jen zap/vyp; délky tónu a mezery jsou v konfiguraci (kap. 5.3).

## 3. Architektura

### 3.1 Struktura projektu (Nerves „poncho“)

```
arclock/                      # repozitář zmej/arclock (gen3)
├── docs/                     # návrhy, manuál, prototyp
├── arclock_core/             # čistá logika závodu – bez Phoenixu i hardwaru
│   └── lib/arclock/
│       ├── race/             # stavový automat (funkční jádro)
│       ├── presets/          # model a validace předvoleb, vestavěné předvolby
│       ├── persist/          # atomické ukládání stavu a předvoleb
│       └── hw/               # chování (behaviour) Display, Buzzer + simulace
├── arclock_ui/               # Phoenix + LiveView (HEEx, CSS z prototypu)
└── arclock_firmware/         # Nerves projekt: GPIO ovladače, síť, systém
```

* `arclock_core` a `arclock_ui` se vyvíjejí a testují **na notebooku** (host) se simulovaným displejem a bzučákem.
* `arclock_firmware` je přidá jako závislosti a doplní skutečné GPIO ovladače, síť a konfiguraci pro Pi.

### 3.2 Strom procesů

```
Arclock.Supervisor (one_for_one)
├── Arclock.Persist            # načte/uloží předvolby a pozici (oddíl /data)
├── Arclock.HW.Display         # GenServer: 3 znaky → GPIO (nebo simulace)
├── Arclock.HW.Buzzer          # GenServer: přehrávač pípacích vzorů
├── Arclock.Race.Server        # GenServer: stav závodu + plánování tiků
├── Phoenix.PubSub             # rozesílání stavu do všech prohlížečů
└── ArclockWeb.Endpoint        # HTTP + LiveView (port 80)
(+ na Pi: VintageNet – Wi-Fi AP, DHCP, DNS)
```

### 3.3 Tok dat

```
prohlížeč ──phx-click──▶ LiveView ──Race.Server.command/2──▶ Race.Core.handle/3
                                                                │
                      ┌─────────────── efekty ──────────────────┤
                      ▼                    ▼                    ▼
              HW.Display.show("143")  HW.Buzzer.play(3)   Persist.save(pozice)
                                                                │
LiveView (všechny klienty) ◀── PubSub {:race, view_state} ◀─────┘
```

Jediné místo, kde se mění stav závodu, je `Race.Server`. LiveView nemá vlastní kopii logiky – jen posílá povely a vykresluje `view_state`.

## 4. Logika závodu (funkční jádro)

### 4.1 Funkční jádro + tenký server

`Arclock.Race.Core` je **čistá funkce**:

```elixir
@spec handle(state, event, now_ms) :: {state, [effect]}
# event:  {:cmd, :start_qual} | {:cmd, :switch} | {:cmd, :pause} | {:tick, at_ms} | ...
# effect: {:display, "A 7"} | {:beep, 3} | {:schedule_tick, at_ms} | :cancel_ticks
#         | {:persist, :position | :presets, data} | {:reply, term} | :display_test
```

Nemá vedlejší účinky ani hodiny – čas dostává jako parametr. Díky tomu je celá logika testovatelná bez čekání a bez hardwaru (kap. 10). `Race.Server` jen předává události jádru a vykonává efekty.

### 4.2 Stav

Stav odpovídá prototypu (`wireframes.html`, objekt `S`), rozdělený na:

| Část | Obsah |
|---|---|
| `presets` | vlastní předvolby + aktivní id pro kvalifikaci / eliminaci / finále |
| `qual` | `phase` (`:training`/`:qual`), `set`, `period` (0/1 u dvou řad), `done`, `qso` (počet kol rozstřelu), `offer_break` |
| `elim` | `phase` (`:training`/`:match`), `set` |
| `fin` | `set`, `starter` (0/1) |
| `run` | běžící odpočet nebo `nil`: `owner` (`:qual`/`:dost`/`:brk`/`:elim`/`:fin`), `stage` (`:prep`/`:shoot`/`:end`), `remaining_ms`, `deadline` (monotónní čas konce), `prep_len`, `paused`, u finále `cfg`, `active`, `banks`, `shot`, u rozstřelu `so` |
| `idle_display` | co ukazuje displej v klidu: `:program` / `:blank` / `:dash` |
| `modal` | `:restart` nebo `nil` |

Pořadí řad (`order/2`): 1 řada → `[AB]`; 2 řady → lichá sada `[AB, CD]`, sudá `[CD, AB]`.

### 4.3 Povely

Povely odpovídají tlačítkům UI (kap. 3 v `navrh_UI.md`). Každý povel jádro **ověří proti stavu** (např. `start` jen bez běžícího odpočtu, `switch` jen ve finále ve stavu `:shoot` a bez pauzy) – neplatný povel se tiše zahodí. Tím jsou ošetřeny dvojité klepnutí i opožděné povely po obnovení spojení.

| Povel | Zdroj | Poznámka |
|---|---|---|
| `start_qual`, `start_elim`, `start_fin`, `{:start_dost, s}`, `{:start_brk, min}` | START | nástup (2 pípnutí); přestávka rovnou minuty, bez signálu |
| `qual_shootoff`, `elim_shootoff`, `fin_shootoff` | Rozstřel | kvalifikace jen po dokončení |
| `pause` / `resume` | Pauza / Pokračovat | 3 / 1 pípnutí; resume v nástupu = nový celý nástup, 2 pípnutí |
| `end` | Ukončit sadu / rozstřel / přestávku | v nástupu = zrušení bez posunu pozice; vždy 3 pípnutí |
| `switch` | PŘEPNOUT | jen ve střelbě bez pauzy; ignoruje se do **800 ms** po předchozím přepnutí |
| `{:brk_add, ±1}` | Přestávka ±1 min | |
| `{:go, obrazovka}`, `{:go, :dostrel, odkud}`, `dost_again` | navigace ovládajícího | mění jen to, co displej ukazuje v klidu; během odpočtu jen na jeho obrazovku |
| `qual_toggle_phase`, `{:qual_step, ±1}`, `{:qual_shift, "AB" \| "CD"}`, `elim_toggle_phase`, `{:elim_step, ±1}` | Upravit pozici, dialog po restartu | jen bez běžícího odpočtu |
| `next_qual`, `skip_break`, `take_break`, `elim_new_round`, `fin_new_match`, `{:fin_starter, 0 \| 1}` | | |
| `{:load_preset, id}`, `{:save_preset, p}`, `{:delete_preset, id}` | Předvolby | potvrzení dělá UI; odpověď `{:ok, id}` / `{:error, …}` |
| `restart_continue`, `restart_fresh` | dialog po restartu | |
| `{:test_beep, n}`, `test_display` | Nastavení | |
| `Race.Server.set_beep/2`, změna PINu, `set_wifi_mode/1` | Nastavení | mimo jádro (nastavení drží server); jen ovládající; uloží se hned (kap. 7) |

Všechny povely kromě zadání PINu smí poslat jen **ovládající** relace (kap. 8a). Kontrolu dělá server; sledující LiveView povely vůbec nenabízí, a i kdyby je prohlížeč poslal, zahodí se.

### 4.4 Referenční chování

Přechody stavů, signály a mezní případy jsou přesně popsané v `navrh_UI.md` (kap. 3 a 7) a ověřené v prototypu. Implementace jádra je v podstatě přepis funkcí prototypu (`advance`, `elAdvance`, `tickCd`, `tickFin`, `finNext`, `finSwitch`, `abortPrep`, akce `pause`, …) do Elixiru. Testy jádra (kap. 10) převezmou scénáře, které jsme v prototypu ověřovali.

## 5. Časování

### 5.1 Odpočet bez kumulace zpoždění

Při spuštění fáze se uloží `t0 = System.monotonic_time(:millisecond)` a délka. Tik *n* se plánuje na **absolutní okamžik** `t0 + n × 1000`:

```elixir
delay = max(0, t0 + n * 1000 - now())
Process.send_after(self(), {:tick, epoch, n}, delay)
```

* Zpoždění jednoho tiku (GC, zátěž) se nepřenáší na další – chyba nikdy nepřesáhne jeden tik a nesčítá se.
* `epoch` se zvýší při každém zrušení/pauze; staré tiky ve frontě se podle něj zahodí.
* Monotónní hodiny nejsou ovlivněné změnou systémového času (Pi nemá RTC).
* Očekávaná přesnost: odchylka tiku jednotky ms, za 4 minuty sady nulový drift.

### 5.2 Pauza

Při pauze se uloží zbývající čas v ms (`remaining_ms = deadline − now`), displej ukazuje `ceil(remaining_ms / 1000)`. Pokračování naplánuje nový `deadline = now + remaining_ms` – odpočet pokračuje přesně od zastavené hodnoty, včetně zlomku sekundy. Pauza v nástupu: pokračování spustí nástup znovu celý (`prep_len`).

### 5.3 Bzučák

* Signál = vzor `n × (tón, mezera)`. `HW.Buzzer` ho přehrává **neblokujícně** pomocí `send_after`; jeho proces zůstává volný.
* **Nový signál okamžitě přeruší** právě znějící (požadavek z `popis_zavodu.md`).
* Pípnutí začíná ve stejném kroku jádra jako změna displeje (efekty `{:display, …}` a `{:beep, n}` se vykonají hned za sebou, rozdíl v řádu µs).
* Délka tónu a mezery se nastavuje v **Nastavení** (100–2000 ms, krok 50 ms). Nová hodnota platí **hned** – `HW.Buzzer` si ji přečte při každém dalším signálu – a uloží se na disk (`settings.etf`, kap. 7). Výchozí hodnoty (i při poškozeném souboru): **tón 600 ms, mezera 400 ms** → 3 pípnutí trvají 2,6 s. V2 měla napevno 1 000 / 1 000 ms.

## 6. Webové rozhraní

### 6.1 LiveView

* Jedna `ArclockWeb.ClockLive` se stránkami jako živými komponentami: Závod, Dostřel, Přestávka, Eliminace, Finále, Předvolby, Editor, Nastavení. URL `/zavod`, `/eliminace`, … (live navigation), aby šlo obrazovku obnovit a zůstat na ní.
* Stav se do LiveView dostává přes `Phoenix.PubSub` (`"race"`): po každé změně a každém tiku server rozešle `view_state` (malá mapa: displej, nadpisy, povolená tlačítka, …). LiveView posílá jen změny (diff) – za sekundu desítky bajtů.
* **HTML a CSS** se převezmou z prototypu: stejná rozložení, kontejnerové dotazy (mobil < 760 px, tablet 760–1049 px, notebook ≥ 1050 px), stejné velikosti prvků. JavaScript prototypu se nahradí `phx-click` / `phx-change`. Vlastní JS (`assets/js/app.js`) má jen dva háky (hooks): uložení tokenu ovládajícího a zvuk pípnutí v prohlížeči přes WebAudio (zapíná se zaškrtávátkem, volba se pamatuje v prohlížeči). CSS je přímo z prototypu; Tailwind ani daisyUI z výchozí šablony Phoenixu se nepoužívají a esbuild sbalí JS i CSS.
* Zrcadlo displeje se vykresluje ze stejného řetězce znaků, který dostává hardware (`"A 7"`, `"143"`, `"---"`, `"   "`) – shoda je zaručená.
* Zamykání navigace během odpočtu a skrývání nepoužitelných tlačítek vychází z `view_state` – rozhoduje server.
* Potvrzovací dialogy (jen 3 povolené) přes `data-confirm`.

### 6.2 Spojení

* Nápis **● spojeno** odpovídá stavu WebSocketu LiveView; při výpadku se změní na **● odpojeno** (červeně) a ovládací prvky se zablokují, dokud se spojení neobnoví. Časomíra mezitím běží dál.
* Po obnovení spojení LiveView načte aktuální stav ze serveru – žádný stav se v prohlížeči neztrácí.
* Připojit se může více zařízení. Bez PINu jen **sledují**; ovládat může každé zařízení, které zadalo PIN (kap. 8a). Povely se zpracují v pořadí příchodu; validace povelů proti stavu (kap. 4.3) brání konfliktům.

### 6.3 Výkon na Pi 3

Phoenix na Pi 3 obslouží desítky klientů; náš provoz (1–3 klienti, 1 aktualizace/s) je zanedbatelný. Statické soubory (CSS, JS LiveView) se kompilují při sestavení firmwaru (`mix assets.deploy`), bez Node.js na Pi.

## 7. Ukládání a obnovení po výpadku

### 7.1 Co se ukládá

| Soubor | Obsah | Kdy |
|---|---|---|
| `/data/arclock/presets.etf` | vlastní předvolby, aktivní id (q, e, f) | při změně předvoleb |
| `/data/arclock/settings.etf` | délka tónu a mezery, hash PINu, verze PINu, volba Wi-Fi (`:auto` / `:builtin`) | při změně v Nastavení; při startu se načte, při chybě platí výchozí hodnoty (600 / 400 ms, PIN 5678) |
| `/data/arclock/position.etf` | `qual`, `elim`, `fin`, příznak „závod rozběhnutý“, při běžícím odpočtu informace, *co* běželo (owner, sada) | při každé změně pozice a při startu/konci odpočtu – **ne při každém tiku** |

Formát: `:erlang.term_to_binary` + verze schématu + CRC32. Při chybě CRC nebo neznámé verzi se použijí výchozí hodnoty (vestavěné předvolby).

### 7.2 Atomický zápis

Zápis do `soubor.tmp` → `fsync` → `rename` na cílový název. Při výpadku proudu kdykoli během zápisu zůstane vždy platná buď stará, nebo nová verze. (Erlang neumí `fsync` adresáře; výpadek těsně po přejmenování tak nejhůř vrátí předchozí verzi, nikdy poškozený soubor.) Oddíl `/data` (ext4 nebo F2FS na Nerves) je jediný zapisovaný; systém je jen pro čtení.

Objem zápisů: jednotky kB za závod → opotřebení SD karty zanedbatelné.

### 7.3 Start po výpadku

1. Pi naběhne (Nerves ≈ 10–15 s), řadiče se inicializují (`888`, 2 s).
2. `Persist` načte předvolby a pozici.
3. Je-li uložená pozice „rozběhnutá“ (stejná definice jako v prototypu: kvalifikace není na začátku a není dokončená, nebo eliminace/finále mimo výchozí stav): displej `---`, `modal = :restart` → dialog **Závod byl přerušen** s editorem pozice.
4. Běžel-li v okamžiku výpadku odpočet, pozice ukazuje **sadu, která byla přerušena** (nepočítá se, stejně jako zrušení během nástupu). Rozhodčí ji může opravit.
5. Jinak se rovnou zobrazí pozice (`A 1`).

Vypínání: jako dosud vytažením ze zásuvky – žádný povel „vypnout“ není potřeba.

## 8. Síť

* **Wi-Fi přístupový bod** přes `VintageNet` + `VintageNetWiFi` (režim AP), SSID **ArcheryClock**, WPA2, adresa **192.168.4.1/24**, vestavěný DHCP server. Vysílá USB adaptér, a když chybí, vestavěná Wi-Fi (kap. 8.3).
* **Port 80** – adresa v prohlížeči jen `192.168.4.1` (v2 vyžadovala `:4000`).
* **DNS**: všechny dotazy směřují na 192.168.4.1, takže funguje i jméno `http://casomira` (a telefony nehlásí „síť bez internetu“ tak agresivně). Detekci captive portálu (Android/iOS) obsloužit odpovědí, která síť označí jako bez internetu bez vyskakovacího okna – ověřit na zařízeních.
* Heslo Wi-Fi lze změnit v Nastavení (ukládá se do `/data`, VintageNet ho persistuje sám).
* **Dosah:** zkušenost z v2 – před displejem spojení stačí, **za displejem se ztrácí**. Vestavěná anténa Pi 3 je na desce uvnitř plechové skříně, signál prochází jen nekovovým čelním panelem. Řešení viz kap. 8.1.

### 8.1 Dosah Wi-Fi – možnosti

| Řešení | Jak | Výhody | Nevýhody |
|---|---|---|---|
| **A. USB Wi-Fi s externí anténou** | USB adaptér s konektorem RP-SMA, anténa na **horní hraně skříně** (průchodka nebo krátký prodlužovací kabel); vestavěná Wi-Fi jako náhrada (kap. 8.3) | levné (stovky Kč), všesměrový dosah i za displej, anténa odnímatelná | ovladač čipu musí být v systému Nerves pro RPi 3 – **ověřit před nákupem** (jinak vlastní sestavení systému s ovladačem) |
| **B. Ethernet + samostatný přístupový bod** | Pi připojené kabelem (port eth0, až 100 m) k malému AP / cestovnímu routeru v režimu AP; AP na skříni nebo u stolku rozhodčího | nejspolehlivější, žádné ovladače, AP lze umístit kamkoli (i ke stolku), venkovní AP odolá počasí | další krabička, napájení (12 V z našeho zdroje přes měnič nebo PoE), kabel na zemi |
| **C. Nekovové okénko ve skříni** | Pi umístit k horní nebo boční stěně a kus plechu u antény nahradit plastem | skoro zdarma, beze změny softwaru | zlepší jen směr, kam okénko míří; za skříní slabší |
| Mobil na střelecké čáře | současný provizorní stav | nic nestojí | rozhodčí není u ovladače |

**Rozhodnuto: A** (6. 12. 2026) – odpovídá vašemu záměru a řeší i stání za displejem. Vestavěná Wi-Fi zůstává zapnutá jako náhrada: bez adaptéru nebo při jeho poruše vysílá ona (kap. 8.3). Pokud bude stolek rozhodčího daleko (desítky metrů) nebo za překážkou, je **B** nejjistější. Výběr konkrétního USB adaptéru je v kap. 8.2.

### 8.2 USB Wi-Fi adaptér

Průzkum z 6. 12. 2026. Ceny jsou orientační; skladovou dostupnost v ČR je třeba
ověřit před nákupem.

**Výchozí stav.** Standardní systém `nerves_system_rpi3` (2.2.x) obsahuje jen
ovladač vestavěné Wi-Fi (`brcmfmac`). Pro **jakýkoli** USB adaptér je proto
potřeba **vlastní sestavení systému Nerves** s ovladačem čipu, případně i s jeho
firmwarem. Na ovladač s podporou režimu přístupového bodu (AP) je potřeba dbát:
časomíra síť vysílá, nepřipojuje se k jiné.

**Požadavky na adaptér.** Konektor RP-SMA pro odnímatelnou anténu (kvůli
umístění na horní hraně skříně), čip s ovladačem v jádře Linuxu
a s fungujícím režimem AP, napájení z USB portu Pi 3.

| Adaptér | Čip / ovladač jádra | Anténa | Cena | Co je potřeba v systému |
|---|---|---|---|---|
| **ALFA AWUS036ACHM** (doporučeno) | MediaTek MT7610U / `mt76x0u` | 1× RP-SMA, odnímatelná | ~49–54 € | `CONFIG_MT76x0U=m`; firmware `mediatek/mt7610u.bin` přes `rootfs_overlay` (Buildroot pro něj nemá volbu) |
| ALFA AWUS036ACM | MediaTek MT7612U / `mt76x2u` | 2× RP-SMA | ~57 € (Kaufland.cz ~1100 Kč) | `CONFIG_MT76x2U=m`, `BR2_PACKAGE_LINUX_FIRMWARE_MEDIATEK_MT76X2E` |
| adaptéry s RT5370 / RT5372 / RT5572 | Ralink / `rt2800usb` | podle výrobce | levné | `CONFIG_RT2X00=m`, `CONFIG_RT2800USB=m`, `CONFIG_RT2800USB_RT53XX=y` (pro RT5572 i `CONFIG_RT2800USB_RT55XX=y`); firmware už v systému je |

* **RT53xx/RT5572** dají nejméně práce: jen volby jádra, stejné jako mají oficiální
  systémy `nerves_system_rpi` a `nerves_system_bbb`. Kvalitní kusy s odnímatelnou
  anténou se ale v EU špatně shánějí.
* **AWUS036ACHM** je dostupný, má odnímatelnou anténu a ovladač `mt76` je
  v jádře dlouhodobě udržovaný a režim AP podporuje.

**Čemu se vyhnout:**

* **MT7601U** – ovladač neumí režim AP. Levné adaptéry s tímto čipem se často
  prodávají jako „RT5370“; před nákupem ověřit skutečný čip (`lsusb`: ID `148f:7601`).
* **TP-Link TL-WN722N v2/v3** – jiný čip (Realtek) než původní v1, bez spolehlivé
  podpory AP v jádře.
* **AR9271** (`ath9k_htc`) – funguje, ale adaptéry se už nevyrábějí.

**Postup vlastního systému** (krok 5):

1. Fork `nerves_system_rpi3` na tagu odpovídajícím použité verzi (nyní v2.2.5).
2. V `arclock_firmware/mix.exs` ho použít jako závislost s cestou
   (`path: "../nerves_system_arclock_rpi3"`, `nerves: [compile: true]`) místo
   `nerves_system_rpi3`.
3. `mix nerves.system.shell` → `make linux-menuconfig` (zapnout ovladač) →
   `make linux-update-defconfig`; firmware čipu přes `rootfs_overlay`
   nebo volbu Buildrootu.
4. První sestavení trvá na nativním Linuxu asi 15–30 min, další jen
   přírůstkově. Výsledný systém se ukládá do repozitáře, sestavení je opakovatelné.
5. Při přechodu na novou verzi Nerves se fork přenese na novější tag
   oficiálního systému (rebase několika změn v `defconfig`).

Návrh na doplnění voleb přímo do oficiálního `nerves_system_rpi3` je možný,
přijetí ale nejisté (podobný požadavek z roku 2020 je stále otevřený), proto
s ním nepočítáme.

**Alternativa bez vlastního systému – varianta B z kap. 8.1.** Pi připojené
kabelem k cestovnímu routeru v režimu AP s externí anténou, např. GL.iNet
GL-AR300M16-Ext (~39 $, napájení 5 V / 2 A). Ve firmwaru se jen změní rozhraní
(`eth0` místo `wlan0`) a DHCP/DNS převezme router nebo zůstane na Pi.

**Ověření po zprovoznění:** `VintageNet.info()` ukazuje rozhraní USB adaptéru
(`wlan0`, pokud je vestavěná Wi-Fi v `config.txt` vypnutá, jinak `wlan1`) v režimu AP, telefon vidí síť ArcheryClock, dosah se změří v terénu (krok 6),
včetně stání za displejem.

### 8.3 Náhrada: vestavěná Wi-Fi, když USB adaptér chybí

Schváleno 6. 12. 2026. Časomíra je použitelná i bez adaptéru (např. než se koupí)
a výpadek adaptéru nebo kabelu k anténě neznamená konec ovládání.

**Pravidla** (`Arclock.Net.ApChoice`, čisté funkce, testy na hostu):

* Síť ArcheryClock vysílá vždy **jen jedno** rozhraní; obě mají stejné SSID,
  heslo i adresu 192.168.4.1. Telefony se po přepnutí připojí samy a LiveView
  obnoví spojení bez nového zadání PINu (token, kap. 8a).
* Volba v **Nastavení → Wi-Fi časomíry**, ukládá se v `settings.etf`:
  * **Automaticky** (výchozí): USB adaptér, když je připojený, jinak vestavěná Wi-Fi.
  * **Jen vestavěná**: pro poškozenou anténu nebo adaptér, který je připojený, ale
    nevysílá – to software nepozná. Kdyby vestavěná chyběla, použije se adaptér.
* **Adaptér zmizí** (vytažený, uvolněný, porucha): přepne se **hned**, i během
  odpočtu.
* **Adaptér se znovu objeví**: když běží odpočet (i pozastavený), přepnutí
  **počká na jeho konec**; Nastavení to ukazuje. Jinak se přepne hned.
* **Změnu volby** udělal rozhodčí sám → platí hned, i během odpočtu.
* Přepnutí přeruší spojení všech zařízení asi na 5–15 s. Odpočet, displej
  a bzučák na Wi-Fi nezávisí a běží dál.

**Provedení:**

* `Arclock.Net.Wifi` (GenServer v `arclock_core`, start po `Race.Server`)
  každé 2 s zjistí rozhraní přes ovladač (`Arclock.Net.Wifi.Driver`), sleduje
  téma `"race"` (běží odpočet? změna volby `{:wifi_mode, m}`) a stav rozesílá
  na téma `"wifi"`. Na hostu ovladač `Arclock.Net.Wifi.Sim`.
* Na Pi ovladač `ArclockFirmware.WifiVintageNet`: rozhraní ze `/sys/class/net`
  (jen ta s adresářem `wireless`); **USB adaptér se pozná podle sběrnice**
  (`device/subsystem` → `usb`, vestavěná Wi-Fi Pi 3 je `sdio`), ne podle jména
  `wlan0`/`wlan1`, jehož pořadí závisí na načtení ovladačů. AP se zapne
  `VintageNet.configure(ifname, …, persist: false)`, vypne `VintageNet.deconfigure`;
  nejdřív se vypne staré rozhraní, aby adresa nebyla na dvou místech.
  Konfigurace se neukládá, po startu se vždy rozhoduje podle připojeného hardwaru.
* V `config :vintage_net` proto Wi-Fi rozhraní nejsou; `config.txt` vestavěnou
  Wi-Fi **nevypíná**.

## 8a. Přístup – PIN

* Každá nová relace prohlížeče je **sledující**. Ovládat smí jen relace, která zadala správný PIN.
* **PIN:** 4–8 číslic, výchozí **5678**. Ukládá se v `settings.etf` jako hash (PBKDF2-HMAC-SHA256 se solí) spolu s `pin_version` (číslo verze).
* **Po správném PINu** server pošle prohlížeči podepsaný token (`Phoenix.Token` s `pin_version`). Prohlížeč ho uloží do `localStorage` a posílá ho při každém připojení LiveView (parametr `op`). LiveView token ověří proti aktuální `pin_version`, takže rozhodčí nemusí PIN zadávat znovu po výpadku Wi-Fi nebo obnovení stránky. Cookie relace se k tomu nepoužívá: LiveView ji za běhu změnit neumí.
* **Změna PINu** zvýší `pin_version` a rozešle se přes PubSub: všechny ostatní ovládající relace se okamžitě přepnou na sledující; zařízení, které PIN změnilo, dostane novou verzi a ovládá dál. **Přestat ovládat** relaci vrátí mezi sledující.
* **Ochrana proti zkoušení:** po 5 chybných pokusech se zadávání PINu na 30 s zablokuje (celá časomíra, ne jen jedno zařízení – adresy z DHCP se mohou měnit).
* **Sledující LiveView:** vlastní obrazovky (Závod, Přestávka, Eliminace, Finále) jen se zobrazením – bez ovládacích prvků, bez Předvoleb a Nastavení. Sledující si obrazovku volí sám; nijak tím neovlivní ovládajícího.
* **Zapomenutý PIN – obnovení na 5678** (schváleno):
  1. vložit do Pi USB flash disk (FAT32) se souborem `arclock-reset-pin` (prázdný soubor) a časomíru zapnout – při startu se PIN nastaví na výchozí, ostatní nastavení i předvolby zůstanou; potvrzení 5 pípnutí. `ArclockFirmware.PinReset` hledá disk 20 s po startu, oddíly (`/dev/sd*`) připojí jen pro čtení (`mount -t vfat -o ro`); jádro systému exFAT ani NTFS neumí. Disk se nemění, proto ho je třeba po obnově vytáhnout; nebo
  2. přes SSH (`ssh 192.168.4.1`, klíč správce) příkazem `Arclock.Settings.reset_pin()`.
* Heslo Wi-Fi a PIN jsou dvě různé věci: heslo Wi-Fi pustí zařízení do sítě (sledovat), PIN dovolí ovládat.

## 9. Sestavení, instalace a aktualizace

Podrobný postup je v **`firmware.md`**: příprava notebooku, sestavení, první instalace,
aktualizace, návrat verze, SSH konzole, záloha dat a řešení problémů. Přehled:

| Úkon | Postup |
|---|---|
| Vývoj na notebooku | `cd arclock_ui && mix phx.server` – simulovaný displej a bzučák |
| Testy | `./test_all.sh` |
| Sestavení firmwaru | `cd arclock_ui && MIX_ENV=prod mix assets.deploy`, pak `cd arclock_firmware && MIX_TARGET=rpi3 MIX_ENV=prod mix firmware` → `_build/rpi3_prod/nerves/images/arclock_firmware.fw` |
| První instalace | `mix burn` na SD kartu (smaže i `/data`), nebo `fwup soubor.fw` na jiném počítači |
| Aktualizace | po Wi-Fi `mix upload 192.168.4.1` (SSH klíč vložený při sestavení), nebo `mix burn --task upgrade`; `/data` zůstává |
| Bezpečnost aktualizace | A/B oddíly: nová verze se zapíše do neaktivního oddílu a potvrdí se až po úspěšném startu aplikace, jinak se Pi vrátí ke staré. Ručně `Nerves.Runtime.revert()`. |
| Záloha | archiv souborů `.fw` podle verzí (+ `git tag`); předvolby přes SFTP z `/data/arclock/presets.etf` |

## 10. Testování

| Úroveň | Co | Jak |
|---|---|---|
| Jednotkové testy jádra | všechny přechody stavů, signály, mezní případy | ExUnit nad `Race.Core.handle/3` s umělým časem – bez čekání. Scénáře převzaté z ověřování prototypu (kap. 10.1). |
| Vlastnostní testy | invarianty – úplný seznam v kap. 10.2 | `StreamData`, náhodné posloupnosti povelů, tiků a čekání |
| Časování | drift odpočtu, přesnost okamžiku pípnutí | test `Race.Server` s injektovanými hodinami; na Pi měření logovaných časů zápisů GPIO (volitelně logický analyzátor na GPIO 21 a jednotkách) |
| LiveView | obrazovky, povolená tlačítka, zamykání navigace | `Phoenix.LiveViewTest` |
| Ukládání | výpadek uprostřed zápisu | test s přerušením mezi `write` a `rename`; na Pi opakované vytažení napájení během závodu |
| Přístup | sledující nevykoná povel; PIN správně/špatně, blokace po 5 chybách, zneplatnění ostatních relací po změně PINu, poškozený `settings.etf` → výchozí hodnoty | `Phoenix.LiveViewTest`, ExUnit |
| Hardware (oživení) | piny, kódy znaků, bzučák | stránka Nastavení: test displeje (všechny znaky) a bzučáku |

### 10.1 Klíčové scénáře (z ověřování prototypu)

* Kvalifikace se 2 řadami: pořadí `A 1 → C 1 → C 2 → A 2 …`, přechod trénink → kvalifikace (číslování od 1), nabídka přestávky po zadané sadě, dokončení `---`.
* `1 → 0`: displej `0` a 3 pípnutí ve stejném kroku.
* Ukončení během nástupu: 3 pípnutí, pozice beze změny, START = tatáž sada s celým nástupem.
* Pauza ve střelbě: 3 pípnutí, čas stojí, pokračování 1 pípnutí od zastavené hodnoty. Pauza v nástupu: pokračování = celý nástup, 2 pípnutí.
* Finále jednotlivci: po přepnutí vždy celých 20 s; automatické přepnutí po vypršení bez signálu; PŘEPNOUT po posledním šípu = konec se 3 pípnutími.
* Finále týmy/mix: banky 120/80 s, přepnutí po polovině šípů, rozstřel 3 šípy / 60 s a 2 šípy / 40 s.
* Rozstřel po kvalifikaci: libovolný počet kol, prázdný displej mezi koly, krok zpět v Upravit pozici ho zruší.
* Další kvalifikace: program od začátku s tréninkem.
* Dostřel: rychlé volby po šípech, maximum = délka sady části závodu, návrat na volající obrazovku, pozice beze změny.
* Přestávka: minuty → při 120 s 1 pípnutí a sekundy, 60 s 2 pípnutí, 0 3 pípnutí.
* Restart: obnovení pozice, oprava pozice v dialogu, Začít znovu.

Testy: `arclock_core/test/arclock/race/qual_test.exs` (kvalifikace, pauza, ukončení,
rozstřel) a `other_test.exs` (dostřel, přestávka, eliminace, finále, předvolby, restart).
Čas je simulovaný (`test/support/race_sim.ex`), testy tedy nečekají.

### 10.2 Invarianty (vlastnostní testy)

Ověřují se v `arclock_core/test/arclock/race/property_test.exs` (funkce `check_invariants/2`).
StreamData generuje náhodné posloupnosti až 400 kroků: povely ze všech částí závodu,
tiky a čekání v délce zlomků sekundy. Po **každém** kroku musí platit:

1. **Displej** má vždy přesně 3 znaky a jen ze sady, kterou umí řadiče (`0–9`, `A–D`, `-`, mezera).
2. **Každý konec sady = 3 pípnutí.** Skončí-li odpočet povelem (ukončení, zrušení
   v nástupu), obsahují efekty toho kroku `{:beep, 3}`.
3. **Konec odpočtu časem** (přechod do stavu „0“) obsahuje `{:beep, 3}` ve stejném
   kroku jako zobrazení `0`.
4. **Displej se nemění bez efektu:** každá změna textu je doprovázena efektem `{:display, text}`.
5. **Pozice kvalifikace v rozsahu aktivní předvolby:** sada v `1..počet sad` dané
   fáze (trénink/kvalifikace), řada v rozsahu počtu řad (dokud není kvalifikace dokončená).
6. **Sady eliminace a finále** jsou vždy ≥ 1; zbývající čas odpočtu nikdy není záporný.

Druhá vlastnost ověřuje totéž po **restartu**: z náhodného rozběhnutého stavu se
vytvoří uložená data, `Race.Core.restore/2` z nich obnoví stav (vždy bez běžícího
odpočtu) a na něm běží další náhodná posloupnost.

Kontrola citlivosti: po dočasném odstranění 3 pípnutí při ukončení sady vlastnostní
test chybu našel a vypsal nejkratší posloupnost, která ji způsobí.

## 11. Nastavení a servis (rozšíření oproti prototypu)

* Test bzučáku (1×/2×/3×) a displeje (všechny znaky) – jako v prototypu.
* Systém: verze firmwaru, adresa, SSID, počet připojených klientů, doba běhu.
* Bzučák: **vypnutí** pro zkoušení (např. doma). `Race.Server.set_buzzer_muted/1` → `HW.Buzzer.mute/2`; časování signálů běží dál, jen se nezapne výstup. Záměrně se **neukládá** – po restartu je bzučák vždy zapnutý, aby závod nezačal potichu. Dokud je vypnutý, ukazuje se na všech obrazovkách všech zařízení červená lišta s tlačítkem Zapnout (jen ovládající).
* Wi-Fi: volba Automaticky / Jen vestavěná a stav (které rozhraní vysílá, zda je adaptér připojen, zda čeká přepnutí) – kap. 8.3. Změna hesla.
* Bzučák: délka tónu a mezery (kap. 5.3), uložení na disk, výchozí hodnoty.
* Přístup: změna PINu, přestat ovládat (kap. 8a).
* Simulace restartu se v produkci **nezobrazuje** (jen v prototypu).

## 12. Postup implementace

1. **Kostra projektu** (poncho), CI s testy na hostu.
2. **`arclock_core`**: model předvoleb + vestavěné předvolby, `Race.Core` – kvalifikace, pak dostřel, přestávka, eliminace, finále; testy podle kap. 10.1.
3. **`Race.Server`** s časováním (kap. 5) a simulovaným HW; ukládání (kap. 7).
4. **`arclock_ui`**: převod HTML/CSS prototypu do HEEx komponent, napojení na PubSub; testy LiveView.
5. **`arclock_firmware`**: Nerves rpi3, GPIO ovladače, `config.txt` (SPI vypnuté), VintageNet AP + DNS, port 80, výběr Wi-Fi rozhraní s náhradou (kap. 8.3), obnovení PINu z USB flash disku – hotovo. Zbývá ovladač USB Wi-Fi adaptéru ve vlastním systému Nerves (kap. 8.2), až bude adaptér koupený.
6. **Oživení na Pi**: test displeje a bzučáku, měření časování, test výpadku napájení, dosah Wi-Fi v terénu – postup krok za krokem je v `firmware.md`, kap. 4.3 (výběr a výroba SD karty v kap. 4.1–4.2).
7. **Zkušební provoz** na tréninku, pak závod. SD karta s v2 zůstává jako záloha.

## 13. Rozhodnuto (6. 12. 2026)

1. **Délka pípnutí** se nastavuje v Nastavení, ukládá na disk a platí hned. Výchozí hodnoty a hodnoty při poškozeném souboru: tón 600 ms, mezera 400 ms.
2. **PIN pro ovládání** (výchozí 5678, měnitelný v Nastavení). Bez PINu jen sledování.
3. **Inicializace řadičů** (kód `8` + 2 s) se zachová – není jisté, zda ji vyžaduje firmware řadičů; navíc slouží jako kontrola všech segmentů.
4. **Dosah Wi-Fi:** USB Wi-Fi adaptér s externí odnímatelnou anténou na horní hraně skříně (kap. 8.1, varianta A); vestavěná Wi-Fi jako náhrada, když adaptér chybí nebo selže, s volbou Jen vestavěná a návratem na adaptér až po skončení odpočtu (kap. 8.3).
5. **Zapomenutý PIN** se obnoví na 5678 USB flash diskem se souborem `arclock-reset-pin` (kap. 8a).

## 14. Otevřené otázky

1. Volba USB Wi-Fi adaptéru (kap. 8.2): doporučený ALFA AWUS036ACHM s vlastním sestavením systému Nerves, nebo varianta B (Ethernet + samostatný AP) bez vlastního systému.
