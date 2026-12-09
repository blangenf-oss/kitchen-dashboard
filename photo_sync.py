#!/usr/bin/env python3
"""Copy photos from a shared album link (iCloud or Google Photos) into photos/album/.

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

import icloud_sync
import settings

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


def google_photos(album_url, max_px=1920):
    urls = find_photos(get(album_url).decode("utf-8", "replace"))
    return [(u.split("/pw/")[1][:60], f"{u}=w{max_px}-h{max_px}") for u in urls]


def sync(album_url, dest):
    dest.mkdir(parents=True, exist_ok=True)
    if "icloud.com" in album_url:
        items = icloud_sync.album_photos(album_url)
    else:
        items = google_photos(album_url)
    if not items:
        print("No photos found. Is the link a shared album link?", flush=True)
        return 0
    wanted = {hashlib.sha1(pid.encode()).hexdigest()[:16] + ".jpg": url for pid, url in items}
    new = 0
    for name, url in wanted.items():
        target = dest / name
        if target.exists():
            continue
        try:
            data = get(url)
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
    """Sync every album link in config.json (iCloud and/or Google), each into its own folder."""
    cfg, _ = settings.load_config()
    links = cfg.get("album_links") or []
    if isinstance(links, str):
        links = [links]
    for old_key in ("album_link", "google_album_link"):  # older single-link settings
        if cfg.get(old_key):
            links.append(cfg[old_key])
    links = [l.strip() for l in links if isinstance(l, str) and l.strip().startswith("http")]
    root = (HERE / cfg.get("photos_dir", "photos")).resolve()
    for link in dict.fromkeys(links):
        dest = root / ("album-" + hashlib.sha1(link.encode()).hexdigest()[:8])
        try:
            sync(link, dest)
        except Exception as exc:
            print(f"Photo sync failed for {link[:40]}... (old photos keep showing): {exc}", flush=True)


if __name__ == "__main__":
    sync_from_config()
    sys.exit(0)
