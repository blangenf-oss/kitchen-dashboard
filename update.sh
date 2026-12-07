#!/bin/bash
# Pull the latest dashboard code and restart it.
set -e
cd "$(dirname "$0")"
git pull
./venv/bin/pip install -q -r requirements.txt
sudo systemctl restart kitchen-dashboard
pkill -f -- "--kiosk" || true   # kiosk.sh reopens the browser in a few seconds
echo "Updated."
