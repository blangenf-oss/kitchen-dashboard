#!/bin/bash
# Copies the dashboard from the SD card's boot drive into the Pi's home folder.
# Runs at every start, so to update: put a new kitchen-dashboard folder on the card.
CARD=/boot/firmware/kitchen-dashboard
U=kitchen
APP=/home/$U/kitchen-dashboard
[ -d "$CARD" ] || exit 0
mkdir -p "$APP"
OLDREQ=$(cat "$APP/requirements.txt" 2>/dev/null)
rsync -a --delete --exclude venv/ --exclude photos/ --exclude state/ --exclude __pycache__/ "$CARD/" "$APP/"
mkdir -p "$APP/photos"
chown -R $U:$U "$APP"
if [ ! -x "$APP/venv/bin/python" ] || [ "$OLDREQ" != "$(cat "$APP/requirements.txt")" ]; then
  sudo -u $U python3 -m venv "$APP/venv"
  sudo -u $U "$APP/venv/bin/pip" install -q -r "$APP/requirements.txt" || true
fi
exit 0
