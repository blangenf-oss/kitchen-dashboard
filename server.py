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

HERE = Path(__file__).resolve().parent
CONFIG = json.loads((HERE / "config.json").read_text())
PHOTO_DIR = (HERE / CONFIG.get("photos_dir", "photos")).resolve()
PHOTO_TYPES = {".jpg", ".jpeg", ".png", ".webp", ".gif"}

_cache = {"time": 0, "events": []}


def fetch_events():
    """Download every calendar feed and return events for the next N days."""
    days = CONFIG.get("calendar_days", 7)
    today = dt.date.today()
    end = today + dt.timedelta(days=days)
    events = []
    for cal in CONFIG.get("calendars", []):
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


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(HERE / "static"), **kwargs)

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
        if path == "/api/config":
            keys = ("latitude", "longitude", "units", "place_name",
                    "photo_seconds", "night_start", "night_end", "clocks", "rotate")
            return self.send_json({k: CONFIG.get(k) for k in keys})
        if path == "/api/events":
            return self.send_json(get_events())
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

    def log_message(self, *args):
        pass  # keep the log quiet


def photo_sync_loop():
    hours = CONFIG.get("photo_sync_hours", 1)
    while True:
        photo_sync.sync_from_config()
        time.sleep(hours * 3600)


if __name__ == "__main__":
    threading.Thread(target=photo_sync_loop, daemon=True).start()
    port = CONFIG.get("port", 8080)
    print(f"Dashboard running at http://localhost:{port}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
