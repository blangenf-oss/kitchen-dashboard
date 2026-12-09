#!/bin/bash
# Starts the browser full screen on the dashboard. Restarts it if it ever closes.
# Started at login by two routes (labwc autostart and desktop autostart); the lock
# makes sure only one copy runs.
exec 9>"/tmp/kitchen-kiosk.lock"
flock -n 9 || exit 0
URL="http://localhost:8080"
BROWSER=$(command -v chromium || command -v chromium-browser)
# Wait up to 2 minutes for the helper; open anyway so problems show on screen.
for i in $(seq 1 60); do curl -s -o /dev/null "$URL" && break; sleep 2; done
# Belt and braces: stop any idle timer that started anyway, and make sure the screen is on.
pkill -x swayidle 2>/dev/null
command -v wlopm >/dev/null && wlopm --on '*' 2>/dev/null
while true; do
  "$BROWSER" --kiosk --noerrdialogs --disable-infobars --disable-session-crashed-bubble \
    --password-store=basic --no-first-run --disable-features=Translate \
    --check-for-update-interval=31536000 "$URL"
  sleep 5
done
