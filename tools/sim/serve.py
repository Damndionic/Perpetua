#!/usr/bin/env python3
"""The Perpetua simulator's local server: python3 serve.py [--port 8642] [--addon DIR] [--wow DIR] [--open]

Serves the sim page, the addon's files straight from the repo (so an edit shows on the next reload), a seed
copy of your SavedVariables and SiteData.lua (guild sync's compressed profiles are unpacked, since the sim
has no deflate), and item / spell icons looked up on Wowhead's Forever database and cached on disk.
Listens on 127.0.0.1 only.
"""
import argparse, base64, glob, http.server, json, os, re, socketserver, sys, threading, urllib.request, webbrowser, zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = Path.home()
DEFAULT_ADDON = HERE.parent.parent / "Perpetua"  # this repo's addon folder
DEFAULT_WOW = (Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "World of Warcraft" if os.name == "nt"
               else HOME / "Games/battlenet/drive_c/Program Files (x86)/World of Warcraft")
# Where real SavedVariables may be, newest wins: the live client first, then the old beta and Anniversary.
FLAVORS = ("_forever_", "_classic_beta_", "_anniversary_")
CACHE = HOME / ".cache/perpetua-sim"
UA = "Mozilla/5.0 PerpetuaSim/1.0"


def inflate(data: bytes) -> bytes:
    for wbits in (15, -15, 31):
        try:
            return zlib.decompress(data, wbits)
        except zlib.error:
            pass
    raise ValueError("not deflate data")


def unpack_profiles(text: str) -> str:
    """"PERP1Z:<base64 deflate>" -> "PERP1:<base64 json>" so ns.unpack reads it without C_EncodingUtil."""
    def repl(m):
        try:
            raw = inflate(base64.b64decode(m.group(1)))
            return '"PERP1:' + base64.b64encode(raw).decode() + '"'
        except Exception:
            return m.group(0)
    return re.sub(r'"PERP1Z:([A-Za-z0-9+/=]+)"', repl, text)


def newest(paths):
    paths = [p for p in paths if os.path.isfile(p)]
    return max(paths, key=os.path.getmtime) if paths else None


def fetch(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=10) as r:
        return r.read()


_icon_lock = threading.Lock()


def item_icon(item_id: int):
    """Icon name for a Forever item (Wowhead tooltip JSON), cached."""
    CACHE.mkdir(parents=True, exist_ok=True)
    index = CACHE / "item-icons.json"
    with _icon_lock:
        known = json.loads(index.read_text()) if index.exists() else {}
    key = str(item_id)
    if key in known:
        return known[key]
    name = None
    for url in (f"https://nether.wowhead.com/forever/tooltip/item/{item_id}",
                f"https://nether.wowhead.com/tooltip/item/{item_id}?dataEnv=4"):
        try:
            data = json.loads(fetch(url))
            if data.get("icon"):
                name = data["icon"]
                break
        except Exception:
            continue
    with _icon_lock:
        known = json.loads(index.read_text()) if index.exists() else {}
        known[key] = name
        index.write_text(json.dumps(known))
    return name


def icon_bytes(name: str):
    name = re.sub(r"[^a-z0-9_\-]", "", name.lower())
    if not name:
        return None
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / f"icon-{name}.jpg"
    if path.exists():
        return path.read_bytes() or None
    try:
        data = fetch(f"https://wow.zamimg.com/images/wow/icons/large/{name}.jpg")
    except Exception:
        data = b""
    path.write_bytes(data)
    return data or None


# The game's talent tree art (Interface\\TalentFrame\\<name>-TopLeft and friends) isn't on disk: the sim shows
# Wowhead's copy of each tree's picture (Forever's own, by tree id), cut into the four pieces in the browser (sim.js).
TALENT_BG = {
    "MageFire": 41, "MageFrost": 61, "MageArcane": 81, "WarriorArms": 161, "WarriorProtection": 163, "WarriorFury": 164,
    "RogueCombat": 181, "RogueAssassination": 182, "RogueSubtlety": 183, "PriestDiscipline": 201, "PriestHoly": 202,
    "PriestShadow": 203, "ShamanElementalCombat": 261, "ShamanRestoration": 262, "ShamanEnhancement": 263,
    "DruidFeralCombat": 281, "DruidRestoration": 282, "DruidBalance": 283, "WarlockDestruction": 301, "WarlockCurses": 302,
    "WarlockSummoning": 303, "HunterBeastMastery": 361, "HunterSurvival": 362, "HunterMarksmanship": 363,
    "PaladinCombat": 381, "PaladinHoly": 382, "PaladinProtection": 383,
}


def talent_bg_bytes(name: str):
    tid = TALENT_BG.get(name)
    if not tid:
        return None
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / f"talentbg-{tid}.jpg"
    if path.exists():
        return path.read_bytes() or None
    try:
        data = fetch(f"https://wow.zamimg.com/images/wow/talents/backgrounds/classicplus/{tid}.jpg")
    except Exception:
        data = b""
    path.write_bytes(data)
    return data or None


class Handler(http.server.SimpleHTTPRequestHandler):
    addon: Path = DEFAULT_ADDON
    wow: Path = DEFAULT_WOW

    def log_message(self, fmt, *args):
        pass

    def send_bytes(self, data: bytes, ctype: str, cache=False):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "max-age=86400" if cache else "no-store")
        self.end_headers()
        self.wfile.write(data)

    def not_found(self):
        self.send_response(404)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/favicon.ico":
            self.send_response(204); self.send_header("Content-Length", "0"); self.end_headers()
            return
        if path in ("/", "/index.html"):
            return self.send_bytes((HERE / "index.html").read_bytes(), "text/html; charset=utf-8")
        if path.startswith("/sim/"):
            f = (HERE / path[5:]).resolve()
            if HERE in f.parents and f.is_file():
                ctype = {".js": "text/javascript", ".lua": "text/plain; charset=utf-8", ".wasm": "application/wasm",
                         ".css": "text/css"}.get(f.suffix, "application/octet-stream")
                return self.send_bytes(f.read_bytes(), ctype)
            return self.not_found()
        if path.startswith("/addon/"):
            rel = urllib.request.url2pathname(path[7:])
            f = (self.addon / rel).resolve()
            if (self.addon.resolve() in f.parents) and f.is_file():
                ctype = {".lua": "text/plain; charset=utf-8", ".toc": "text/plain; charset=utf-8", ".ttf": "font/ttf"}.get(f.suffix, "application/octet-stream")
                return self.send_bytes(f.read_bytes(), ctype)
            return self.not_found()
        if path == "/addon-index":
            root = self.addon.resolve()
            files = sorted(p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file())
            return self.send_bytes(json.dumps(files).encode(), "application/json")
        if path == "/seed/account":
            f = newest([p for fl in FLAVORS for p in glob.glob(str(self.wow / fl / "WTF/Account/*/SavedVariables/Perpetua.lua"))])
            text = Path(f).read_text(encoding="utf-8", errors="replace") if f else ""
            return self.send_bytes(unpack_profiles(text).encode(), "text/plain; charset=utf-8")
        if path.startswith("/seed/char/"):
            char = re.sub(r"[^A-Za-z\-]", "", path[11:])
            f = newest([p for fl in FLAVORS for p in glob.glob(str(self.wow / fl / f"WTF/Account/*/*/{char}/SavedVariables/Perpetua.lua"))])
            text = Path(f).read_text(encoding="utf-8", errors="replace") if f else ""
            return self.send_bytes(text.encode(), "text/plain; charset=utf-8")
        if path == "/seed/sitedata":
            f = newest([str(self.wow / fl / "Interface/AddOns/Perpetua/SiteData.lua") for fl in FLAVORS])
            text = Path(f).read_text(encoding="utf-8", errors="replace") if f else ""
            return self.send_bytes(text.encode(), "text/plain; charset=utf-8")
        m = re.match(r"^/icon/item/(\d+)$", path)
        if m:
            name = item_icon(int(m.group(1)))
            data = icon_bytes(name) if name else None
            return self.send_bytes(data, "image/jpeg", cache=True) if data else self.not_found()
        m = re.match(r"^/talentbg/([A-Za-z]+)\.jpg$", path)
        if m:
            data = talent_bg_bytes(m.group(1))
            return self.send_bytes(data, "image/jpeg", cache=True) if data else self.not_found()
        m = re.match(r"^/icon/name/([A-Za-z0-9_\-]+)$", path)
        if m:
            data = icon_bytes(m.group(1))
            return self.send_bytes(data, "image/jpeg", cache=True) if data else self.not_found()
        return self.not_found()


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = os.name != "nt"  # on Windows it would let two sims share the port


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", type=int, default=8642)
    ap.add_argument("--addon", default=str(DEFAULT_ADDON), help="the addon folder (with Perpetua.toc)")
    ap.add_argument("--wow", default=str(DEFAULT_WOW), help="the World of Warcraft folder (seed SavedVariables from its flavors)")
    ap.add_argument("--open", action="store_true", help="open the page in the browser")
    a = ap.parse_args()
    Handler.addon, Handler.wow = Path(a.addon), Path(a.wow)
    if not (Handler.addon / "Perpetua.toc").is_file():
        sys.exit(f"no Perpetua.toc in {Handler.addon}")
    srv = Server(("127.0.0.1", a.port), Handler)
    print(f"Perpetua sim: http://127.0.0.1:{a.port}/  (addon: {Handler.addon})", flush=True)
    if a.open:
        webbrowser.open(f"http://127.0.0.1:{a.port}/")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
