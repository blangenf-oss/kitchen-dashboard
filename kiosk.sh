#!/bin/bash
# Starts the browser full screen on the dashboard. Restarts it if it ever closes.
URL="http://localhost:8080"
BROWSER=$(command -v chromium || command -v chromium-browser)
until curl -s -o /dev/null "$URL"; do sleep 2; done   # wait for the helper to start
while true; do
  "$BROWSER" --kiosk --noerrdialogs --disable-infobars --disable-session-crashed-bubble \
    --password-store=basic --no-first-run --disable-features=Translate \
    --check-for-update-interval=31536000 "$URL"
  sleep 5
done
