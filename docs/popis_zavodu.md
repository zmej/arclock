# Archery Clock – popis závodu

> Převedeno z `Popis zavodu.odt` a doplněno o upřesnění z diskuse (5. 12. 2026).
> Návrh obrazovek je v [navrh_UI.md](navrh_UI.md), klikací drátěné modely v [wireframes.html](wireframes.html).

## Účel časomíry

Časomíra slouží k řízení střelby během lukostřeleckého závodu v terčové a halové lukostřelbě. Měla by pokrýt všechny potřeby závodu.

Časomíru ovládá **jedna osoba** (ředitel střelby nebo rozhodčí) z webového prohlížeče. Časomíra běží na Raspberry Pi, které řídí displej a bzučák.

## Displej

Displej má tři sedmisegmentové pozice a umí zobrazit znaky `0–9`, `A`, `B`, `C`, `D`, `-` a prázdnou pozici.

| Situace | Na displeji |
|---|---|
| Kvalifikace (i trénink před ní) – před sadou a mezi sadami | Písmeno řady, která bude střílet, a číslo sady: `A 1`, `C 1`, `C10` |
| Nástup a střelba | Zbývající sekundy |
| Přestávka | Zbývající minuty, poslední 2 minuty zbývající sekundy |
| Eliminace (i trénink před nimi) – mezi sadami | Nic (prázdný displej) |
| Finále – během sady | Jen čas právě střílející strany |
| Finále – mezi sadami | Nic (prázdný displej) |
| Dostřel – před a po | `---` |
| Kvalifikace dokončena / po restartu do potvrzení obsluhou | `---` |
| Rozstřel po kvalifikaci – mezi koly | Nic (prázdný displej) |

Trénink a kvalifikace se na displeji neodlišují. Poslední tréninkovou a první soutěžní sadu podle pravidel ústně ohlásí rozhodčí.

## Průběh závodu

- Vždy:
  - Trénink před kvalifikací (obvykle 3 sady, nemusí být vždy)
  - Kvalifikace
  - Případně rozstřel po kvalifikaci (o postup do eliminací)
  - Na velkých závodech několik kvalifikačních kol po sobě s různými závodníky; eliminace se sestavují ze závodníků všech kol. Po skončení kvalifikace lze proto zahájit další kvalifikaci (opět s tréninkem podle předvolby).
- Volitelně některé z následujících částí:
  - Eliminace jednotlivců: trénink před eliminacemi, eliminace, rozstřel
  - Eliminace mix týmů: trénink před eliminacemi, eliminace, rozstřel
  - Eliminace týmů: trénink před eliminacemi, eliminace, rozstřel
  - Finále jednotlivců: finále, rozstřel
  - Finále družstev: finále, rozstřel
  - Finále mix týmů: finále, rozstřel

Před eliminacemi se obvykle střílejí **2 tréninkové sady**. Před finále se trénink nestřílí.

## Sada

Trénink, kvalifikace, eliminace i finále se skládají ze sad.

1. **Nástup:** sada začíná nástupem v délce 10 sekund. Časomíra 2× zapíská a odpočítává 10 sekund.
2. **Střelba:** ihned po nástupu časomíra jednou pískne a začne odpočítávat čistý čas sady. Ten závisí na druhu kola, obecně na stanoveném čase pro vystřelení jednoho šípu a na počtu šípů v sadě.
3. **Konec:** na konci sady zazní trojí písknutí.

Rozhodčí může sadu pozastavit a pokračovat v ní, nebo ji předčasně ukončit (i předčasné ukončení se ohlásí trojím písknutím).

Rozhodčí může sadu ukončit i během nástupu. Ukončení se signalizuje 3 pípnutími jako každý konec sady (konec sady z jakéhokoli důvodu se vždy signalizuje bzučákem). Taková sada se nepočítá: pozice v programu se neposune a po stisknutí START se stejná sada spustí znovu i s celým nástupem.

### Časování zvukových signálů

Zvukové znamení je součástí času:

- Odpočet nástupu začíná současně s prvním ze dvou pípnutí.
- Pípnutí zahajující střelbu zazní v okamžiku, kdy displej poprvé ukáže plný čas sady.
- Tři pípnutí na konci sady začínají přesně v okamžiku, kdy se na displeji `1` mění na `0`.
- **Pauza** (mimořádná událost): **3 pípnutí** a odpočet se zastaví. **Pokračování** po pauze ve střelbě: **1 pípnutí** a odpočet pokračuje od hodnoty, kterou měl při zastavení. Byla-li pauza zmáčknuta **během nástupu**, Pokračovat spustí **celý nástup znovu** (2 pípnutí jako každý začátek nástupu).
- Pípání nesmí odpočet zdržet. Nový signál přeruší ten, který právě zní.

## Řady

Podle počtu účastníků se střílí na **jednu řadu** nebo na **dvě řady** (AB a CD). Kolik řad se použije, nastavuje předvolba závodu.

- Při jedné řadě má každá sada jednu periodu.
- Při dvou řadách má každá sada dvě periody. Řady se střídají:
  - **lichá sada:** začíná řada AB, po ní střílí CD,
  - **sudá sada:** začíná řada CD, po ní střílí AB.
- Střídání platí pro trénink i kvalifikaci až do konce kvalifikace.
- Eliminace a finále se vždy střílejí na **jednu řadu**.

Časomíra přepíná řady a čísla sad **automaticky**. Obsluha v ideálním případě jen spouští a zastavuje sady.

## Kvalifikační kolo

Liší se podle toho, zda jde o závod v terčové, nebo v halové lukostřelbě:

- V kvalifikaci **terčové** lukostřelby se střílí 12 sad po šesti šípech s přestávkou po šesti sadách.
- V kvalifikaci **halové** lukostřelby se střílí 20 sad po třech šípech s přestávkou po deseti sadách.

Standardní čas na jeden šíp je **30 sekund**. Musí být nastavitelný, protože například závody handicapovaných mohou mít jiné limity.

### Rozstřel po kvalifikaci

Do eliminací nemusí postoupit všichni (např. kvalifikaci střílí 40 střelců, postupuje 32). Pokud má na hranici postupu více závodníků stejný nástřel, rozhodne o postupu rozstřel.

- Střílí se **1 šíp**, čas = čas na šíp z kvalifikace (30 s), s nástupem a signály jako u běžné sady.
- Kol může být **jedno nebo více**, dokud se pořadí nerozhodne.
- Střílí se na jednu řadu, displej mezi koly nic neukazuje.
- Rozstřel je volitelný a nespouští se automaticky. Rozhodčí ho podle potřeby spustí tlačítkem Rozstřel (pod tlačítkem Dostřel na obrazovce Závod), které je aktivní po skončení poslední kvalifikační sady.

### Přestávka

Délka přestávky není pevně stanovena. Určí ji ředitel závodu nebo rozhodčí a nastaví ji na časomíře (např. 15 minut).

- Displej ukazuje počet minut do konce přestávky.
- Když zbývají **2 minuty**: **1 pípnutí** a displej začne ukazovat zbývající sekundy.
- Když zbývá **1 minuta**: **2 pípnutí**.
- Když čas doběhne na nulu: **3 pípnutí**.

Minuty a sekundy se na displeji neodlišují. Střelec je rozliší podle toho, jak rychle se číslo mění.

## Dostřel

Rozhodčí může mezi libovolné kvalifikační sady nebo na konec kvalifikace vložit takzvaný dostřel.

Nemůže-li lukostřelec dokončit sadu, například kvůli odraženému šípu, závadě na luku nebo zdravotnímu problému, má právo zbývající šípy dostřílet v dostřelu.

Rozhodčí nastaví na časomíře čas pro dostřel zbývajících šípů. Během tohoto času musí lukostřelec nedokončenou sadu dokončit. Dostřel má stejný průběh jako sada (nástup a střelba).

Po dostřelu může buď pokračovat závod řadou, která měla následovat před dostřelem, nebo může následovat další dostřel. Dostřel pozici v programu závodu nemění.

Dostřel lze vyvolat z řízení kvalifikace a eliminací. Ve finále se dostřely nedělají. Po skončení se obsluha vrátí tam, odkud dostřel vyvolala.

## Eliminace jednotlivců

Eliminační části jsou pro terčovou i halovou lukostřelbu stejné.

- Střílí se na jednu řadu.
- V sadě se střílejí 3 šípy.
- Čas na jeden šíp je stejný jako v kvalifikační sadě.
- Mezi eliminačními sadami může být dostřel kvůli odraženému šípu.

### Trénink před eliminacemi

- Obvykle 2 sady.
- Sada stejná jako eliminační sada dané kategorie: jednotlivci 3 šípy (3 × čas na šíp), týmy 6 šípů / 120 s, mix týmy 4 šípy / 80 s.
- Střílí se na jednu řadu, displej mezi sadami nic neukazuje.

### Rozstřel jednotlivců

Skončí-li eliminace po nejvýše pěti sadách nerozhodně, následuje rozstřel jednotlivců.

- Střílí se jeden šíp.
- Měří se vzdálenost od středu terče.
- Mají-li oba soupeři šíp ve stejné vzdálenosti od středu, střílí se další rozstřel.
- Jako každá sada má rozstřel deset sekund na nástup a poté čas na šíp.
- Čas na šíp je stejný jako v kvalifikační sadě.

## Eliminace týmů

- Skládá se z předem neurčeného počtu sad.
- Střílí se na jednu řadu.
- V sadě se střílí 6 šípů.
- Celkový časový limit na všech šest šípů jsou 2 minuty.
- Dopadne-li eliminační souboj nerozhodně, následuje rozstřel týmů.

### Rozstřel týmů

- Střílí se jedna sada, ve které každý střelec vystřelí jeden šíp.
- Čas na vystřelení všech šípů je jedna minuta.
- Dopadne-li rozstřel nerozhodně, následuje další rozstřel.
- Jako každá sada má rozstřel deset sekund na nástup a poté čas na šípy.

## Eliminace mix týmů

- Skládá se z předem neurčeného počtu sad.
- Střílí se na jednu řadu.
- V sadě se střílejí 4 šípy.
- Celkový časový limit na všechny 4 šípy je 80 sekund.
- Dopadne-li eliminační souboj nerozhodně, následuje rozstřel mix týmů.

### Rozstřel mix týmů

- Střílí se jedna sada, ve které každý střelec vystřelí jeden šíp.
- Čas na vystřelení všech šípů je 40 sekund.
- Dopadne-li rozstřel nerozhodně, následuje další rozstřel.
- Jako každá sada má rozstřel deset sekund na nástup a poté čas na šípy.

## Finále

Finále se střílí **střídavou střelbou** na jednu řadu. Obsluha před každou sadou zvolí, která strana začíná.

Společná pravidla střídavé střelby:

- Displej ukazuje jen čas strany, která právě střílí.
- Přepnutí na soupeře provede obsluha. Při přepnutí se nepípá.
- Když straně vyprší časový limit, časomíra **automaticky přepne na soupeře** (také bez signálu).
- Přepnutí po posledním šípu sadu ukončí a zazní **3 pípnutí**.

### Finále jednotlivců

Finále se skládá z předem neurčeného počtu sad, nejvýše z pěti. Střídavá střelba probíhá takto:

1. Časomíra odpočítá 10 sekund na nástup.
2. Poté začne odpočet 20 sekund a první střelec vystřelí první šíp.
3. Vystřelí-li střelec šíp před uplynutím limitu, obsluha časomíru přepne a začne odpočet 20 sekund pro druhého střelce.
4. Takto se přepíná časomíra a střídají se střelci, dokud oba nevystřelí 3 šípy.

#### Rozstřel finále jednotlivců

Dopadne-li finálový souboj nerozhodně, následuje finálový rozstřel. Probíhá stejně jako finálová sada, ale každý střelec vystřelí jen jeden šíp. Po prvním rozstřelu mohou následovat další, dokud není finále rozhodnuto.

### Finále týmů

Skládá se z předem neurčeného počtu sad, nejvýše z pěti (pro kladkové luky). Každé družstvo musí vystřelit celkem šest šípů v časovém limitu dvě minuty. Dvě soupeřící družstva se v každé sadě střídají takto:

1. Časomíra odpočítá 10 sekund na nástup.
2. Poté začne odpočítávat dvě minuty prvního družstva.
3. Jakmile první družstvo vystřelí první tři šípy, rozhodčí přepne časomíru a ta začne odpočítávat dvě minuty druhého družstva.
4. Jakmile druhé družstvo vystřelí první tři šípy, rozhodčí přepne časomíru a ta pokračuje v odpočtu prvního družstva od času, ve kterém byla přepnuta po jeho prvních třech šípech.
5. Jakmile první družstvo vystřelí zbývající tři šípy, rozhodčí přepne časomíru a ta pokračuje v odpočtu druhého družstva od času, ve kterém byla přepnuta po jeho prvních třech šípech.
6. Jakmile druhé družstvo vystřelí zbývající tři šípy, rozhodčí přepne časomíru a sada skončí (3 pípnutí).

#### Finálový rozstřel týmů

Dopadne-li finálový souboj nerozhodně, následuje rozstřel týmů.

- Střílí se stejně jako **první polovina** finálové sady: nejdřív první družstvo vystřelí 3 šípy, pak druhé družstvo 3 šípy. Družstva se nestřídají po jednotlivých šípech.
- Časový limit každého družstva je 1 minuta.
- Dopadne-li rozstřel nerozhodně, následuje další rozstřel.
- Jako každá sada má rozstřel deset sekund na nástup a poté čas na šípy.

### Finále mix týmů

Skládá se z předem neurčeného počtu sad, nejvýše z pěti (pro kladkové luky). Každé družstvo musí vystřelit celkem čtyři šípy v časovém limitu 80 sekund. Dvě soupeřící družstva se v každé sadě střídají takto:

1. Časomíra odpočítá 10 sekund na nástup.
2. Poté začne odpočítávat 80 sekund prvního družstva.
3. Jakmile první družstvo vystřelí první dva šípy, rozhodčí přepne časomíru a ta začne odpočítávat 80 sekund druhého družstva.
4. Jakmile druhé družstvo vystřelí první dva šípy, rozhodčí přepne časomíru a ta pokračuje v odpočtu prvního družstva od času, ve kterém byla přepnuta po jeho prvních dvou šípech.
5. Jakmile první družstvo vystřelí zbývající dva šípy, rozhodčí přepne časomíru a ta pokračuje v odpočtu druhého družstva od času, ve kterém byla přepnuta po jeho prvních dvou šípech.
6. Jakmile druhé družstvo vystřelí zbývající dva šípy, rozhodčí přepne časomíru a sada skončí (3 pípnutí).

#### Finálový rozstřel mix týmů

Dopadne-li finálový souboj nerozhodně, následuje rozstřel mix týmů.

- Střílí se stejně jako první polovina finálové sady: nejdřív první družstvo vystřelí 2 šípy, pak druhé družstvo 2 šípy.
- Časový limit každého družstva je **40 sekund**.
- Dopadne-li rozstřel nerozhodně, následuje další rozstřel.
- Jako každá sada má rozstřel deset sekund na nástup a poté čas na šípy.

## Přehled časů (výchozí hodnoty)

| Část | Šípů | Čas | Poznámka |
|---|---|---|---|
| Kvalifikace terčová | 6 | 6 × 30 s = 180 s | 12 sad, přestávka po 6. |
| Kvalifikace halová | 3 | 3 × 30 s = 90 s | 20 sad, přestávka po 10. |
| Trénink před kvalifikací | jako kvalifikace | jako kvalifikace | obvykle 3 sady |
| Rozstřel po kvalifikaci | 1 | 1 × čas na šíp (30 s) | jedno nebo více kol |
| Trénink před eliminacemi | jako eliminace | jako eliminační sada | obvykle 2 sady |
| Eliminace jednotlivců | 3 | 3 × čas na šíp | rozstřel 1 šíp, čas na šíp |
| Eliminace týmů | 6 | 120 s | rozstřel 3 šípy, 60 s |
| Eliminace mix týmů | 4 | 80 s | rozstřel 2 šípy, 40 s |
| Finále jednotlivců | 3 + 3 | 20 s na šíp, střídavě | rozstřel 1 + 1 šíp |
| Finále týmů | 6 + 6 | 120 s na družstvo, přepnutí po 3 šípech | rozstřel 3 + 3 šípy, 60 s na družstvo |
| Finále mix týmů | 4 + 4 | 80 s na družstvo, přepnutí po 2 šípech | rozstřel 2 + 2 šípy, 40 s na družstvo |
| Nástup | – | 10 s | před každou sadou |

Všechny časy jsou součástí předvolby a lze je změnit, například pro závody paralukostřelců, kteří mají delší limity.

## Předvolby

Předvolby jsou tří druhů: **kvalifikace**, **eliminace** a **finále**. Každý druh se načítá samostatně.

### Předvolba kvalifikace

Celou kvalifikaci (včetně tréninku) lze naprogramovat a uložit jako předvolbu pod názvem. Předvolba obsahuje:

| Parametr | Výchozí |
|---|---|
| Název | – |
| Počet řad (1 nebo 2) | 1 |
| Sekund na šíp | 30 |
| Šípů v sadě | 6 |
| Tréninkových sad před kvalifikací | 3 |
| Kvalifikačních sad | 12 |
| Nabídnout přestávku po sadě | 6 |
| Doba nástupu | 10 s |

### Předvolba eliminace

| Parametr | Jednotlivci | Týmy | Mix týmy |
|---|---|---|---|
| Název | – | – | – |
| Kategorie | jednotlivci | týmy | mix týmy |
| Sekund na šíp | 30 | 20 | 20 |
| Šípů v sadě | 3 | 6 | 4 |
| Šípů v rozstřelu (pevně dle kategorie, není v předvolbě) | 1 | 3 | 2 |
| Tréninkových sad | 2 | 2 | 2 |
| Doba nástupu | 10 s | 10 s | 10 s |

Délka sady = šípů v sadě × sekund na šíp, délka rozstřelu = šípů v rozstřelu × sekund na šíp; počet šípů v rozstřelu se nenastavuje – jednotlivci vždy 1 šíp, družstva tolik šípů, kolik má družstvo členů (týmy 3, mix 2) (např. týmy 6 × 20 s = 120 s, rozstřel 3 × 20 s = 60 s). Tréninková sada má stejnou délku jako eliminační sada.

### Předvolba finále

| Parametr | Jednotlivci | Týmy | Mix týmy |
|---|---|---|---|
| Název | – | – | – |
| Kategorie | jednotlivci | týmy | mix týmy |
| Sekund na šíp | 20 | 20 | 20 |
| Šípů v sadě (na stranu) | 3 | 6 | 4 |
| Šípů v rozstřelu na stranu (pevně dle kategorie, není v předvolbě) | 1 | 3 | 2 |
| Doba nástupu | 10 s | 10 s | 10 s |

U jednotlivců má každý šíp svůj čas (20 s) a střelci se střídají po šípu. U týmů a mix týmů má každá strana banku času = šípů × sekund na šíp (120 s, 80 s) a přepíná se po polovině šípů. Rozstřel = šípů v rozstřelu × sekund na šíp (60 s, 40 s).

### Vestavěné předvolby a spuštění

- Časomíra obsahuje **vestavěné předvolby** pro standardní průběh závodu: kvalifikace terčová, kvalifikace halová, eliminace jednotlivců, týmů a mix týmů a finále jednotlivců, týmů a mix týmů. Nelze je smazat ani přímo upravit, lze je zkopírovat a upravit kopii.
- **Při prvním spuštění** se nastaví vestavěné předvolby „Kvalifikace – terčová“ (1 řada, 3 tréninkové sady), „Eliminace – jednotlivci“ a „Finále – jednotlivci“.
- **Po každém dalším spuštění** se automaticky nastaví předvolby naposledy použité v kvalifikaci, v eliminacích a ve finále.

## Korekce a restart

- Obsluha může kdykoli mezi sadami **ručně opravit pozici** v programu (fáze trénink/kvalifikace, číslo sady a řada AB/CD, nastavované nezávisle). Díky tomu lze pokračovat i uprostřed sady, např. sada 2, řada AB. V eliminacích lze stejně opravit fázi (trénink/zápasy) a číslo sady. Na závodech se omyly v ovládání prakticky stávají.
- Pozice v závodě se průběžně ukládá. **Po restartu** (např. výpadek proudu) časomíra nabídne pokračování od uložené pozice. Obsluha ji může před potvrzením šipkami opravit, nebo začít znovu. Do potvrzení ukazuje displej `---`.
- Ostatní chybové stavy se budou řešit později, až bude jasné, které má smysl řešit.

## Požadavky na UI

- UI poběží v internetovém prohlížeči na notebooku, tabletu nebo mobilním telefonu. Na všech by mělo být dostatečně ergonomické (velká tlačítka ovladatelná prstem).
- Rozhodčí často pracuje venku: notebook na vratkém stolku, slunce, lesklý displej. Na notebooku a tabletu proto musí UI využít celou plochu displeje, mít **velké ovládací prvky** (snadno zasažitelné myší i na vratkém stole) a **velké, kontrastní písmo** čitelné na slunci.
- Každá stránka pro řízení časomíry (kvalifikace, eliminace, finále, dostřel, přestávka) zobrazuje na obrazovce totéž, co je vidět na displeji časomíry.
- Řídicí stránky kvalifikace a eliminace mají tlačítko pro přechod na dostřel (finále ne, ve finále se dostřely nedělají).
- Tlačítka pro ovládání průběhu závodu (start, pauza, ukončení sady, přepnutí, ukončení dostřelu a přestávky) se **nepotvrzují**. Rozhodčí musí reagovat v reálném čase. Případný omyl se opraví ruční korekcí pozice.
- **Ovládání chráněné PINem:** kdo chce časomíru ovládat, musí zadat PIN. Ostatní připojení mohou průběh jen sledovat. Výchozí PIN je 5678 a lze ho změnit v Nastavení.
- **Délku tónu a mezeru mezi pípnutími** lze nastavit v Nastavení. Nastavení se ukládá na disk časomíry, načítá se při startu a platí hned po uložení. Při poškození souboru platí výchozí hodnoty (tón 600 ms, mezera 400 ms).
- Podrobný návrh obrazovek: [navrh_UI.md](navrh_UI.md).
