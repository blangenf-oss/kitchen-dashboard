#!/bin/bash
# Runs once, as root, the first time the Pi starts (called from the card's user-data).
# Everything it prints is saved to kitchen-setup-log.txt on the SD card's boot drive.
LOG=/boot/firmware/kitchen-setup-log.txt
exec > >(tee -a "$LOG") 2>&1
echo "=== Kitchen dashboard setup started $(date) ==="
U=kitchen
HOME_DIR=/home/$U
APP=$HOME_DIR/kitchen-dashboard
CARD=/boot/firmware/kitchen-dashboard

echo "--> Waiting for the internet"
for i in $(seq 1 90); do curl -s -m 5 -o /dev/null https://pypi.org && break; sleep 5; done

echo "--> Installing what the dashboard needs"
apt-get update || true
apt-get install -y python3-venv rsync curl || true
command -v chromium >/dev/null || command -v chromium-browser >/dev/null || apt-get install -y chromium || true

echo "--> Copying the dashboard from the SD card"
bash "$CARD/card-sync.sh"

echo "--> Starting the dashboard helper at every boot"
cat > /etc/systemd/system/kitchen-dashboard.service <<UNIT
[Unit]
Description=Kitchen dashboard helper
After=network-online.target
Wants=network-online.target

[Service]
User=$U
WorkingDirectory=$APP
ExecStartPre=+/bin/bash $CARD/card-sync.sh
ExecStart=$APP/venv/bin/python $APP/server.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable kitchen-dashboard

echo "--> Opening the dashboard full screen after login"
install -d -o $U -g $U "$HOME_DIR/.config/labwc"
echo "bash $APP/kiosk.sh &" > "$HOME_DIR/.config/labwc/autostart"
chown $U:$U "$HOME_DIR/.config/labwc/autostart"

echo "--> Logging in automatically, no setup wizard, no screen blanking"
raspi-config nonint do_boot_behaviour B4 || true
if [ -f /etc/lightdm/lightdm.conf ]; then
  if grep -q '^autologin-user=' /etc/lightdm/lightdm.conf; then
    sed -i "s/^autologin-user=.*/autologin-user=$U/" /etc/lightdm/lightdm.conf
  else
    sed -i "/^\[Seat:\*\]/a autologin-user=$U" /etc/lightdm/lightdm.conf
  fi
fi
rm -f /etc/xdg/autostart/piwiz.desktop
userdel -r rpi-first-boot-wizard 2>/dev/null || true
raspi-config nonint do_blanking 1 || true
timedatectl set-timezone America/Denver || true

echo "=== Setup finished $(date). Restarting into the dashboard. ==="
sync
(sleep 5; systemctl reboot) &
