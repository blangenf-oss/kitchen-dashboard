"""Read photos from an iCloud Shared Album link.

Two kinds of link are handled:
  New (iOS 27, "Anyone with the Link"):  https://photos.icloud.com/shared/album/04fp5Gy...
  Old ("Public Website" switch):          https://www.icloud.com/sharedalbum/#B0aGXXXXXXXX
This uses the same behind-the-scenes requests the album's web page uses.
It is not an official Apple tool, so Apple could change it.
"""
import json
import urllib.parse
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


CK = "/database/1/com.apple.photos.cloud/production"
CK_HEADERS = {"User-Agent": "Mozilla/5.0", "Content-Type": "text/plain", "Origin": "https://photos.icloud.com"}


def _ck(url, payload):
    req = urllib.request.Request(url, data=json.dumps(payload).encode(), headers=CK_HEADERS, method="POST")
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


def new_album_photos(link):
    """New-style album (photos.icloud.com/shared/album/<id>). Returns (photo_id, jpeg_url) pairs."""
    guid = link.rstrip("/").split("/shared/album/")[1].split("/")[0].split("?")[0]
    res = _ck(f"https://ckdatabasews.icloud.com{CK}/public/records/resolve?remapEnums=true",
              {"shortGUIDs": [{"value": guid, "shouldFetchRootRecord": True}]})["results"][0]
    access = res["anonymousPublicAccess"]
    base = access["databasePartition"].replace(":443", "")
    url = (f"{base}{CK}/shared/changes/zone?remapEnums=true&publicAccessAuthToken="
           + urllib.parse.quote(access["token"], safe=""))

    records, token = [], None
    while True:  # big albums come back in pages
        zone = {"zoneID": res["zoneID"]}
        if token:
            zone["syncToken"] = token
        z = _ck(url, {"zones": [zone]})["zones"][0]
        records += z.get("records", [])
        token = z.get("syncToken")
        if not z.get("moreComing"):
            break

    masters = {r["recordName"]: r for r in records if r.get("recordType") == "CPLMaster" and not r.get("deleted")}
    out = []
    for a in records:
        f = a.get("fields") or {}
        if a.get("recordType") != "CPLAsset" or a.get("deleted") or f.get("isHidden", {}).get("value"):
            continue
        if f.get("trashReason", {}).get("value"):
            continue
        m = masters.get(f.get("masterRef", {}).get("value", {}).get("recordName"))
        if not m:
            continue
        mf = m["fields"]
        # Prefer Apple's ready-made medium JPEG; fall back to the original if it is already a JPEG.
        res_field = mf.get("resJPEGMedRes") or (mf.get("resOriginalRes") if "jpeg" in mf.get("itemType", {}).get("value", "") else None)
        if not res_field:
            continue
        out.append((m["recordName"], res_field["value"]["downloadURL"].replace("${f}", "photo.jpg")))
    return out


def album_photos(link, max_width=2000):
    """Return a list of (photo_id, image_url) for every photo in the album."""
    if "/shared/album/" in link:
        return new_album_photos(link)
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
