#!/bin/bash
# Writes a health report to the SD card (kitchen-status.txt on bootfs), 3 minutes after each start.
OUT=/boot/firmware/kitchen-status.txt
{
  echo "=== Kitchen dashboard status $(date) ==="
  echo "--- helper service"; systemctl status kitchen-dashboard --no-pager -l 2>&1 | head -15
  echo "--- helper log";     journalctl -u kitchen-dashboard -b --no-pager -n 40 2>&1
  echo "--- page check";     curl -s -m 5 http://localhost:8080/api/config 2>&1 | head -c 600; echo
  echo "--- browser";        pgrep -a chromium | head -3 || echo "chromium NOT running"
  echo "--- kiosk script";   pgrep -af kiosk.sh || echo "kiosk.sh NOT running"
  echo "--- logins";         loginctl list-sessions --no-pager 2>&1
  echo "--- autologin";      grep -rh "autologin-user\|user-session\|autologin-session" /etc/lightdm/ 2>/dev/null
  echo "--- autostart files"; ls -la /home/kitchen/.config/labwc/ /home/kitchen/.config/autostart/ 2>&1
  echo "--- session types";  ls /usr/share/wayland-sessions/ /usr/share/xsessions/ 2>&1
  echo "--- screen sleep";   (pgrep -a swayidle && echo "WARNING: idle timer running") || echo "no idle timer (screen stays on)"
  grep -H swayidle /home/kitchen/.config/labwc/autostart /etc/xdg/labwc/autostart 2>/dev/null
  echo "--- version";        cat /boot/firmware/kitchen-dashboard/VERSION 2>/dev/null || echo "from SD card (no GitHub update yet)"
  echo "--- auto update";    systemctl list-timers kitchen-update.timer --no-pager 2>&1 | head -3; tail -n 5 /boot/firmware/kitchen-update-log.txt 2>/dev/null
  echo "--- network";        nmcli general 2>&1; nmcli -f DEVICE,TYPE,STATE,CONNECTION device 2>&1
  echo "--- wifi seen";      nmcli -f IN-USE,SSID,CHAN,SIGNAL,SECURITY device wifi list 2>&1 | head -12
  echo "--- radio";          rfkill list 2>&1
  echo "--- addresses";      ip -4 -br addr 2>&1; ip route 2>&1
  echo "--- dns";            grep -v '^#' /etc/resolv.conf 2>&1
  echo "--- reach";          ping -c 2 -W 3 8.8.8.8 2>&1 | tail -2; getent hosts github.com || echo "github.com: name lookup FAILED"
  echo "--- wifi log";       journalctl -b -u NetworkManager --no-pager -n 25 2>&1
  echo "--- spotify";        systemctl status kitchen-spotify kitchen-bt --no-pager 2>&1 | head -20
} > "$OUT" 2>&1
