"""Připojí se k LiveView časomíry jako prohlížeč a měří mezery mezi zprávami.

Použití (notebook připojený k Wi-Fi ArcheryClock, na časomíře spustit sadu):
    python3 docs/tools/lvprobe.py [délka_s] [ping_s]
    python3 docs/tools/lvprobe.py 200 0.25    # jako prohlížeč (ping každých 250 ms)
Během sady chodí 2 zprávy za sekundu; mezera > 1,5 s se označí <<< ZPOŽDĚNÍ.
Viz docs/firmware.md, kap. 9 (Zamrzání rozhraní přes Wi-Fi).
"""
import base64, json, os, re, socket, struct, sys, time, urllib.request

HOST = "192.168.4.1"
DUR = float(sys.argv[1]) if len(sys.argv) > 1 else 60
KEEP = float(sys.argv[2]) if len(sys.argv) > 2 else 0  # s, ping jako prohlížeč

resp = urllib.request.urlopen(f"http://{HOST}/", timeout=10)
html = resp.read().decode()
cookie = "; ".join(c.split(";")[0] for c in resp.headers.get_all("set-cookie") or [])
csrf = re.search(r'name="csrf-token" content="([^"]+)"', html).group(1)
m = re.search(r'id="(phx-[^"]+)"[^>]*data-phx-session="([^"]+)"[^>]*data-phx-static="([^"]+)"', html)
lv_id, session, static = m.groups()

s = socket.create_connection((HOST, 80), timeout=10)
s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
key = base64.b64encode(os.urandom(16)).decode()
path = f"/live/websocket?_csrf_token={csrf}&vsn=2.0.0"
s.sendall((f"GET {path} HTTP/1.1\r\nHost: {HOST}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
           f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nCookie: {cookie}\r\n\r\n").encode())
buf = b""
while b"\r\n\r\n" not in buf:
    buf += s.recv(4096)
head, buf = buf.split(b"\r\n\r\n", 1)
assert b" 101 " in head.split(b"\r\n")[0], head

def send(obj):
    data = json.dumps(obj).encode()
    mask = os.urandom(4)
    n = len(data)
    hdr = bytes([0x81]) + (bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + struct.pack(">H", n))
    s.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

def try_frame():
    """Celý rámec z bufferu, jinak None (nic nespotřebuje)."""
    global buf
    if len(buf) < 2: return None
    n, off = buf[1] & 0x7F, 2
    if n == 126:
        if len(buf) < 4: return None
        n, off = struct.unpack(">H", buf[2:4])[0], 4
    elif n == 127:
        if len(buf) < 10: return None
        n, off = struct.unpack(">Q", buf[2:10])[0], 10
    if len(buf) < off + n: return None
    op, payload, buf = buf[0] & 0x0F, buf[off:off + n], buf[off + n:]
    return op, payload

def recv_frame():
    global buf
    while (f := try_frame()) is None:
        chunk = s.recv(65536)
        if not chunk: raise EOFError
        buf += chunk
    return f

send(["1", "1", f"lv:{lv_id}", "phx_join",
      {"url": f"http://{HOST}/", "session": session, "static": static,
       "params": {"_csrf_token": csrf, "_mounts": 0}}])

s.settimeout(0.05)
next_keep = time.monotonic()
t0 = last = time.monotonic()
gaps, n, ref = [], 0, 2
next_hb = t0 + 25
while time.monotonic() - t0 < DUR:
    now = time.monotonic()
    if KEEP and now >= next_keep:
        send([None, str(ref), "phoenix", "heartbeat", {}]); ref += 1; next_keep = now + KEEP
    if now >= next_hb:
        send([None, str(ref), "phoenix", "heartbeat", {}]); ref += 1; next_hb = now + 25
    try:
        op, payload = recv_frame()
    except socket.timeout:
        continue
    now = time.monotonic()
    if op != 1:
        continue
    msg = json.loads(payload)
    if KEEP and msg[3] == "phx_reply" and msg[2] == "phoenix":
        continue
    n += 1
    gap = now - last
    last = now
    size = len(payload)
    if n == 1:
        print(f"join odpověď: {msg[3]} {msg[4].get('status') if isinstance(msg[4], dict) else ''} {size} B")
        continue
    gaps.append(gap)
    flag = "  <<< ZPOŽDĚNÍ" if gap > 1.5 else ""
    print(f"{now - t0:7.2f}s  mezera {gap:5.2f}s  {msg[3]:<10} {size:6d} B{flag}")
if gaps:
    print(f"\nzpráv {len(gaps)}, max mezera {max(gaps):.2f}s, mezer >1.5s: {sum(g > 1.5 for g in gaps)}")
