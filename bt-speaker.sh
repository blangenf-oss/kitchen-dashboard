#!/bin/bash
# Keeps a Bluetooth speaker paired and connected to the Pi (runs as root, kitchen-bt service).
# Set "bluetooth_speaker" in settings to part of the speaker's Bluetooth name, e.g. "JBL Flip".
# First time: put the speaker in pairing mode (usually hold its Bluetooth button until it
# flashes) within a few minutes of the Pi starting. After that it reconnects by itself
# whenever the speaker is switched on.
APP=$(dirname "$0")
NAME=$(cd "$APP" && python3 -c 'import settings; print(settings.load_config()[0].get("bluetooth_speaker") or "")' 2>/dev/null)
[ -n "$NAME" ] || exit 0
rfkill unblock bluetooth 2>/dev/null
bluetoothctl power on >/dev/null 2>&1
find_mac() { bluetoothctl devices | grep -i -- "$NAME" | head -1 | awk '{print $2}'; }
while true; do
  MAC=$(find_mac)
  if [ -z "$MAC" ]; then
    bluetoothctl --timeout 25 scan on >/dev/null 2>&1
    MAC=$(find_mac)
  fi
  if [ -n "$MAC" ]; then
    INFO=$(bluetoothctl info "$MAC")
    echo "$INFO" | grep -q "Paired: yes" || bluetoothctl --timeout 20 pair "$MAC" >/dev/null 2>&1
    echo "$INFO" | grep -q "Trusted: yes" || bluetoothctl trust "$MAC" >/dev/null 2>&1
    echo "$INFO" | grep -q "Connected: yes" || bluetoothctl --timeout 15 connect "$MAC" >/dev/null 2>&1
  fi
  sleep 20
done
