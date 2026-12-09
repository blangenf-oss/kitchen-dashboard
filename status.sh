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
} > "$OUT" 2>&1
