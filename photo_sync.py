#!/usr/bin/env python3
"""Copy the photos from a Google Photos *shared album link* into photos/google/.

Google no longer lets home-made apps read your photo library, but a shared album
link works like a public web page. This reads that page, finds the photo
addresses, and downloads any photos it doesn't already have. Photos removed
from the album are removed here too.

This is unofficial: if Google changes that page, syncing stops, but the photos
already downloaded keep showing. Run by hand to test:  ./venv/bin/python photo_sync.py
"""
import hashlib
import json
import re
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux aarch64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130 Safari/537.36"}
# Photo addresses inside a shared album page look like https://lh3.googleusercontent.com/pw/AP1Gcz...
PHOTO_RE = re.compile(r'"(https://lh3\.googleusercontent\.com/pw/[A-Za-z0-9_\-]{40,})"')


def get(url, timeout=30):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read()


def find_photos(html):
    seen, out = set(), []
    for url in PHOTO_RE.findall(html):
        if url not in seen:
            seen.add(url)
            out.append(url)
    return out


def sync(album_url, dest, max_px=1920):
    dest.mkdir(parents=True, exist_ok=True)
    urls = find_photos(get(album_url).decode("utf-8", "replace"))
    if not urls:
        print("No photos found on the album page. Is the link a shared album link?", flush=True)
        return 0
    wanted = {}
    for url in urls:
        name = hashlib.sha1(url.split("/pw/")[1][:60].encode()).hexdigest()[:16] + ".jpg"
        wanted[name] = url
    new = 0
    for name, url in wanted.items():
        target = dest / name
        if target.exists():
            continue
        try:
            data = get(f"{url}=w{max_px}-h{max_px}")
            if len(data) > 5000:  # skip tiny avatars/icons
                target.write_bytes(data)
                new += 1
        except Exception as exc:
            print(f"Download failed: {exc}", flush=True)
    removed = 0
    for old in dest.glob("*.jpg"):
        if old.name not in wanted:
            old.unlink()
            removed += 1
    print(f"Photo sync: {len(wanted)} in album, {new} new, {removed} removed.", flush=True)
    return len(wanted)


def sync_from_config():
    cfg = json.loads((HERE / "config.json").read_text())
    link = cfg.get("google_album_link", "")
    if not link.startswith("http"):
        return
    dest = (HERE / cfg.get("photos_dir", "photos") / "google").resolve()
    try:
        sync(link, dest)
    except Exception as exc:
        print(f"Photo sync failed (old photos keep showing): {exc}", flush=True)


if __name__ == "__main__":
    sync_from_config()
    sys.exit(0)
