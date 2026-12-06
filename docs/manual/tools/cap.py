#!/usr/bin/env python3
"""Pořídí snímky obrazovek z docs/wireframes.html do docs/manual/img a vytiskne manuál do PDF.

Použití: python3 docs/manual/tools/cap.py [m_zavod_idle ...]   (bez argumentů = všechny snímky)
Potřebuje google-chrome a Pillow."""
import re, subprocess, sys, pathlib, tempfile
from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
SCR = pathlib.Path(tempfile.mkdtemp(prefix="ac3-manual-"))
DOCS = HERE.parent.parent
OUT = DOCS / "manual" / "img"
DPR = 2
DEV = {"m": (390, 760), "t": (820, 1000), "n": (1280, 760)}

SHOTS = {
    "m": ["zavod_idle", "zavod_prep", "zavod_run", "zavod_pause", "zavod_pos", "zavod_break", "zavod_done", "zavod_qso",
          "dostrel", "dostrel_run", "prestavka", "prestavka_run", "elim", "elim_run", "elim_train",
          "fin_idle", "fin_ind_run", "fin_run", "predvolby_closed", "predvolby", "editor_q", "editor_e", "nastaveni", "restart",
          "viewer_run", "viewer_fin", "pin", "pin_err"],
    "t": ["zavod_idle", "zavod_pos", "fin_run", "predvolby_closed", "pin", "viewer_run"],
    "n": ["zavod_run", "elim", "fin_run", "dostrel", "predvolby", "prestavka_run", "viewer_run", "nastaveni"],
}

page = SCR / "cap.html"
html = (DOCS / "wireframes.html").read_text()
page.write_text(html.replace("</body>", f'<script src="file://{HERE}/cap.js"></script></body>'))

only = sys.argv[1:]
for dev, scenes in SHOTS.items():
    w, h = DEV[dev]
    for sc in scenes:
        name = f"{dev}_{sc}"
        if only and name not in only:
            continue
        tmp = SCR / "shot.png"
        res = subprocess.run(
            ["google-chrome", "--headless", "--disable-gpu", "--allow-file-access-from-files", "--hide-scrollbars",
             f"--force-device-scale-factor={DPR}", f"--window-size={w + 4},{2600}", "--enable-logging=stderr", "--v=0",
             f"--screenshot={tmp}", f"file://{page}#dev={dev}&scene={sc}&h={h}"],
            capture_output=True, text=True)
        m = re.search(r"BOUNDS (\d+) (\d+) (\d+) (\d+)", res.stderr)
        if not m:
            print("FAIL", name, res.stderr[-800:]); continue
        x, y, bw, bh = (int(v) * DPR for v in m.groups())
        Image.open(tmp).crop((x, y, x + bw, y + bh)).save(OUT / f"{name}.png", optimize=True)
        print("ok", name, bw // DPR, "x", bh // DPR)

# PDF z manual.html
man = DOCS / "manual"
subprocess.run(["google-chrome", "--headless", "--disable-gpu", "--allow-file-access-from-files", "--no-pdf-header-footer",
                "--virtual-time-budget=5000", f"--print-to-pdf={man / 'Archery_Clock_gen3_manual.pdf'}", f"file://{man / 'manual.html'}"])
