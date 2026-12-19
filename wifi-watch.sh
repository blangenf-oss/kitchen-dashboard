#!/bin/bash
# Every 5 minutes (kitchen-wifi-watch.timer): if the Pi can't reach the internet, switch Wi-Fi
# off and on so it rejoins. Notes each attempt in kitchen-wifi-log.txt on the SD card.
NOTE=/boot/firmware/kitchen-wifi-log.txt
online() { timeout 10 getent hosts github.com >/dev/null || timeout 10 ping -c1 -W3 8.8.8.8 >/dev/null 2>&1; }
online && exit 0
sleep 30; online && exit 0
echo "$(date '+%Y-%m-%d %H:%M') No internet; switching Wi-Fi off and on." >> "$NOTE"
nmcli radio wifi off; sleep 5; nmcli radio wifi on; sleep 45
online && echo "$(date '+%Y-%m-%d %H:%M') Back online." >> "$NOTE"
exit 0
