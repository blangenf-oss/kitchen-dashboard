#!/bin/bash
# Runs as root at every start (before the helper). Copies the dashboard from the SD
# card's boot drive into the Pi's home folder and makes sure the kiosk starts at login.
# To update: put a new kitchen-dashboard folder on the card and restart the Pi.
CARD=/boot/firmware/kitchen-dashboard
U=kitchen
HOME_DIR=/home/$U
APP=$HOME_DIR/kitchen-dashboard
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

# Open the dashboard at login, by both routes the Pi desktop may use.
install -d -o $U -g $U "$HOME_DIR/.config/labwc" "$HOME_DIR/.config/autostart"
grep -qs kiosk.sh "$HOME_DIR/.config/labwc/autostart" || echo "bash $APP/kiosk.sh &" >> "$HOME_DIR/.config/labwc/autostart"
cat > "$HOME_DIR/.config/autostart/kitchen-kiosk.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Kitchen dashboard
Exec=bash $APP/kiosk.sh
X-GNOME-Autostart-enabled=true
DESK
chown -R $U:$U "$HOME_DIR/.config"

# Never blank, sleep or lock the screen. On this desktop the only idle timer is a
# "swayidle" line in an autostart file; remove it wherever it appears, every boot.
for f in "$HOME_DIR/.config/labwc/autostart" /etc/xdg/labwc/autostart /etc/xdg/labwc-greeter/autostart; do
  [ -f "$f" ] && sed -i '/swayidle/d' "$f"
done
# Also stop the text console from blanking (adds consoleblank=0 once).
CMD=/boot/firmware/cmdline.txt
[ -f "$CMD" ] && ! grep -q consoleblank "$CMD" && sed -i '1 s/$/ consoleblank=0/' "$CMD"

# Health report on the SD card 3 minutes after start (once per boot).
systemd-run --on-active=180 --unit=kitchen-status --collect bash "$APP/status.sh" >/dev/null 2>&1 || true
exit 0
