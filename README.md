# Kitchen Dashboard

A free, home-made kitchen dashboard for a Raspberry Pi 5 with a touchscreen. It shows:

- Clock and date (US Mountain Time), plus a second clock for Barnsley, UK
- Current weather and a 5-day forecast (from Open-Meteo, free, no account)
- The next 7 days from one or more Google Calendars
- A photo slideshow from a folder on the Pi
- A black screen overnight (tap it to peek for 2 minutes)
- Touch: swipe the calendar to scroll; pinch it (or tap A− / A+) to make the text bigger or smaller. It goes back to normal after 2 minutes untouched.

Works on portrait (tall) or landscape (wide) screens. The layout switches by itself.

## How it works

- `server.py` is a small helper program. It reads your calendars and photos and serves the page.
- `static/` holds the page itself (`index.html`, `style.css`, `app.js`).
- `config.json` holds your settings. It is **not** saved to GitHub, because your calendar links are private.
- `kiosk.sh` opens the browser full screen when the Pi starts.

## First-time setup on the Pi

1. **Flash a fresh SD card** with Raspberry Pi OS (64-bit, with desktop) using Raspberry Pi Imager. In Imager's settings, set your Wi-Fi, a username, and turn on SSH. Keep your DAKboard SD card as a backup.
2. **Boot the Pi** with the new card, then open a Terminal on it (or SSH in from your computer).
3. **Download the code.** The code is in a private GitHub repo, so the Pi has to sign in to GitHub once. In the Pi's Terminal:
   ```
   sudo apt install -y gh
   gh auth login
   ```
   Answer the questions with: **GitHub.com**, **HTTPS**, **Yes**, **Login with a web browser**. It shows an 8-character code and opens a browser on the Pi; sign in to GitHub and type the code. Then:
   ```
   gh repo clone blangenf-oss/kitchen-dashboard
   cd kitchen-dashboard
   bash setup.sh
   ```
4. **Add your calendar links.** In Google Calendar on a computer: Settings → click the calendar on the left → "Integrate calendar" → copy **"Secret address in iCal format."** Paste it into `config.json`:
   ```
   nano config.json
   ```
   Add one block per calendar. Pick any color. Set `latitude`, `longitude`, and `place_name` for your weather. Save with Ctrl+O, Enter, Ctrl+X.
5. **Add photos** to the `photos` folder (see below).
6. **Turn the picture to portrait** (if it isn't already): click the Raspberry menu → Preferences → **Screen Configuration**. Right-click the screen → **Orientation** → pick the one that looks upright → **Apply**. If touches land in the wrong spot afterward, in the same window open **Touchscreen** and choose your monitor so touch follows the rotation.
7. **Reboot:** `sudo reboot`. The dashboard should fill the screen.

> The secret iCal address lets anyone who has it read that calendar. Treat it like a password.

## Photos

**From a shared album (automatic):** paste the album's share link into `config.json` as `album_link`. Every hour the Pi downloads new photos from the album and removes ones you took out. To add a photo to the board, add it to that album.

- **iCloud:** an iCloud Shared Album shared by link. New albums (iOS 27) look like `https://photos.icloud.com/shared/album/...`; older ones with **Public Website** turned on look like `https://www.icloud.com/sharedalbum/#B0a...`. Both work.
- **Google Photos:** a shared album link (`https://photos.app.goo.gl/...`).

Both use the album's public web page, not an official Apple or Google tool, so either company could break it someday. If that happens, the photos already downloaded keep showing.

**By hand:** you can also drop JPG or PNG files into `kitchen-dashboard/photos/`. Both kinds show together.

## Updating

When the code changes on GitHub, run this on the Pi:
```
cd ~/kitchen-dashboard && ./update.sh
```

## Fixing problems

| Problem | Try |
|---|---|
| Screen shows a desktop, no dashboard | `systemctl status kitchen-dashboard` to see if the helper is running |
| Calendar empty | Check the link in `config.json`; run `journalctl -u kitchen-dashboard -n 20` for errors |
| Need to work on the Pi | SSH in from your computer: `ssh XXX-username-XXX@XXX-pi-name-XXX.local` |
| Want DAKboard back | Power off and swap in the old SD card |
