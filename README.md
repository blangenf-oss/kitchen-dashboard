# Kitchen Dashboard

A free, home-made kitchen dashboard for a Raspberry Pi 5 with a touchscreen. It shows:

- Clock and date (US Mountain Time), plus a second clock for Barnsley, UK
- Current weather and a 5-day forecast (from Open-Meteo, free, no account)
- The next 7 days from one or more Google Calendars
- A photo slideshow from a folder on the Pi
- A black screen overnight (tap it to peek for 2 minutes)
- A tap-to-check list from Todoist (this week's menu). Tapping an item completes it in Todoist; tap again within 5 minutes to undo.
- Daily checklists for Lizzie and Chloe (Chore, Enrichment, Homework). Kept on the Pi, not in Todoist; tap to check or uncheck; everything resets at midnight. Change names or tasks under `kids` in `config.json`.
- Touch: swipe the calendar to scroll; pinch it (or tap A− / A+) to make the text bigger or smaller. It goes back to normal after 2 minutes untouched.

Works on portrait (tall) or landscape (wide) screens. The layout switches by itself.

## How it works

- `server.py` is a small helper program. It reads your calendars and photos and serves the page.
- `static/` holds the page itself (`index.html`, `style.css`, `app.js`).
- `config.json` holds your settings. It is **not** saved to GitHub, because your calendar links are private.
- `kiosk.sh` opens the browser full screen when the Pi starts.
- `firstboot.sh` and `card-sync.sh` set up the Pi from the SD card with no typing.
- `setup.sh` / `update.sh` are the older by-hand route (git clone on the Pi).

## First-time setup (no keyboard or typing on the Pi)

You need: a blank microSD card (16 GB+), a computer, and the "card kit" zip (it holds `user-data` and a `kitchen-dashboard` folder with your `config.json`).

1. Install and open **Raspberry Pi Imager** (raspberrypi.com/software).
2. **Device:** Raspberry Pi 5. **OS:** Raspberry Pi OS (64-bit). **Storage:** your SD card.
3. When it offers **customisation**, fill in:
   - Hostname: `kitchen`
   - Username `kitchen`, any password (the card kit sets its own anyway)
   - **Wi-Fi name and password**, Wi-Fi country **US**
   - Time zone America/Denver
   Then write the card.
4. When it finishes, unplug and replug the card. A drive called **bootfs** appears.
5. Copy onto **bootfs**: the kit's `user-data` file (say **Replace** when asked) and the whole `kitchen-dashboard` folder.
6. Open `kitchen-dashboard/config.json` on the card with Notepad (Windows) or TextEdit (Mac) and paste your calendar's secret iCal link where it says XXX. Save.
7. Eject the card, put it in the Pi, power on. **Wait about 10 to 15 minutes.** The Pi installs everything, restarts once, and opens the dashboard.

If the picture is sideways or upside down, **tap the top-left corner 3 times quickly** to turn it. Repeat until it's right; it remembers.

If it doesn't come up, put the card back in your computer and open `kitchen-setup-log.txt` on bootfs. It shows what went wrong.

The Pi's login is user `kitchen`, password `kitchen` (only usable with a keyboard; remote login is off).

## Todoist lists

1. In Todoist, make a project named to match `config.json` (`Menu` by default).
2. Get your API token: Todoist → **Settings** → **Integrations** → **Developer** → copy **API token**.
3. Paste it into `config.json` as `todoist_token`.

Add items in the Todoist app on your phone; the board refreshes every minute. Repeating tasks (like "Feed the dog, every day") come back on their own after being checked.

## Changing settings or updating

Everything is read from the `kitchen-dashboard` folder on the SD card each time the Pi starts. To change a setting or install a new version: unplug the Pi, put the card in your computer, edit `config.json` or replace the folder's files (keep your `config.json`), put the card back, and power on.

## Photos

**From a shared album (automatic):** paste the album's share link into `config.json` as `album_link`. Every hour the Pi downloads new photos from the album and removes ones you took out. To add a photo to the board, add it to that album.

- **iCloud:** an iCloud Shared Album shared by link. New albums (iOS 27) look like `https://photos.icloud.com/shared/album/...`; older ones with **Public Website** turned on look like `https://www.icloud.com/sharedalbum/#B0a...`. Both work.
- **Google Photos:** a shared album link (`https://photos.app.goo.gl/...`).

Both use the album's public web page, not an official Apple or Google tool, so either company could break it someday. If that happens, the photos already downloaded keep showing.

**By hand:** you can also drop JPG or PNG files into `kitchen-dashboard/photos/`. Both kinds show together.

## Fixing problems

| Problem | Try |
|---|---|
| Screen shows a desktop, no dashboard | `systemctl status kitchen-dashboard` to see if the helper is running |
| Calendar empty | Check the link in `config.json`; run `journalctl -u kitchen-dashboard -n 20` for errors |
| Screen sideways | Tap the top-left corner 3 times quickly |
| Need to see what happened at setup | Open `kitchen-setup-log.txt` on the SD card's bootfs drive |
| Want DAKboard back | Power off and swap in the old SD card |
