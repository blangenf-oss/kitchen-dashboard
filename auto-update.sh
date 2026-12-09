#!/bin/bash
# Runs as root about once an hour (kitchen-update.timer, set up by card-sync.sh).
# If GitHub has a newer version: download it, check it, copy it onto the SD card,
# restart the dashboard, and make sure it comes back. If it doesn't, put the
# previous version back and never try that version again.
# Needs "update_token" (a read-only GitHub access key) in config.json; without it, does nothing.
REPO=blangenf-oss/kitchen-dashboard
BRANCH=main
API=${KD_API:-https://api.github.com}
CARD=${KD_CARD:-/boot/firmware/kitchen-dashboard}
APP=${KD_APP:-/home/kitchen/kitchen-dashboard}
WORK=${KD_WORK:-/var/lib/kitchen-update}
LOG=${KD_LOG:-/boot/firmware/kitchen-update-log.txt}
RESTART=${KD_RESTART:-systemctl restart kitchen-dashboard}
URL=${KD_URL:-http://localhost:8080}
WAIT=${KD_WAIT:-300}

mkdir -p "$WORK" "$APP/state"
exec 8>"$WORK/lock"; flock -n 8 || exit 0
PROBLEM="$APP/state/update-problem.txt"
log() { echo "$(date '+%Y-%m-%d %H:%M') $*" >> "$LOG"; tail -n 200 "$LOG" > "$WORK/log.tmp" && cat "$WORK/log.tmp" > "$LOG"; }
problem() { echo "$1" > "$PROBLEM"; log "PROBLEM: $1"; }
ok() { rm -f "$PROBLEM"; }

TOKEN=$(cd "$APP" && python3 -c 'import settings; print(str(settings.load_config()[0].get("update_token", "")).strip())' 2>/dev/null)
case "$TOKEN" in ""|*XXX*) ok; exit 0;; esac
AUTH=(-H "Authorization: Bearer $TOKEN" -H "X-GitHub-Api-Version: 2022-11-28")

# 1. What is the newest version on GitHub?
CODE=$(curl -s -m 30 -o "$WORK/sha" -w '%{http_code}' "${AUTH[@]}" -H "Accept: application/vnd.github.sha" "$API/repos/$REPO/commits/$BRANCH")
case "$CODE" in
  200) ;;
  401|403|404) problem "Automatic updates have stopped: GitHub refused the access key (it may have expired). Make a new one and put it in config.json."; exit 0;;
  *) log "Could not reach GitHub (code $CODE); will try again next hour."; exit 0;;
esac
NEW=$(tr -dc '0-9a-f' < "$WORK/sha" | head -c 40)
[ ${#NEW} -eq 40 ] || { log "Odd answer from GitHub; skipping."; exit 0; }
OLD=$(cat "$CARD/VERSION" 2>/dev/null)
[ "$NEW" = "$OLD" ] && { ok; exit 0; }
grep -qx "$NEW" "$WORK/bad" 2>/dev/null && exit 0

# 2. Download and check it before touching anything.
log "New version ${NEW:0:7} found (running ${OLD:0:7}); downloading."
rm -rf "$WORK/new" && mkdir -p "$WORK/new"
if ! curl -sfL -m 600 "${AUTH[@]}" "$API/repos/$REPO/tarball/$NEW" -o "$WORK/new.tgz" \
   || ! tar -xzf "$WORK/new.tgz" -C "$WORK/new" --strip-components=1; then
  log "Download failed; will try again next hour."; exit 0
fi
bad() { echo "$NEW" >> "$WORK/bad"; problem "$1"; exit 0; }
[ -f "$WORK/new/server.py" ] && [ -f "$WORK/new/static/index.html" ] || bad "Update ${NEW:0:7} is missing files, so it was skipped."
for f in "$WORK"/new/*.py; do python3 -m py_compile "$f" 2>/dev/null || bad "Update ${NEW:0:7} has an error in $(basename "$f"), so it was skipped."; done
for f in "$WORK"/new/*.sh; do bash -n "$f" 2>/dev/null || bad "Update ${NEW:0:7} has an error in $(basename "$f"), so it was skipped."; done
find "$WORK/new" -name __pycache__ -prune -exec rm -rf {} +

# 3. Keep a copy of the current version, then put the new one on the SD card.
rm -rf "$WORK/prev" && cp -r "$CARD" "$WORK/prev"
SYNC=(rsync -rt --modify-window=1 --delete --exclude config.json --exclude VERSION --exclude card/ --exclude .gitignore)
"${SYNC[@]}" "$WORK/new/" "$CARD/" && echo "$NEW" > "$CARD/VERSION" && sync

# 4. Restart and make sure the new version answers.
started() {
  for i in $(seq 1 $((WAIT / 5))); do
    curl -s -m 5 "$URL/api/version" | grep -q "\"$1\"" && return 0
    sleep 5
  done
  return 1
}
$RESTART 8>&-
if started "$NEW"; then
  ok; log "Updated to ${NEW:0:7}."
else
  "${SYNC[@]}" "$WORK/prev/" "$CARD/"; cp "$WORK/prev/VERSION" "$CARD/VERSION" 2>/dev/null || rm -f "$CARD/VERSION"; sync
  echo "$NEW" >> "$WORK/bad"
  $RESTART 8>&-
  problem "Update ${NEW:0:7} would not start, so the dashboard went back to the previous version."
fi
