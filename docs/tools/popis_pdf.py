#!/usr/bin/env python3
"""Vytvoří PDF z docs/popis_zavodu.md pro rozeslání lidem (spolu s manuálem).

Použití: python3 docs/tools/popis_pdf.py
Výstup:  docs/Archery_Clock_popis_zavodu.pdf
Potřebuje google-chrome a balíček markdown (python3-markdown).

Z dokumentu se vynechají části, které mají smysl jen pro vývojáře (odkazy na návrhové
dokumenty, poznámka o převodu z .odt). Když se jejich text v .md změní, skript skončí
chybou – upravte pak seznam DEV_ONLY.
"""
import datetime, pathlib, re, subprocess, tempfile
import markdown

DOCS = pathlib.Path(__file__).resolve().parent.parent
SRC = DOCS / "popis_zavodu.md"
OUT = DOCS / "Archery_Clock_popis_zavodu.pdf"

# (text v .md, náhrada v PDF)
DEV_ONLY = [
    ("> Převedeno z `Popis zavodu.odt` a doplněno o upřesnění z diskuse (5. 12. 2026).\n"
     "> Návrh obrazovek je v [navrh_UI.md](navrh_UI.md), klikací drátěné modely v [wireframes.html](wireframes.html).\n", ""),
    ("- Ostatní chybové stavy se budou řešit později, až bude jasné, které má smysl řešit.\n", ""),
    ("- Podrobný návrh obrazovek: [navrh_UI.md](navrh_UI.md).\n",
     "- Ovládání časomíry podrobně popisuje uživatelský manuál (Archery_Clock_manual.pdf).\n"),
]

MESICE = ["leden", "únor", "březen", "duben", "květen", "červen", "červenec", "srpen",
          "září", "říjen", "listopad", "prosinec"]

CSS = """
@page { size: A4; margin: 16mm 15mm 18mm 15mm;
  @bottom-center { content: counter(page); font: 9pt "Noto Sans", "DejaVu Sans", sans-serif; color: #666; } }
* { box-sizing: border-box; }
body { font: 10.5pt/1.45 "Noto Sans", "DejaVu Sans", Arial, sans-serif; color: #111; margin: 0; }
h1 { font-size: 22pt; margin: 0 0 1mm; color: #1f5fbf; }
.sub { color: #555; font-size: 10pt; margin: 0 0 6mm; }
h2 { font-size: 14pt; margin: 7mm 0 2mm; color: #1f5fbf; break-after: avoid; }
h3 { font-size: 11.5pt; margin: 5mm 0 1.5mm; color: #1f3f7f; break-after: avoid; }
/* Nadpis s úvodní větou nezůstane na konci stránky bez tabulky nebo seznamu pod ním. */
h3 + p, h4 + p { break-after: avoid; }
h4 { font-size: 10.5pt; margin: 4mm 0 1.5mm; break-after: avoid; }
p { margin: 0 0 2.5mm; }
ul, ol { margin: 0 0 3mm; padding-left: 6mm; }
li { margin-bottom: 1mm; }
li > ul { margin: 1mm 0 0; }
table { border-collapse: collapse; width: 100%; margin: 2mm 0 4mm; font-size: 9.8pt; break-inside: avoid; }
th, td { border: 1px solid #aaa; padding: 1.5mm 2mm; text-align: left; vertical-align: top; }
th { background: #e9eef7; }
/* Znaky na displeji časomíry (v .md jako `A 1`) – vzhled jako v manuálu. */
code { font-family: "DejaVu Sans Mono", monospace; background: #111; color: #ffb000; padding: 0 5px;
  border-radius: 3px; font-weight: 700; white-space: pre; font-size: 9.5pt; }
"""


def main():
    md = SRC.read_text()
    for old, new in DEV_ONLY:
        if md.count(old) != 1:
            raise SystemExit(f"popis_zavodu.md: nenalezen text pro vynechání:\n{old}")
        md = md.replace(old, new)

    # Vnořené seznamy jsou v .md odsazené 2 mezerami, knihovna markdown chce 4.
    md = re.sub(r"(?m)^((?:  )+)(?=[-*] |\d+\. )", lambda m: m.group(1) * 2, md)

    title, _, body = md.partition("\n")
    title = title.lstrip("# ").strip()
    today = datetime.date.today()
    html_body = markdown.markdown(body, extensions=["tables", "sane_lists"])
    html = f"""<!DOCTYPE html>
<html lang="cs"><head><meta charset="utf-8"><title>{title}</title><style>{CSS}</style></head>
<body>
<h1>{title}</h1>
<div class="sub">Průběh lukostřeleckého závodu a požadavky na časomíru · {MESICE[today.month - 1]} {today.year}</div>
{html_body}
</body></html>
"""
    with tempfile.TemporaryDirectory(prefix="popis-") as tmp:
        page = pathlib.Path(tmp) / "popis_zavodu.html"
        page.write_text(html)
        subprocess.run(["google-chrome", "--headless", "--disable-gpu", "--no-pdf-header-footer",
                        "--virtual-time-budget=3000", f"--print-to-pdf={OUT}", f"file://{page}"],
                       check=True, capture_output=True)
    print(OUT)


if __name__ == "__main__":
    main()
