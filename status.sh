#!/bin/bash
# Writes a health report to the SD card (kitchen-status.txt on the boot drive).
# Runs 3 minutes after each start and then every 10 minutes, so the card always has a
# recent one. Written to a temporary file first, so pulling the power never leaves half a report.
OUT=/boot/firmware/kitchen-status.txt
TMP=/boot/firmware/kitchen-status.tmp
T="timeout 10"
{
  echo "=== Kitchen dashboard status $(date) ==="
  echo "--- notes (Wi-Fi, password, speaker)"; tail -n 15 /boot/firmware/kitchen-wifi-log.txt 2>/dev/null
  echo "--- internet";       nmcli -t -f STATE,CONNECTIVITY general 2>&1; ip -4 -br addr show wlan0 2>&1
  $T getent hosts github.com >/dev/null && echo "internet: OK" || echo "internet: NOT reachable"
  echo "--- wifi";           nmcli -f DEVICE,STATE,CONNECTION device 2>&1 | head -4; iw dev wlan0 get power_save 2>&1
  cat /sys/module/brcmfmac/parameters/roamoff /sys/module/brcmfmac/parameters/feature_disable 2>/dev/null | tr '\n' ' '; echo "(roamoff, feature_disable)"
  echo "--- spotify speaker"; systemctl is-active kitchen-spotify 2>&1; ls -la /opt/go-librespot/go-librespot 2>&1
  cat /home/kitchen/.config/go-librespot/try 2>/dev/null | sed 's/^/settings try: /'
  $T curl -s -m 5 -o /dev/null -w 'control port answers: %{http_code}\n' http://localhost:3678/status 2>&1
  $T curl -s -m 5 http://localhost:3678/auth/code 2>&1 | head -c 300; echo
  echo "--- spotify log";    journalctl -b -u kitchen-spotify --no-pager -n 40 2>&1
  echo "--- bluetooth";      systemctl is-active kitchen-bt 2>&1; $T bluetoothctl devices 2>&1
  journalctl -b -u kitchen-bt --no-pager -n 10 2>&1
  echo "--- sound outputs";  $T sudo -u kitchen XDG_RUNTIME_DIR=/run/user/1000 pactl list short sinks 2>&1
  echo "--- remote login";   systemctl is-active ssh 2>&1
  echo "--- helper";         systemctl is-active kitchen-dashboard 2>&1
  journalctl -u kitchen-dashboard -b --no-pager -n 25 2>&1
  echo "--- page check";     $T curl -s -m 5 http://localhost:8080/api/mode 2>&1; echo
  echo "--- browser";        pgrep -a chromium | head -1 || echo "chromium NOT running"
  echo "--- version";        cat /boot/firmware/kitchen-dashboard/VERSION 2>/dev/null || echo "from SD card"
  echo "--- auto update";    tail -n 5 /boot/firmware/kitchen-update-log.txt 2>/dev/null
  echo "--- wifi seen";      $T nmcli -f IN-USE,SSID,CHAN,SIGNAL,SECURITY device wifi list 2>&1 | head -8
  echo "--- start options";  cat /proc/cmdline
  echo "--- wifi retries";   for C in $(nmcli -t -f NAME,TYPE connection show | awk -F: '$2=="802-11-wireless"{print $1}'); do echo "$C retries=$(nmcli -g connection.autoconnect-retries connection show "$C")"; done
  echo "--- wifi join log";  journalctl -b -u wpa_supplicant --no-pager 2>&1 | grep -viE 'CTRL-EVENT-SCAN|BSS' | tail -25
  journalctl -b -u NetworkManager --no-pager 2>&1 | grep -iE 'activation|reason|failed|SAE|secrets|blocked' | tail -25
  echo "--- wifi log";       journalctl -b -u NetworkManager --no-pager -n 15 2>&1
  echo "--- mdns";           systemctl is-active avahi-daemon 2>&1
} > "$TMP" 2>&1
mv -f "$TMP" "$OUT"
sync
