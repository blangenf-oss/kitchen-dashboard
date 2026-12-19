#!/bin/bash
# Runs as root at every start (before the helper). Copies the dashboard from the SD
# card's boot drive into the Pi's home folder and makes sure the kiosk starts at login.
# To update: put a new kitchen-dashboard folder on the card and restart the Pi.
CARD=/boot/firmware/kitchen-dashboard
U=kitchen
HOME_DIR=/home/$U
APP=$HOME_DIR/kitchen-dashboard
NOTE=/boot/firmware/kitchen-wifi-log.txt
note() { echo "$(date '+%Y-%m-%d %H:%M') $*" >> "$NOTE"; }

# ---- Wi-Fi ----
# Make sure Wi-Fi is switched on, and turn off Wi-Fi power saving: on the Pi it makes the
# connection drop and fail to rejoin.
rfkill unblock wifi 2>/dev/null; command -v nmcli >/dev/null && nmcli radio wifi on 2>/dev/null
PS=/etc/NetworkManager/conf.d/kitchen-wifi-powersave.conf
if [ "$(cat $PS 2>/dev/null)" != "$(printf '[connection]\nwifi.powersave = 2')" ]; then
  mkdir -p /etc/NetworkManager/conf.d; printf '[connection]\nwifi.powersave = 2\n' > $PS
  nmcli general reload conf >/dev/null 2>&1
fi
command -v iw >/dev/null && iw dev wlan0 set power_save off 2>/dev/null
# Known Raspberry Pi OS Trixie problem (raspberrypi/linux#7634): on WPA2/WPA3 "transition"
# Wi-Fi (what Xfinity gateways now use) the Pi tries WPA3-SAE, which its Wi-Fi chip can't finish,
# so joins fail on and off. Fix confirmed there: stop the driver offering SAE (feature_disable
# with the SAE_EXT bit, value depends on the kernel) and let the Pi handle roaming (roamoff=1).
# Set on the kernel command line (cmdline.txt); takes effect at the next start.
CMD=/boot/firmware/cmdline.txt
KV=$(uname -r | cut -d. -f1,2)
if [ "$(printf '%s\n6.18\n' "$KV" | sort -V | head -1)" = "6.18" ]; then FD=0x2282000; else FD=0x682000; fi
if [ -f "$CMD" ] && ! grep -q "brcmfmac.feature_disable=$FD" "$CMD"; then
  sed -i -E '1 s/ ?brcmfmac\.(feature_disable|roamoff)=[^ ]*//g; 1 s/$/ brcmfmac.roamoff=1 brcmfmac.feature_disable='"$FD"'/' "$CMD"
  note "Wi-Fi fix set in cmdline.txt (feature_disable=$FD, kernel $KV); active from the next start."
fi
# NetworkManager gives up on a network after 4 failed tries and then waits; with on-and-off
# joins that leaves the Pi offline for long stretches. Keep trying forever (0 = forever).
for C in $(nmcli -t -f NAME,TYPE connection show 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1}'); do
  [ "$(nmcli -g connection.autoconnect-retries connection show "$C" 2>/dev/null)" = "0" ] || \
    { nmcli connection modify "$C" connection.autoconnect-retries 0 >/dev/null 2>&1 && note "Wi-Fi '$C' set to keep retrying."; }
done
# Remove the extra Wi-Fi entries added on 2026-12-19; they competed with the working one.
for C in kitchen-wpa2 kitchen-wifi; do nmcli connection delete "$C" >/dev/null 2>&1 && note "Removed extra Wi-Fi entry $C."; done

# New Wi-Fi (only if the network ever changes): wifi.txt on the card, line 1 = Wi-Fi name,
# line 2 = password. Joins it, remembers it, and deletes the file.
WIFI=/boot/firmware/wifi.txt
if [ -f "$WIFI" ] && command -v nmcli >/dev/null; then
  SSID=$(sed -n 1p "$WIFI" | sed 's/^\xEF\xBB\xBF//' | tr -d '\r'); PASS=$(sed -n 2p "$WIFI" | tr -d '\r')
  if [ -n "$SSID" ] && [ -n "$PASS" ] && ! echo "$SSID$PASS" | grep -q XXX; then
    nmcli connection add type wifi con-name kitchen-wifi ifname wlan0 ssid "$SSID" \
      wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$PASS" connection.autoconnect yes >/dev/null 2>&1
    if nmcli connection up kitchen-wifi >/dev/null 2>&1; then note "Joined Wi-Fi $SSID."; rm -f "$WIFI"
    else note "Could not join Wi-Fi $SSID (check wifi.txt)."; nmcli connection delete kitchen-wifi >/dev/null 2>&1; fi
  fi
fi

# ---- Remote login (SSH, home network only) ----
# ssh.txt on the card, line 1 = new password for user "kitchen". Sets it, turns SSH on,
# deletes the file, and notes the result in kitchen-wifi-log.txt.
SSHF=/boot/firmware/ssh.txt
if [ -f "$SSHF" ]; then
  PW=$(sed -n 1p "$SSHF" | sed 's/^\xEF\xBB\xBF//' | tr -d '\r')
  if [ -n "$PW" ] && ! echo "$PW" | grep -q XXX; then
    if printf '%s:%s\n' "$U" "$PW" | chpasswd; then
      mkdir -p /etc/ssh/sshd_config.d
      printf 'PasswordAuthentication yes\nPermitRootLogin no\n' > /etc/ssh/sshd_config.d/kitchen.conf
      systemctl enable ssh >/dev/null 2>&1; systemctl restart ssh
      note "Password for $U set (${#PW} characters) and remote login turned on. Log in as $U at $(hostname -I | awk '{print $1}')."
      rm -f "$SSHF"
    else
      note "Could not set the password from ssh.txt."
    fi
  fi
fi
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
  for i in $(seq 1 30); do getent hosts github.com >/dev/null && break; sleep 2; done
  bash "$APP/install-spotify.sh" || true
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
ExecStartPre=+/bin/bash $APP/install-spotify.sh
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
  # Let go of the Bluetooth speaker so a phone can use it.
  for M in $(bluetoothctl devices Connected 2>/dev/null | awk '{print $2}'); do bluetoothctl disconnect "$M" >/dev/null 2>&1; done
fi

# Health report on the SD card 3 minutes after start, then every 10 minutes.
# Wi-Fi watchdog every 5 minutes: if the internet is gone, switch Wi-Fi off and on to rejoin.
CHANGED=
unit /etc/systemd/system/kitchen-status.service "[Unit]
Description=Kitchen dashboard health report on the SD card
[Service]
Type=oneshot
ExecStart=/bin/bash $APP/status.sh"
unit /etc/systemd/system/kitchen-status.timer "[Unit]
Description=Kitchen dashboard health report every 10 minutes
[Timer]
OnBootSec=3min
OnUnitActiveSec=10min
[Install]
WantedBy=timers.target"
unit /etc/systemd/system/kitchen-wifi-watch.service "[Unit]
Description=Rejoin Wi-Fi if the internet is gone
[Service]
Type=oneshot
ExecStart=/bin/bash $APP/wifi-watch.sh"
unit /etc/systemd/system/kitchen-wifi-watch.timer "[Unit]
Description=Check Wi-Fi every 5 minutes
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target"
if [ -n "$CHANGED" ]; then
  systemctl daemon-reload
  systemctl enable kitchen-status.timer kitchen-wifi-watch.timer >/dev/null 2>&1
  systemctl start --no-block kitchen-status.timer kitchen-wifi-watch.timer
fi
exit 0
