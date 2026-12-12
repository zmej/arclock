"""Vyfotí všechny obrazovky UI v headless Chromu (CDP) a změří, kolik se posouvají.

Použití: python3 docs/tools/uishots.py <url> <výstupní_adresář> <šířka> <výška> <měřítko>
  šířka × výška = okno v CSS px, měřítko = zvětšení (1 = 100 %, 1.75 = 175 %).
Příklady (vývojový server `mix phx.server`, výchozí PIN 5678):
  python3 docs/tools/uishots.py http://127.0.0.1:4000/ /tmp/ui 1097 530 1.75   # notebook, zvětšení 175 %
  python3 docs/tools/uishots.py http://127.0.0.1:4000/ /tmp/ui 1000 700 1      # tablet
  python3 docs/tools/uishots.py http://127.0.0.1:4000/ /tmp/ui 390 760 2       # telefon
Přihlásí se jako ovládající (PIN z proměnné ARCLOCK_PIN, jinak 5678), zavře
případný dialog „Závod byl přerušen“ a pro každou položku menu uloží <číslo>.png
a vypíše výšku obsahu, viditelnou výšku a posouvání. Potřebuje `google-chrome`.
"""
import base64, json, os, socket, struct, subprocess, sys, time, urllib.request

URL, OUT, W, H, SCALE = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5])
os.makedirs(OUT, exist_ok=True)
PORT = 9333
prof = os.path.join(OUT, ".profile")
chrome = subprocess.Popen(["google-chrome", "--headless=new", "--disable-gpu", f"--remote-debugging-port={PORT}",
                           f"--user-data-dir={prof}", "--hide-scrollbars", "about:blank"],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    for _ in range(50):
        try:
            tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{PORT}/json"))
            page = next(t for t in tabs if t["type"] == "page")
            break
        except Exception:
            time.sleep(0.2)
    ws_url = page["webSocketDebuggerUrl"]
    host, path = ws_url[len("ws://"):].split("/", 1)
    h, p = host.split(":")
    s = socket.create_connection((h, int(p)))
    key = base64.b64encode(os.urandom(16)).decode()
    s.sendall(f"GET /{path} HTTP/1.1\r\nHost: {host}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode())
    buf = b""
    while b"\r\n\r\n" not in buf:
        buf += s.recv(4096)
    buf = buf.split(b"\r\n\r\n", 1)[1]

    def send(obj):
        data = json.dumps(obj).encode(); mask = os.urandom(4); n = len(data)
        if n < 126: hdr = bytes([0x81, 0x80 | n])
        elif n < 65536: hdr = bytes([0x81, 0x80 | 126]) + struct.pack(">H", n)
        else: hdr = bytes([0x81, 0x80 | 127]) + struct.pack(">Q", n)
        s.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

    def recv_exact(n):
        global buf
        while len(buf) < n:
            buf += s.recv(1 << 20)
        out, buf = buf[:n], buf[n:]
        return out

    def recv():
        b1, b2 = recv_exact(2); n = b2 & 0x7F
        if n == 126: n = struct.unpack(">H", recv_exact(2))[0]
        elif n == 127: n = struct.unpack(">Q", recv_exact(8))[0]
        return json.loads(recv_exact(n))

    mid = [0]
    def call(method, **params):
        mid[0] += 1; send({"id": mid[0], "method": method, "params": params})
        while True:
            m = recv()
            if m.get("id") == mid[0]:
                return m.get("result", m)

    def js(expr):
        r = call("Runtime.evaluate", expression=expr, awaitPromise=True, returnByValue=True)
        return r.get("result", {}).get("value")

    call("Emulation.setDeviceMetricsOverride", width=W, height=H, deviceScaleFactor=SCALE, mobile=False)
    call("Page.navigate", url=URL); time.sleep(2.5)
    # ovládání: PIN
    js("document.querySelector('[phx-click=pinopen]')?.click() || [...document.querySelectorAll('button')].find(b=>/PIN/.test(b.textContent))?.click()")
    time.sleep(0.6)
    for k in os.environ.get("ARCLOCK_PIN", "5678"):
        js(f"[...document.querySelectorAll('.pinpad button')].find(b=>b.textContent.trim()=='{k}')?.click()"); time.sleep(0.15)
    js("[...document.querySelectorAll('.pinpad button')].find(b=>b.textContent.trim()=='OK')?.click()"); time.sleep(1)

    js("document.querySelector('[phx-click=rsok]')?.click()"); time.sleep(0.8)
    navs = js("[...document.querySelectorAll('#nav button')].map(b=>b.textContent.trim())") or []
    print("role:", js("document.querySelector('.role')?.textContent.trim()"))
    for i, name in enumerate(navs):
        js(f"document.querySelectorAll('#nav button')[{i}].click()"); time.sleep(0.8)
        m = js("(()=>{const e=document.querySelector('#main');return [e.scrollHeight,e.clientHeight]})()")
        shot = call("Page.captureScreenshot", format="png")
        fn = os.path.join(OUT, f"{i}.png")
        open(fn, "wb").write(base64.b64decode(shot["data"]))
        print(f"{i} {name:<14} obsah {m[0]:5d} px, viditelné {m[1]:4d} px, posouvání {max(0, m[0]-m[1]):4d} px")
finally:
    chrome.terminate()
