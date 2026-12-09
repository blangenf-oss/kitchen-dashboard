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
- `settings.json` holds everyday settings (place, clocks, kids' tasks, night hours, photo timing). It **is** in GitHub, so changes reach the Pi automatically.
- `config.json` holds the private things: calendar links, tokens, passwords, the album link and the GitHub update key. It is **not** saved to GitHub. Anything in `config.json` wins over the same setting in `settings.json`.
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

## Showing every calendar (invites and shared calendars)

A secret iCal link only covers one calendar. To show everything in the Google Calendar list (own calendars, invitations, and calendars other people share), use the small Google script in `google-calendar-feed.gs`:

1. Signed in as the calendar owner, go to **script.google.com** and click **New project**.
2. Delete what's there, paste in everything from `google-calendar-feed.gs`, and click the **Save** icon.
3. Click **Deploy** → **New deployment** → the gear next to "Select type" → **Web app**.
4. Set **Execute as: Me** and **Who has access: Anyone**. Click **Deploy**.
5. Click **Authorize access**, pick the account, then **Advanced** → **Go to (project name)** → **Allow**. (Google warns because you wrote the script yourself.)
6. Copy the **Web app URL** and paste it into `config.json` as `google_calendar_feed`.

Only calendars ticked in Google Calendar's left-hand list are shown, each in its own color. Declined invites are left out. Anyone with the URL can read the events, so keep it private.

## iCloud Favorites photos

Put the Apple ID email and password in `config.json` as `icloud_username` and `icloud_password`. The Pi downloads the iCloud **Favorites** album every hour using icloudpd. About every two months Apple asks to sign in again: the dashboard shows a box, you tap **Send a code to my iPhone**, and type the 6-digit code on the touchscreen.

- If **Advanced Data Protection** is on for the Apple ID, this won't work unless "Access iCloud Data on the Web" is allowed.
- The password sits in plain text on the SD card.
- Photos you un-favorite stay on the board until the `photos/icloud-favorites` folder on the Pi is cleared.
- Google Photos can't do this: since March 2025 Google only lets outside apps see photos you pick by hand, so the Google Favorites album can't be read automatically.

## Todoist lists

1. In Todoist, make a project named to match `config.json` (`Menu` by default).
2. Get your API token: Todoist → **Settings** → **Integrations** → **Developer** → copy **API token**.
3. Paste it into `config.json` as `todoist_token`.

Add items in the Todoist app on your phone; the board refreshes every minute. Repeating tasks (like "Feed the dog, every day") come back on their own after being checked.

## Automatic updates (remote)

About once an hour the Pi asks GitHub whether there is a newer version. If there is, it downloads it, checks it, copies it onto the SD card, restarts the dashboard and makes sure it comes back. If the new version won't start, the Pi puts the previous version back, shows a note at the bottom of the screen, and never tries that version again. A log is kept on the card in `kitchen-update-log.txt`.

This needs a read-only GitHub access key in `config.json` as `update_token` (fine-grained personal access token, this repository only, permission "Contents: Read-only"). Without it, nothing is downloaded. If the key expires, the screen says so; make a new one and paste it in.

## Changing settings or updating by SD card (fallback)

Everything is read from the `kitchen-dashboard` folder on the SD card each time the Pi starts. To change a setting or install a new version: unplug the Pi, put the card in your computer, edit `config.json` or replace the folder's files (keep your `config.json`), put the card back, and power on.

## Photos

**From a shared album (automatic):** paste one or more album share links into `config.json` under `album_links` (iCloud, Google, or both; delete the line you don't use). Every hour the Pi downloads new photos from the album and removes ones you took out. To add a photo to the board, add it to that album.

- **iCloud:** an iCloud Shared Album shared by link. New albums (iOS 27) look like `https://photos.icloud.com/shared/album/...`; older ones with **Public Website** turned on look like `https://www.icloud.com/sharedalbum/#B0a...`. Both work.
- **Google Photos:** a shared album link (`https://photos.app.goo.gl/...`).

**Favorites:** neither Apple nor Google lets outside apps read your Favorites directly. Select your favorites and add them to the shared album; after that, add new favorites to the album too.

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
