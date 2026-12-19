#!/usr/bin/env python3
"""Kitchen dashboard helper.

Serves the dashboard page, the photo list, and calendar events.
Weather is fetched by the page itself, straight from Open-Meteo.
Settings live in config.json next to this file.
"""
import datetime as dt
import json
import random
import threading
import time
import urllib.request
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import quote, unquote, urlparse

import icalendar
import recurring_ical_events

import photo_sync
from icloud_favorites import ICloudFavorites
import settings
from todoist import Todoist

HERE = Path(__file__).resolve().parent
CONFIG, CONFIG_PROBLEM = settings.load_config()
if CONFIG_PROBLEM:
    print(CONFIG_PROBLEM, flush=True)
VERSION = (HERE / "VERSION").read_text().strip() if (HERE / "VERSION").exists() else "card"
PHOTO_DIR = (HERE / CONFIG.get("photos_dir", "photos")).resolve()
PHOTO_TYPES = {".jpg", ".jpeg", ".png", ".webp", ".gif"}

_cache = {"time": 0, "events": []}
_todo = Todoist(CONFIG["todoist_token"]) if str(CONFIG.get("todoist_token", "")).strip() and "XXX" not in CONFIG.get("todoist_token", "") else None


# ---- Kids' daily checklists: kept on the Pi, reset at midnight ----
STATE_DIR = HERE / "state"
KIDS_FILE = STATE_DIR / "kids.json"
_kids_lock = threading.Lock()


def _kids_state():
    today = dt.date.today().isoformat()
    try:
        state = json.loads(KIDS_FILE.read_text())
    except Exception:
        state = {}
    if state.get("date") != today:  # new day: everything starts unchecked
        state = {"date": today, "done": {}}
    return state


def get_kids():
    with _kids_lock:
        state = _kids_state()
    return [{"name": k["name"],
             "tasks": [{"text": t, "done": t in state["done"].get(k["name"], [])} for t in k.get("tasks", [])]}
            for k in CONFIG.get("kids", [])]


def toggle_kid_task(name, task):
    with _kids_lock:
        state = _kids_state()
        done = set(state["done"].get(name, []))
        done ^= {task}
        state["done"][name] = sorted(done)
        STATE_DIR.mkdir(exist_ok=True)
        KIDS_FILE.write_text(json.dumps(state))


def get_lists():
    out = []
    for lst in CONFIG.get("lists", []):
        entry = {"title": lst.get("title", lst.get("project", "")), "items": [], "error": None}
        if not _todo:
            entry["error"] = "Add your Todoist token to config.json"
        else:
            try:
                items = _todo.items(lst.get("project", ""))
                if items is None:
                    entry["error"] = f"No Todoist project named \"{lst.get('project')}\""
                else:
                    entry["items"] = items
            except Exception as exc:
                print(f"Todoist list '{lst.get('project')}' failed: {exc}", flush=True)
                entry["error"] = "Can't reach Todoist right now"
        out.append(entry)
    return out


def fetch_events():
    """Download every calendar feed and return events for the next N days."""
    days = CONFIG.get("calendar_days", 7)
    today = dt.date.today()
    end = today + dt.timedelta(days=days)
    events = []
    for cal in CONFIG.get("calendars", []):
        if not str(cal.get("url", "")).startswith("http"):
            continue
        try:
            with urllib.request.urlopen(cal["url"], timeout=20) as r:
                ical = icalendar.Calendar.from_ical(r.read())
            for ev in recurring_ical_events.of(ical).between(today, end):
                start = ev.get("DTSTART").dt
                finish = ev.get("DTEND").dt if ev.get("DTEND") else start
                all_day = not isinstance(start, dt.datetime)
                if not all_day:
                    start = start.astimezone()  # Pi's local time zone
                    finish = finish.astimezone()
                events.append({
                    "title": str(ev.get("SUMMARY", "(no title)")),
                    "start": start.isoformat(),
                    "end": finish.isoformat(),
                    "all_day": all_day,
                    "color": cal.get("color", "#4f8cff"),
                    "calendar": cal.get("name", ""),
                })
        except Exception as exc:  # one bad feed shouldn't blank the board
            print(f"Calendar '{cal.get('name')}' failed: {exc}", flush=True)
    feed = str(CONFIG.get("google_calendar_feed", "")).strip()
    if feed.startswith("http"):
        try:
            with urllib.request.urlopen(f"{feed}{'&' if '?' in feed else '?'}days={days + 1}", timeout=30) as r:
                for ev in json.loads(r.read()):
                    if not ev.get("all_day"):  # to the Pi's local time
                        for k in ("start", "end"):
                            ev[k] = dt.datetime.fromisoformat(ev[k].replace("Z", "+00:00")).astimezone().isoformat()
                    events.append(ev)
        except Exception as exc:
            print(f"Google calendar feed failed: {exc}", flush=True)
    seen, unique = set(), []
    for ev in events:  # the same event can arrive from two calendars
        key = (ev["title"], ev["start"])
        if key not in seen:
            seen.add(key)
            unique.append(ev)
    events = unique
    events.sort(key=lambda e: (e["start"][:10], not e["all_day"], e["start"]))
    return events


def get_events():
    refresh = CONFIG.get("calendar_refresh_minutes", 10) * 60
    if time.time() - _cache["time"] > refresh:
        _cache["events"] = fetch_events()
        _cache["time"] = time.time()
    return _cache["events"]


def list_photos():
    if not PHOTO_DIR.is_dir():
        return []
    files = [p for p in PHOTO_DIR.rglob("*") if p.suffix.lower() in PHOTO_TYPES]
    names = [quote(str(p.relative_to(PHOTO_DIR))) for p in files]
    random.shuffle(names)
    return names


# ---- Party screen: shown instead of the normal one between party.start and party.end ----
def party_on():
    party = CONFIG.get("party") or {}
    try:
        from zoneinfo import ZoneInfo
        tz = ZoneInfo(party.get("timezone", "America/Denver"))
        now = dt.datetime.now(tz)
        start = dt.datetime.fromisoformat(party["start"]).replace(tzinfo=tz)
        end = dt.datetime.fromisoformat(party["end"]).replace(tzinfo=tz)
        return start <= now < end
    except Exception:
        return False


# ---- Spotify speaker: pass the page's requests to go-librespot on this Pi ----
SPOTIFY = "http://localhost:3678"
SPOTIFY_POSTS = {"/player/playpause", "/player/next", "/player/prev", "/player/volume"}


def spotify(method, path, body=None):
    req = urllib.request.Request(SPOTIFY + path, data=body, method=method,
                                 headers={"Content-Type": "application/json"} if body else {})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            data = r.read()
            return r.status, (json.loads(data) if data else None)
    except Exception:
        return 503, None


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(HERE / "static"), **kwargs)

    def end_headers(self):
        # Never let the browser keep an old copy of the page: always ask the helper.
        if "Cache-Control" not in "".join(h.decode("latin-1") for h in getattr(self, "_headers_buffer", [])):
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def send_json(self, data):
        body = json.dumps(data).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/index.html") and party_on():
            self.path = "/party.html"
            return super().do_GET()
        if path == "/api/mode":
            return self.send_json({"mode": "party" if party_on() else "normal"})
        if path == "/api/spotify/status":
            code, data = spotify("GET", "/status")
            pair = spotify("GET", "/auth/code")[1] if code == 204 else None
            return self.send_json({"speaker": code != 503, "status": data, "pair": pair})
        if path == "/api/config":
            keys = ("latitude", "longitude", "units", "place_name",
                    "photo_seconds", "night_start", "night_end", "clocks", "rotate", "spotify_name")
            return self.send_json({**{k: CONFIG.get(k) for k in keys}, "problem": CONFIG_PROBLEM})
        if path == "/api/version":
            prob = STATE_DIR / "update-problem.txt"
            return self.send_json({"version": VERSION,
                                   "update_problem": prob.read_text().strip() if prob.exists() else ""})
        if path == "/api/events":
            return self.send_json(get_events())
        if path == "/api/icloud":
            return self.send_json(_fav.info() if _fav else {"status": "off"})
        if path == "/api/kids":
            return self.send_json(get_kids())
        if path == "/api/lists":
            return self.send_json(get_lists())
        if path == "/api/photos":
            return self.send_json(list_photos())
        if path.startswith("/photos/"):
            target = (PHOTO_DIR / unquote(path[len("/photos/"):])).resolve()
            if PHOTO_DIR in target.parents and target.is_file():
                data = target.read_bytes()
                self.send_response(200)
                self.send_header("Content-Type", self.guess_type(str(target)))
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return
            return self.send_error(404)
        return super().do_GET()

    def do_POST(self):
        path = urlparse(self.path).path
        if path.startswith("/api/spotify/") and path[len("/api/spotify"):] in SPOTIFY_POSTS:
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length) if length else None
            code, _ = spotify("POST", path[len("/api/spotify"):], body)
            return self.send_json({"ok": code < 300})
        if path in ("/api/icloud/code", "/api/icloud/signin") and _fav:
            length = int(self.headers.get("Content-Length", 0))
            body = json.loads(self.rfile.read(length) or b"{}")
            if path.endswith("signin"):
                threading.Thread(target=_fav.run, kwargs={"user_asked": True}, daemon=True).start()
                return self.send_json({"ok": True})
            return self.send_json({"ok": _fav.submit_code(body.get("code", ""))})
        if path == "/api/kids/toggle":
            length = int(self.headers.get("Content-Length", 0))
            body = json.loads(self.rfile.read(length) or b"{}")
            toggle_kid_task(str(body.get("kid", "")), str(body.get("task", "")))
            return self.send_json({"ok": True})
        if path in ("/api/lists/close", "/api/lists/reopen") and _todo:
            length = int(self.headers.get("Content-Length", 0))
            task_id = str(json.loads(self.rfile.read(length) or b"{}").get("id", ""))
            try:
                (_todo.close if path.endswith("close") else _todo.reopen)(task_id)
                return self.send_json({"ok": True})
            except Exception as exc:
                print(f"Todoist update failed: {exc}", flush=True)
                return self.send_json({"ok": False})
        return self.send_error(404)

    def log_message(self, *args):
        pass  # keep the log quiet


_fav = None
if CONFIG.get("icloud_username") and CONFIG.get("icloud_password") and "XXX" not in CONFIG.get("icloud_username", ""):
    _fav = ICloudFavorites(CONFIG["icloud_username"], CONFIG["icloud_password"],
                           (HERE / CONFIG.get("photos_dir", "photos") / "icloud-favorites").resolve())


def photo_sync_loop():
    hours = CONFIG.get("photo_sync_hours", 1)
    while True:
        if _fav:
            _fav.run()
        photo_sync.sync_from_config()
        time.sleep(hours * 3600)


if __name__ == "__main__":
    threading.Thread(target=photo_sync_loop, daemon=True).start()
    port = CONFIG.get("port", 8080)
    print(f"Dashboard running at http://localhost:{port}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
