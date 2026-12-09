"""Read photos from an iCloud Shared Album that has "Public Website" turned on.

Link looks like https://www.icloud.com/sharedalbum/#B0aGXXXXXXXX
This uses the same behind-the-scenes requests the public album web page uses.
It is not an official Apple tool, so Apple could change it.
"""
import json
import urllib.request

UA = {"User-Agent": "Mozilla/5.0", "Content-Type": "text/plain", "Origin": "https://www.icloud.com"}


def _post(host, token, endpoint, payload):
    req = urllib.request.Request(f"https://{host}/{token}/sharedstreams/{endpoint}",
                                 data=json.dumps(payload).encode(), headers=UA, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        if e.code == 330:  # "ask a different server" answer
            return 330, json.loads(e.read() or b"{}")
        raise


def album_photos(link, max_width=2000):
    """Return a list of (photo_id, image_url) for every photo in the album."""
    token = link.split("#", 1)[1].split("?")[0].strip("/ ")
    host = "p23-sharedstreams.icloud.com"
    status, stream = _post(host, token, "webstream", {"streamCtag": None})
    if status == 330:
        host = stream["X-Apple-MMe-Host"]
        status, stream = _post(host, token, "webstream", {"streamCtag": None})

    picks, guids = {}, []
    for p in stream.get("photos", []):
        if p.get("mediaAssetType") == "video":
            continue
        ders = [d for d in p.get("derivatives", {}).values() if d.get("checksum")]
        if not ders:
            continue
        fits = [d for d in ders if int(d.get("width", 0)) <= max_width]
        best = max(fits or ders, key=lambda d: int(d.get("width", 0)))
        picks[p["photoGuid"]] = best["checksum"]
        guids.append(p["photoGuid"])

    urls = {}
    for i in range(0, len(guids), 25):  # ask for addresses in small batches
        _, res = _post(host, token, "webasseturls", {"photoGuids": guids[i:i + 25]})
        for checksum, item in res.get("items", {}).items():
            urls[checksum] = f"https://{item['url_location']}{item['url_path']}"
    return [(g, urls[c]) for g, c in picks.items() if c in urls]
