#!/bin/bash
# Every 5 minutes (kitchen-wifi-watch.timer): if the Pi can't reach the internet, ask
# NetworkManager to join the saved Wi-Fi again (this also clears its "gave up" state).
# Notes each attempt in kitchen-wifi-log.txt on the SD card.
NOTE=/boot/firmware/kitchen-wifi-log.txt
note() { echo "$(date '+%Y-%m-%d %H:%M') $*" >> "$NOTE"; }
online() { timeout 10 getent hosts github.com >/dev/null || timeout 10 ping -c1 -W3 8.8.8.8 >/dev/null 2>&1; }
online && exit 0
sleep 30; online && exit 0
for C in $(nmcli -t -f NAME,TYPE connection show | awk -F: '$2=="802-11-wireless"{print $1}'); do
  if timeout 60 nmcli connection up "$C" >/dev/null 2>&1; then
    sleep 10; online && { note "No internet; rejoined Wi-Fi '$C'."; exit 0; }
  fi
done
note "No internet; rejoin failed, switching Wi-Fi off and on."
nmcli radio wifi off; sleep 5; nmcli radio wifi on
exit 0
