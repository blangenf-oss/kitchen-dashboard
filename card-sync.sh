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
# Clear the browser's saved copies so a new version always shows (the browser starts after this).
rm -rf "$HOME_DIR/.cache/chromium"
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

# Automatic updates from GitHub, about once an hour (does nothing without update_token).
# Written only when changed, so the Pi doesn't reload its service list every boot.
unit() { [ "$(cat "$1" 2>/dev/null)" = "$2" ] || { echo "$2" > "$1"; CHANGED=1; }; }
CHANGED=
mkdir -p /etc/systemd/system/kitchen-dashboard.service.d
unit /etc/systemd/system/kitchen-dashboard.service.d/longer-start.conf "[Service]
TimeoutStartSec=15min"
unit /etc/systemd/system/kitchen-update.service "[Unit]
Description=Kitchen dashboard automatic update
Wants=network-online.target
After=network-online.target
[Service]
Type=oneshot
ExecStart=/bin/bash $APP/auto-update.sh"
unit /etc/systemd/system/kitchen-update.timer "[Unit]
Description=Check GitHub for a new kitchen dashboard about once an hour
[Timer]
OnBootSec=10min
OnUnitActiveSec=1h
RandomizedDelaySec=5min
[Install]
WantedBy=timers.target"
if [ -n "$CHANGED" ]; then
  systemctl daemon-reload
  systemctl enable kitchen-update.timer >/dev/null 2>&1
  systemctl start --no-block kitchen-update.timer
fi

# Spotify speaker ("spotify_speaker": true in settings): install go-librespot once,
# and run it as a service. Turned off again when the setting goes away.
SPOT=$(cd "$APP" && python3 -c 'import settings; print("yes" if settings.load_config()[0].get("spotify_speaker") else "no")' 2>/dev/null)
if [ "$SPOT" = yes ]; then
  if [ ! -x /opt/go-librespot/go-librespot ]; then
    mkdir -p /opt/go-librespot
    curl -sfL -m 300 https://github.com/devgianlu/go-librespot/releases/latest/download/go-librespot_linux_arm64.tar.gz \
      | tar -xz -C /opt/go-librespot go-librespot || rm -f /opt/go-librespot/go-librespot
  fi
  UID_K=$(id -u $U)
  loginctl enable-linger $U 2>/dev/null
  CHANGED=
  unit /etc/systemd/system/kitchen-spotify.service "[Unit]
Description=Kitchen Spotify speaker
Wants=network-online.target
After=network-online.target
[Service]
User=$U
Environment=XDG_RUNTIME_DIR=/run/user/$UID_K
Environment=HOME=$HOME_DIR
ExecStart=/bin/bash $APP/spotify.sh
Restart=always
RestartSec=10
[Install]
WantedBy=multi-user.target"
  unit /etc/systemd/system/kitchen-bt.service "[Unit]
Description=Kitchen Bluetooth speaker
After=bluetooth.service
[Service]
ExecStart=/bin/bash $APP/bt-speaker.sh
Restart=on-failure
RestartSec=30
[Install]
WantedBy=multi-user.target"
  [ -n "$CHANGED" ] && systemctl daemon-reload
  command -v pactl >/dev/null || apt-get install -y -q pulseaudio-utils >/dev/null 2>&1
  systemctl enable kitchen-bt.service >/dev/null 2>&1
  systemctl restart --no-block kitchen-bt.service
  systemctl enable kitchen-spotify.service >/dev/null 2>&1
  systemctl start --no-block kitchen-spotify.service   # already running: music carries on
elif [ -f /etc/systemd/system/kitchen-spotify.service ]; then
  systemctl disable --now kitchen-spotify.service kitchen-bt.service >/dev/null 2>&1
fi

# Health report on the SD card 3 minutes after start (once per boot).
systemd-run --on-active=180 --unit=kitchen-status --collect bash "$APP/status.sh" >/dev/null 2>&1 || true
exit 0
