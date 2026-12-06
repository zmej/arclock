# Archery Clock gen3 – návrh obrazovek a navigace

Podklady: `Popis zavodu.odt`, poznámky k hodnocení (5. 12. 2026), kód v2 (`arclock1.tar.gz`).

## 1. Výchozí rozhodnutí (z poznámek)

| Oblast | Rozhodnutí |
|---|---|
| Obsluha | Jedna osoba, jedno ovládací zařízení (jako ve v2). |
| Řízení | Závod podle uložené předvolby; obsluha v ideálním případě jen startuje/zastavuje sady, řada a číslo sady se přepínají automaticky. |
| Řady | 1 nebo 2 řady. Při 2 řadách: lichá sada AB → CD, sudá sada CD → AB (platí pro trénink i kvalifikaci). |
| Displej mezi sadami | Písmeno řady + číslo sady, která bude střílet: `A 1`, `C10`. |
| Čas na šíp | Nastavitelný, výchozí 30 s. |
| Přestávka | Délku zadá obsluha. Displej ukazuje minuty; při 2:00 signál a přepnutí na sekundy; při 1:00 signál; při 0 signál. |
| Střídavá střelba | Displej ukazuje jen čas. Po vypršení limitu se automaticky přepne na soupeře. |
| Chyby | Řešit později; zatím jen ruční korekce pozice (obrazovka 3) – potvrzeno, na závodech se to stává. |
| Trénink vs. kvalifikace | Na displeji se neodlišují; poslední tréninkovou a první soutěžní sadu ohlašuje rozhodčí ústně. |
| Zvuk a čas | Pípnutí je součástí času: odpočet začíná současně s prvním pípnutím. Pípání nesmí odpočet zdržet. |
| Pípání přestávky | Graduje: 2:00 → 1×, 1:00 → 2×, konec → 3×. |
| Konec sady | 3 pípnutí začínají přesně v okamžiku, kdy se `1` mění na `0`. |
| Spuštění časomíry | Automaticky se načte předvolba naposledy použitá v kvalifikaci posledního závodu. |
| První spuštění | Načte se vestavěná výchozí předvolba „Kvalifikace – terčová“ (1 řada, 3 tréninkové sady). |
| Střídavá střelba | Při přepnutí (ručním i automatickém) se nepípá. |
| Ruční režim z v2 | Samostatně nebude. Řídicí obrazovky Závod a Eliminace mají tlačítko **Dostřel** (ve finále se dostřely nedělají); z Dostřelu se vrací na obrazovku, odkud byl vyvolán. |
| Zrcadlo displeje | Na všech řídicích obrazovkách i na Přestávce se v aplikaci zobrazuje přesně to, co je na displeji. |
| Displej mezi sadami eliminací a finále | Prázdný. |

Omezení hardwaru: displej má 3 sedmisegmentové pozice a umí znaky `0–9`, `A–D`, `-`, prázdno. Tomu odpovídají všechny formáty níže.

## 2. Předvolby

Předvolby jsou tří druhů: **kvalifikace** (trénink a kvalifikace), **eliminace** a **finále**. Každý druh má svou načtenou předvolbu.

### 2a. Předvolba kvalifikace

| Parametr | Výchozí | Poznámka |
|---|---|---|
| Název | – | Povinný, unikátní. |
| Počet řad | 1 | 1 nebo 2. |
| Sekund na šíp | 30 | |
| Šípů v sadě | 6 *(návrh)* | Potřeba pro výpočet délky sady (12 × 6 venku, 20 × 3 v hale). |
| Tréninkových sad před kvalifikací | 3 | Může být 0 (trénink nemusí být vždy). |
| Kvalifikačních sad | 12 | |
| Nabídnout přestávku po sadě | 6 *(návrh)* | Prázdné = nenabízet. Přestávka se jen nabídne, délku zadá obsluha. |
| Doba nástupu | 10 s *(návrh – jen pro jistotu nastavitelné)* | |

### 2b. Předvolba eliminace

| Parametr | Jednotlivci | Týmy | Mix týmy |
|---|---|---|---|
| Kategorie | jednotlivci | týmy | mix týmy |
| Sekund na šíp | 30 | 20 | 20 |
| Šípů v sadě | 3 | 6 | 4 |
| Šípů v rozstřelu (pevně dle kategorie, není v předvolbě) | 1 | 3 | 2 |
| Tréninkových sad | 2 | 2 | 2 |
| Doba nástupu | 10 s | 10 s | 10 s |
| → délka sady | 90 s | 120 s | 80 s |
| → délka rozstřelu | 30 s | 60 s | 40 s |

Délka sady = šípů v sadě × sekund na šíp, délka rozstřelu = šípů v rozstřelu × sekund na šíp; počet šípů v rozstřelu se nenastavuje – jednotlivci vždy 1 šíp, družstva tolik šípů, kolik má družstvo členů (týmy 3, mix 2). Volba kategorie v editoru doplní výchozí hodnoty, které lze dál upravit (např. para). Tréninková sada má stejnou délku jako eliminační sada předvolby. Eliminace se střílí na 1 řadu.

### 2c. Předvolba finále

| Parametr | Jednotlivci | Týmy | Mix týmy |
|---|---|---|---|
| Kategorie | jednotlivci | týmy | mix týmy |
| Sekund na šíp | 20 | 20 | 20 |
| Šípů v sadě (na stranu) | 3 | 6 | 4 |
| Šípů v rozstřelu na stranu (pevně dle kategorie, není v předvolbě) | 1 | 3 | 2 |
| Doba nástupu | 10 s | 10 s | 10 s |
| → sada | 20 s na každý šíp, střídavě po šípu | banka 120 s, přepnutí po 3 šípech | banka 80 s, přepnutí po 2 šípech |
| → rozstřel | 20 s, 1 šíp | 60 s, 3 šípy (jen první polovina sady) | 40 s, 2 šípy (jen první polovina sady) |

Jednotlivci: na každý šíp „sekund na šíp“ a střídá se po každém šípu. Týmy a mix: banka strany = šípů × sekund na šíp, přepíná se po polovině šípů; rozstřel = šípů v rozstřelu × sekund na šíp a každá strana vystřelí všechny šípy rozstřelu najednou. Před finále se trénink nestřílí. Finále se střílí na 1 řadu.

**Vestavěné předvolby** (nelze smazat, lze duplikovat a upravit kopii):
- *Kvalifikace – terčová*: 1 řada, 30 s/šíp, 6 šípů, 3 tréninkové + 12 sad, přestávka po 6. sadě. **Výchozí při prvním spuštění.**
- *Kvalifikace – halová*: 1 řada, 30 s/šíp, 3 šípy, 3 tréninkové + 20 sad, přestávka po 10. sadě.
- *Eliminace – jednotlivci*, *Eliminace – týmy*, *Eliminace – mix týmy* podle tabulky 2b. Výchozí je *Eliminace – jednotlivci*.
- *Finále – jednotlivci*, *Finále – týmy*, *Finále – mix týmy* podle tabulky 2c. Výchozí je *Finále – jednotlivci*.

Při startu Pi se načtou naposledy použité předvolby kvalifikace, eliminace i finále.

Obrazovka Předvolby má sekce **Kvalifikace**, **Eliminace** a **Finále** (vedle sebe, pokud se vejdou, jinak pod sebou), každá se svými kartami a tlačítkem „+ Nová předvolba“.

**Restart uprostřed závodu:** pozice programu (fáze, sada, perioda/řada, předvolba) se ukládá na disk po každé změně. Po restartu se zobrazí dialog „Závod byl přerušen v: Kvalifikace, sada 7, řada CD“. Součástí dialogu je stejný ovladač jako „Upravit pozici“ (šipky ◀ ▶ u fáze a sady, přepínač řady AB | CD), takže rozhodčí může pozici před potvrzením opravit. Tlačítka: **Pokračovat** / **Začít znovu**. Displej do potvrzení ukazuje `---`. Přerušená sada se neobnovuje, obsluha ji spustí znovu (případně jako dostřel).

Délka sady = sekund na šíp × šípů v sadě (např. 30 × 6 = 180 s).

## 3. Přehled obrazovek

```
 ┌───────────────────────────────────────────────────────────┐
 │ Stavová lišta (vždy): [zrcadlo displeje] stav · spojení   │
 ├───────────────────────────────────────────────────────────┤
 │                                                           │
 │                   obsah obrazovky                         │
 │                                                           │
 ├───────────────────────────────────────────────────────────┤
 │ Závod │ Přestávka │ Eliminace │ Finále │ Předvolby │ ⚙     │
 └───────────────────────────────────────────────────────────┘
   (mobil: spodní lišta; tablet/notebook: levý panel)
```

| # | Obrazovka | Účel |
|---|---|---|
| 1 | Předvolby | Seznam uložených závodů; nová / upravit / duplikovat / smazat / **načíst**. |
| 2 | Editor předvolby | Formulář parametrů z kap. 2, se souhrnem (např. „2 řady, 2 + 12 sad, sada 180 s“). |
| 3 | **Závod** (hlavní) | Řízení tréninku a kvalifikace podle načtené předvolby. |
| 4 | Dostřel | Jednorázový odpočet zadaného času, pak návrat do programu na stejné místo. |
| 5 | Přestávka | Zadání a odpočet přestávky. |
| 6 | Eliminace | Sady a rozstřely jednotlivců, týmů a mix týmů (jedna řada). |
| 7 | Finále | Střídavá střelba (jednotlivci, týmy, mix) včetně rozstřelu. |
| 8 | Nastavení / servis | Test bzučáku a displeje, výchozí hodnoty, informace o systému. |

### Obrazovka 1 – Předvolby
- Tři sekce (Kvalifikace, Eliminace, Finále). Každá položka seznamu obsahuje jen **název** a **velmi krátkou charakteristiku**: počet řad · počet sad · šípů v sadě · čas na sadu.
  - Kvalifikace: `1 řada · 3 + 12 sad · 6 šípů · 180 s` (tréninkové + kvalifikační sady).
  - Eliminace: `1 řada · trénink 2 · 3 šípy · 90 s` (počet zápasových sad není pevný).
  - Finále: `1 řada · 3 šípy · 60 s` (čas sady jedné strany).
- Barvy pozadí položek:
  - **načtená** předvolba: světle modrá (#d3e3fa) s modrým okrajem, bez štítku,
  - **vestavěná** předvolba: světle pískově béžová (#efe5cf) s okrovým okrajem a zámkem,
  - **vlastní** předvolba: bílá.
  Načtená barva má přednost; u načtené vestavěné předvolby zůstává zámek.
- Zámek 🔒 má velikost písma názvu, aby byl dobře vidět i na slunci.
- **Nepoužitelná tlačítka se nezobrazují** (místo zašedlých): vestavěná předvolba nemá Upravit ani Smazat, načtená předvolba nemá Načíst ani Smazat. Načtená vestavěná předvolba má tedy jen Duplikovat. Na notebooku mají tlačítka pevné sloupce (Načíst | Upravit | Duplikovat | Smazat), takže stejné tlačítko je u všech položek pod sebou.
- Klepnutím na položku (celá plocha položky) se rozbalí tlačítka **Načíst** (→ program se nastaví na začátek), **Upravit**, **Duplikovat**, **Smazat** (s potvrzením) ve mřížce 2 × 2. Dalším klepnutím se sbalí; rozbalená je vždy nejvýš jedna položka. Pod každou sekcí je **+ Nová předvolba**.
- **Notebook** (šířka od cca 1050 px): víc místa, méně klikání. Sekce jsou pod sebou přes celou šířku; každá položka má vlevo název a **úplný souhrn** (např. `1 řada · trénink 3 + 12 sad · sada 6×30 s = 180 s · přestávka po 6. sadě`, u eliminace a finále i rozstřel) a vpravo **rovnou viditelná tlačítka** Načíst / Upravit / Duplikovat / Smazat v jedné řadě, bez rozbalování. Mobil a tablet mají kompaktní seznam s rozbalováním.
- Vestavěné předvolby (kap. 2) jsou označené zámkem; nelze je smazat, lze je duplikovat.

- **Souhrn předvolby** (poznámka dole na obrazovkách Závod a Eliminace – na Finále se neuvádí, úplný souhrn v seznamu na notebooku a v editoru) obsahuje jen počty a výslednou délku sady, bez výpočtu:
  - kvalifikace: `1 řada · trénink 3 sady · kvalifikace 12 sad · 6 šípů · sada 180 s` (v seznamu a editoru navíc `· přestávka po 6. sadě`),
  - eliminace: `trénink 2 sady · 3 šípy · sada 90 s`,
  - finále: `3 šípy · 20 s na šíp, střídavě` (jednotlivci), `6 šípů · sada 120 s na stranu` (týmy).
  Rozstřel se v souhrnu neuvádí: jednotlivci vždy 1 šíp, družstva tolik šípů, kolik má družstvo členů.
  Kategorie (Jednotlivci / Týmy / Mix týmy) se uvede jen tehdy, když není v názvu předvolby.

### Obrazovka 2 – Editor předvolby
- Velká pole s tlačítky −/+ (ovladatelné prstem), přepínač 1/2 řady.
- Dole živý souhrn a náhled pořadí (např. `T1: AB→CD, T2: CD→AB, Q1: AB→CD …`).
- Uložit / Zrušit.

### Obrazovka 3 – Závod (hlavní ovládání)
```
 ┌──────────────────────────────────────┐
 │  KVALIFIKACE                         │
 │  sada 3 · řada CD                    │
 │                                      │
 │            ┌───────┐                 │
 │            │  C 3  │  ← zrcadlo      │
 │            └───────┘                 │
 │  Další: řada AB, sada 3              │
 │                                      │
 │  ┌────────────────────────────────┐  │
 │  │            START               │  │  ← jedno velké tlačítko
 │  └────────────────────────────────┘  │
 │   [ Pauza ]            [ Ukončit ]   │  ← jen když běží
 │                                      │
 │  ◂ Upravit pozici                    │  ← sbalené: sada ±, řada, fáze
 └──────────────────────────────────────┘
```
- Klid: velké **START** spustí nástup (2 pípnutí, 10 s) a potom sadu (1 pípnutí).
- Tlačítko **Dostřel** (po něm návrat sem).
- Běh: **Pauza/Pokračovat** a **Ukončit** (3 pípnutí).
- **Pauza** se signalizuje **3 pípnutími** (Závod, Eliminace, Finále, dostřel).
  - Pauza **během střelby**: **Pokračovat** = 1 pípnutí, odpočet pokračuje od hodnoty v okamžiku pauzy.
  - Pauza **během nástupu**: **Pokračovat** spustí **celý nástup znovu** od začátku (10 s, 2 pípnutí jako každý začátek nástupu).
- **Ukončení během nástupu** sadu zruší: **3 pípnutí** jako při každém konci sady, pozice se neposouvá a displej ukáže znovu tutéž sadu. START pak spustí stejnou sadu znovu i s celým nástupem (10 s, 2 pípnutí). Platí stejně pro Eliminaci, Finále, rozstřel i dostřel. Po konci periody se program sám posune na další periodu nebo sadu a displej ukáže `řada + číslo`.
- Po sadě, za kterou je v předvolbě přestávka, se zobrazí nabídka „Přestávka?“ → obrazovka 5.
- Po poslední tréninkové sadě přejde program na kvalifikaci, číslování začíná znovu od 1. Po poslední kvalifikační sadě se zobrazí „Kvalifikace dokončena“. Tlačítka jsou v pořadí: **Dostřel**, **Rozstřel**, **Eliminace** / **Finále**, **Další kvalifikace**.
- **Další kvalifikace**: na velkých závodech se střílí několik kvalifikačních kol po sobě s různými závodníky a eliminace se sestavují ze všech kol. Tlačítko (bez potvrzení, je jen ve stavu „Kvalifikace dokončena“) spustí program znovu od začátku podle načtené předvolby kvalifikace: tréninkové sady, pak kvalifikace od sady 1, řada AB. Pokud má další kolo jiné parametry, načte se nejdřív jiná předvolba v Předvolbách.
- **Rozstřel po kvalifikaci** je volitelný (o postup do eliminací při shodném nástřelu na hranici, např. 32 ze 40) a nespouští se automaticky. Pod tlačítkem Dostřel je tlačítko **Rozstřel**, aktivní po poslední kvalifikační sadě. Rozhodčí ho stiskne jen tehdy, když rozstřel potřebuje. Kolo se spustí bez potvrzení: nástup + 1 šíp (čas = sekund na šíp z předvolby kvalifikace), signály jako u sady. Střílí se na 1 řadu, displej je mezi koly prázdný. Kol může být libovolně mnoho, každé se spustí znovu stejným tlačítkem; nadpis ukazuje „Rozstřel na 1 šíp · kolo n“. Během kola Pauza / **Ukončit rozstřel**. Krok zpět v „Upravit pozici“ rozstřel zruší a vrátí se na poslední sadu.
- „Upravit pozici“ je ruční korekce. Je potřeba hned od začátku, protože obsluha se může splést o jedno stisknutí. Stejný ovladač je v dialogu po restartu.
  - **Fáze** ◀ ▶ (Trénink / Kvalifikace)
  - **Sada** ◀ ▶
  - **Řada** [AB | CD] (jen při 2 řadách) – nastavuje se **nezávisle na sadě**. Změna sady řadu nemění. Program z dvojice (sada, řada) sám určí, zda jde o 1. nebo 2. periodu sady, a pokračuje správně dál (např. sada 2 + AB = 2. perioda sady 2, po ní následuje sada 3 AB).
  - Zrcadlo displeje (`A 2`) se mění okamžitě. Panel neobsahuje vysvětlující text.

### Obrazovka 4 – Dostřel
- Zadání času: rychlé volby **po šípech** – 1 šíp, 2 šípy … až počet šípů sady; čas = počet šípů × čas na šíp (např. terčová 30 / 60 / … / 180 s, halová 30 / 60 / 90 s, eliminace týmů 20 / 40 / … / 120 s). Počet šípů i čas na šíp se berou z načtené předvolby a části závodu. Dále pole pro **libovolné číslo** a −/+ po 5 s. Výchozí volba je 1 šíp.
- **Maximum = délka jedné sady v části závodu, odkud byl dostřel vyvolán:**
  - Závod (trénink/kvalifikace): šípů v sadě × sekund na šíp (např. 180 s),
  - Eliminace (trénink i zápasy): délka eliminační sady z předvolby – jednotlivci 3 × sekund na šíp, týmy 120 s, mix 80 s,
- Při prázdném poli nebo čísle mimo 1…maximum je START neaktivní a pod polem je krátké upozornění.
- START → nástup 10 s → odpočet → konec. Displej mezi tím ukazuje `---`.
- Po skončení: **Další dostřel** nebo **Zpět**, tedy na obrazovku, odkud byl dostřel vyvolán (Závod, Eliminace). Pozice programu se dostřelem nemění.
- Dostřel není v hlavní liště, otevírá se tlačítkem z řídicích obrazovek.

### Obrazovka 5 – Přestávka
- Zadání v minutách (nadpis „Délka přestávky (minuty)“): rychlé volby **10 / 15 / 20 / 1h**, pole pro **libovolné číslo** 1–999 (displej má 3 místa) a −/+ po 1 min. Mimo rozsah je START neaktivní.
- Displej: zbývající minuty zaokrouhlené nahoru (14:01 → `15`). Při 2:00 **1 pípnutí** a přechod na sekundy (`120` … `0`), při 1:00 **2 pípnutí**, při 0 **3 pípnutí**. Potom displej ukáže řadu a sadu, která bude následovat.
- Minuty a sekundy se na displeji nerozlišují; střelec je pozná podle toho, jak rychle se číslo mění.
- Za běhu: **+1 min / −1 min**, **Ukončit přestávku**.

### Obrazovka 6 – Eliminace
Řídí se načtenou předvolbou eliminace, stejně jednoduše jako Závod.
```
 ┌──────────────────────────────────────┐
 │  Eliminace – Jednotlivci             │
 │  Zápasy · sada 2                     │
 │  ┌────────────────────────────────┐  │
 │  │         (zrcadlo displeje)     │  │
 │  └────────────────────────────────┘  │
 │  ┌────────────────────────────────┐  │
 │  │            START               │  │
 │  └────────────────────────────────┘  │
 │  [ Rozstřel ]      [ Další kolo ]    │  ← jen ve fázi Zápasy
 │  [            Dostřel            ]   │
 │  ▸ Upravit pozici                    │
 └──────────────────────────────────────┘
```
- Program: nejdřív tréninkové sady z předvolby, pak automaticky **Zápasy**. Počítadlo sad se ukazuje jen v aplikaci, displej je mezi sadami prázdný.
- **START** spustí další sadu programu (délka z předvolby) a posune počítadlo.
- **Rozstřel** spustí rozstřel (délka z předvolby); počítadlo sad se nemění.
- **Další kolo** vynuluje počítadlo sad (nové kolo zápasů).
- **Upravit pozici**: Fáze ◀ ▶ (Trénink / Zápasy), Sada ◀ ▶.
- **Dostřel**: rychlé volby a maximum podle předvolby eliminace (šípů v sadě × sekund na šíp).

### Obrazovka 7 – Finále (střídavá střelba)
Řídí se načtenou předvolbou finále.
```
 ┌──────────────────────────────────────┐
 │  Finále – Týmy                       │
 │  Sada 2                              │
 │  (zrcadlo displeje)                  │
 │                                      │
 │  ┌──────────────┐  ┌──────────────┐  │
 │  │  STRANA 1    │  │  STRANA 2    │  │
 │  │   0:47  ▶    │  │   1:12       │  │  ← zbývající banky
 │  │  šípy 3/6    │  │  šípy 3/6    │  │
 │  └──────────────┘  └──────────────┘  │
 │                                      │
 │  ┌────────────────────────────────┐  │
 │  │          PŘEPNOUT  ⇄           │  │  ← obrovské tlačítko
 │  └────────────────────────────────┘  │
 │  [ Pauza ]   [ Ukončit sadu ]        │
 └──────────────────────────────────────┘
```
- Před sadou: volba **Začíná: Strana 1 | Strana 2** (mění se každou sadu), velké **START**, pod ním **Rozstřel** a **Další zápas** (vynuluje počítadlo sad). Kategorie a časy jsou z předvolby, na obrazovce se nevybírají.
- Během běhu: velké **PŘEPNOUT ⇄**, pod ním **Pauza** a **Ukončit sadu**.
- START → nástup 10 s → banka strany, která začíná. **PŘEPNOUT** uloží zbytek času a pustí soupeře. Po vypršení limitu se přepne automaticky (bez signálu).
- Aplikace sleduje, kolik šípů je odstříleno. PŘEPNOUT po posledním šípu sadu ukončí se 3 pípnutími. Konec se dá vynutit i tlačítkem **Ukončit sadu**.
- Jednotlivci: po přepnutí dostane střelec na další šíp vždy celých 20 s (sekund na šíp z předvolby); zbytek času z předchozího šípu propadá. Karta čekající strany proto ukazuje 0:20 (0:00, když už má všechny šípy vystřelené). U týmů a mixu karta ukazuje zbytek banky.
- Při přepnutí se nepípá. Tlačítko Dostřel na obrazovce není – ve finále se dostřely nedělají.
- Displej ukazuje jen čas aktivní strany; mezi sadami je prázdný.

### Obrazovka 8 – Nastavení / servis
- **Bzučák:** přepínač **🔊 Zapnutý / 🔇 Vypnutý** pro zkoušení doma – neukládá se, po restartu je bzučák zapnutý; dokud je vypnutý, je nahoře na každé obrazovce červená lišta „Bzučák je vypnutý“ s tlačítkem **Zapnout**. Zaškrtávátko **Pípání přehrávat i v tomto zařízení** (volba prohlížeče, pamatuje si ji zařízení). Dále délka tónu a mezera mezi pípnutími v ms (−/+ po 50 ms, rozsah 100–2000 ms), tlačítka 1× / 2× / 3× pro poslech, **Výchozí hodnoty** (tón 600 ms, mezera 400 ms). Změna platí **okamžitě**, uloží se na disk časomíry a načte při startu. Je-li soubor nastavení poškozený, použijí se výchozí hodnoty.
- **Test displeje:** projde všechny znaky.
- **Přístup – PIN:** nový PIN (4–8 číslic) zadaný dvakrát → **Uložit nový PIN**; **Přestat ovládat (jen sledovat)**.
- **Wi-Fi časomíry:** volba **Automaticky** (USB adaptér s anténou, když chybí, vestavěná Wi-Fi) / **Jen vestavěná**; stav: co vysílá, zda je adaptér připojen, případně „přepne po skončení odpočtu“.
- **Systém:** verze, adresa, Wi-Fi, počet připojených (ovládá / sledují).

### Ovládání a sledování (PIN)
- Kdo se připojí, je nejdřív **sledující**: vidí zrcadlo displeje, nadpis s pozicí, stav (Nástup / Střelba / POZASTAVENO) a ve finále karty stran. Ovládací prvky jsou skryté, navigace má jen Závod, Přestávka, Eliminace, Finále (Předvolby a Nastavení ne). Dole je panel **Jen sledování** s tlačítkem **🔓 Ovládat – zadat PIN**.
- V horní liště je stav spojení: zelené **● spojeno**, při výpadku (např. přepnutí Wi-Fi) červené **● spojení přerušeno**; stránka se připojí sama.
- V horní liště je štítek role: **🔒 Sledování** (žlutý; klepnutí otevře zadání PINu) nebo **🔓 Ovládání** (zelený; klepnutí otevře Nastavení).
- **Zadání PINu:** okno s velkou číselnou klávesnicí 3 × 4 (1–9, ⌫, 0, OK), tečky ukazují počet číslic. Správný PIN → zařízení může ovládat. Špatný PIN → „Nesprávný PIN“; po **5 chybách** se zadávání na **30 s** zablokuje. **Zrušit – jen sledovat** okno zavře.
- **Výchozí PIN 5678**, měnitelný v Nastavení. Po změně PINu musí ostatní ovládající zařízení zadat nový PIN; zařízení, které PIN změnilo, ovládá dál.
- Oprávnění si zařízení pamatuje i po obnovení stránky nebo výpadku Wi-Fi (rozhodčí nemusí PIN zadávat znovu uprostřed závodu). Platí do změny PINu nebo do **Přestat ovládat**.
- Ovládat může současně i více zařízení s PINem (např. záložní mobil).
- Kontrola oprávnění je na serveru – povel od sledujícího se nevykoná, ani kdyby ho prohlížeč poslal.
- **Zapomenutý PIN:** obnoví se na výchozí 5678 (postup v technickém návrhu, kap. 8a).

## 4. Ergonomie (notebook a tablet venku)
Rozhodčí má notebook nebo tablet venku na vratkém stolku, na slunci, s lesklým displejem. Proto na širokém displeji (od 760 px):
- velké písmo všude (text 20–24 px, nadpisy 36 px, hlavní tlačítko 44 px),
- velké ovládací prvky (notebook): běžná tlačítka vysoká 76 px, START / PŘEPNOUT 140 px, šipky a −/+ 72 × 72 px, rychlé volby 88 px,
- vysoký kontrast: téměř černý text, tlusté okraje (2,5 px), žádný světle šedý text,
- velké mezery mezi tlačítky, aby se netrefilo vedlejší,
- tablet (760–1050 px): jeden sloupec, zrcadlo displeje přes celou šířku. Na tabletu se ovládá dotykem a každý zbytečný dotyk (posouvání) je riziko chyby, proto jsou prvky **o něco menší než na notebooku**, aby se obrazovky vešly bez posouvání: tlačítka 58 px, START / PŘEPNOUT 96 px, šipky a −/+ 58 × 58 px, rychlé volby 66 px, číslice zrcadla do 220 px. Minimum pro bezpečný zásah prstem: výška 58 px a mezera mezi samostatnými tlačítky aspoň 14 px. Obrazovky jsou díky tomu asi o 20 % kratší (Závod 846 → 683 px, Dostřel 897 → 696 px, editor 1331 → 988 px).
- notebook (od 1050 px): dva sloupce – vlevo zrcadlo displeje (číslice až 320 px), vpravo ovládání.

## 5. Pravidla navigace
- Stavová lišta se zrcadlem displeje je vždy nahoře, aby obsluha na každé obrazovce viděla, co vidí střelci.
- Texty v UI používají jen pojmy rozhodčích: fáze, číslo sady a řada (např. „Kvalifikace · sada 7 · řada CD“). Interní pojem „perioda“ ani celkový počet sad („7 / 12“) se nezobrazují.
- Ovládat lze jen po zadání **PINu**; bez něj je zařízení jen sledující (viz Ovládání a sledování).
- **Když běží odpočet, jsou ostatní záložky zamčené** (zobrazí „Nejdřív ukonči odpočet“). Výjimka: přechod na obrazovku, která odpočet spustila. Zabrání to dvěma odpočtům najednou (v2 to řeší jen varováním v logu).
- Stav programu (pozice v závodě) drží Raspberry Pi, ne prohlížeč. Po obnovení stránky nebo výměně zařízení se pokračuje tam, kde se skončilo.
- **Ovládání průběhu závodu nemá žádná potvrzení** (START, Pauza/Pokračovat, Ukončit sadu, PŘEPNOUT, Ukončit dostřel, Ukončit přestávku, ±1 min, šipky Upravit pozici). Rozhodčí musí reagovat v reálném čase; omyl se opraví přes Upravit pozici.
- Potvrzení mají jen správcovské akce mimo průběh střelby: smazat předvolbu, načíst jinou předvolbu uprostřed závodu, „Začít znovu“ v dialogu po restartu.

## 6. Typický průběh (2 řady, 2 tréninkové + 12 kvalifikačních sad)

| Krok obsluhy | Displej | Zvuk |
|---|---|---|
| Načíst předvolbu | `A 1` | – |
| START | `10`…`0` → `180`…`0` | 2× → 1× → 3× |
| (automaticky) | `C 1` | – |
| START | nástup → sada CD | 2× → 1× → 3× |
| (automaticky, 2. sada začíná CD) | `C 2` | – |
| START | … CD, pak `A 2`, AB … | |
| po T2 → kvalifikace | `A 1` | – |
| … po Q6: nabídka přestávky, 15 min | `15`…`3` → `120`…`0` | 2:00 → 1×, 1:00 → 2×, 0 → 3× |
| (po přestávce) | `A 7` | – |

## 7. Časování signálů
- **Začátek nástupu:** první ze 2 pípnutí začíná současně s odpočtem (displej `10`).
- **Začátek střelby:** 1 pípnutí začíná v okamžiku, kdy displej poprvé ukáže plný čas sady.
- **Konec sady:** 3 pípnutí začínají přesně v okamžiku, kdy se `1` mění na `0`. Ve v2 se po `0` čekala ještě celá sekunda, než se pípnulo; to je potřeba opravit.
- **Přestávka:** pípnutí v okamžiku, kdy se displej mění na `120`, `60` a `0`.
- **Ruční ukončení sady:** 3 pípnutí okamžitě po stisku, i když se sada ukončí (zruší) během nástupu. Každý konec sady, ať je důvod jakýkoli, se signalizuje bzučákem.
- **Délka pípnutí:** tón a mezera se nastavují v Nastavení (výchozí 600 ms / 400 ms → 3 pípnutí trvají 2,6 s).
- **Pauza:** 3 pípnutí okamžitě po stisku. **Pokračovat:** po pauze ve střelbě 1 pípnutí a odpočet od zastavené hodnoty; po pauze během nástupu se nástup spustí celý znovu se 2 pípnutími.

## 7a. Technická poznámka k pípání (z kódu v2)
Ve v2 pípá samostatný proces přes `Process.sleep` (1 s zvuk + 1 s ticho). Odpočet díky tomu neblokuje, ale signály se řadí do fronty: když obsluha zastaví sadu hned po startu, 3 pípnutí přijdou až po doznění předchozích. V gen3 má nový signál přerušit ten, který právě zní, a začátek prvního pípnutí má mít stejný časový okamžik jako začátek odpočtu.

## 8. Rozhodnuté otázky
- Trénink a kvalifikace se na displeji neodlišují.
- Minuty a sekundy přestávky se neodlišují (pozná se podle rychlosti změny).
- Pípání přestávky: 1× / 2× / 3×.
- Displej mezi sadami eliminací a finále: prázdný.
- Při přepnutí ve střídavé střelbě se nepípá.
- Kvalifikace, eliminace i finále mají každá vlastní předvolby; časy lze upravit např. pro paralukostřelce.
- Samostatný ruční režim nebude; Dostřel se volá z řídicích obrazovek a vrací se zpět.
- Parametry předvolby navíc (šípů v sadě, přestávka po sadě, doba nástupu) jsou schválené.

- Po restartu se pokračuje od uložené pozice, po potvrzení obsluhou.
- Halová i terčová kvalifikace mají obvykle 3 tréninkové sady (mohou chybět). Před eliminacemi jsou obvykle 2 tréninkové sady, před finále žádné.
- Rozstřel finále mix týmů trvá 40 s.
- Po kvalifikaci může následovat volitelný rozstřel na 1 šíp (jedno nebo více kol) o postup do eliminací. Nespouští se automaticky; rozhodčí ho spustí tlačítkem Rozstřel pod Dostřelem na obrazovce Závod. Čas na šíp je stejný jako v kvalifikaci.

- Trénink před eliminacemi: stejný jako eliminační sada předvolby (jednotlivci 3 šípy, týmy 6 šípů / 120 s, mix 4 šípy / 80 s), 1 řada, mezi sadami prázdný displej.
- Po restartu může rozhodčí pozici opravit. Sada i řada se nastavují samostatně, aby šlo pokračovat i uprostřed sady (např. sada 2, řada AB).
- Eliminace a finále se střílí na 1 řadu.

- Ovládání průběhu závodu je bez potvrzovacích dialogů.
- Rozstřel týmů a mix týmů ve finále se střílí jako první polovina finálové sady (nejdřív jedno družstvo, pak druhé), ne po jednotlivých šípech.
- PŘEPNOUT po posledním šípu ukončí sadu se 3 pípnutími.
- Drátěné modely: `docs/wireframes.html`.

## 9. Otevřené otázky
Žádné.

## 10. Opravy do Popis zavodu.odt
- Finále mix týmů: „druhé družstvo odstřílí první tři šípy“ → **dva** šípy.
- Finálový rozstřel mix týmů: „1 minuta“ → **40 sekund**.
- Doplnit řady AB/CD a jejich střídání, přestávku, tréninky před eliminacemi.
