#!/bin/bash
# One-time setup on the Raspberry Pi. Run from inside the kitchen-dashboard folder:
#   bash setup.sh
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

echo "==> Installing Python tools"
sudo apt-get update
sudo apt-get install -y python3-venv curl
python3 -m venv venv
./venv/bin/pip install -r requirements.txt

if [ ! -f config.json ]; then
  cp config.example.json config.json
  echo "==> Created config.json. Edit it with your calendar links: nano $DIR/config.json"
fi

echo "==> Starting the dashboard helper at boot"
sudo tee /etc/systemd/system/kitchen-dashboard.service >/dev/null <<UNIT
[Unit]
Description=Kitchen dashboard helper
After=network-online.target
Wants=network-online.target

[Service]
User=$USER
WorkingDirectory=$DIR
ExecStart=$DIR/venv/bin/python $DIR/server.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now kitchen-dashboard

echo "==> Opening the browser full screen at login"
chmod +x kiosk.sh update.sh
mkdir -p ~/.config/labwc
touch ~/.config/labwc/autostart
grep -q kiosk.sh ~/.config/labwc/autostart || echo "$DIR/kiosk.sh &" >> ~/.config/labwc/autostart

echo "==> Setting the time zone to US Mountain Time"
sudo timedatectl set-timezone America/Denver

echo "==> Keeping the screen from blanking"
sudo raspi-config nonint do_blanking 1 || true

echo "Done. Reboot to start the dashboard: sudo reboot"
