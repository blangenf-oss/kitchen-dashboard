"""Download the iCloud Photos "Favorites" album with icloudpd.

Apple has no public photo API, so this signs in to iCloud with the Apple ID
(like icloud.com does). Apple asks for a 6-digit code about every two months;
when it does, the dashboard shows a number pad so the code can be typed on the
touchscreen. The Apple ID must have "Access iCloud Data on the Web" allowed.
Photos you un-favorite are not removed from the board (yet).
"""
import os
import select
import subprocess
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
BIN = HERE / "venv" / "bin" / "icloudpd"


class ICloudFavorites:
    def __init__(self, username, password, dest):
        self.username, self.password, self.dest = username, password, Path(dest)
        self.status = "idle"          # idle | syncing | needs_signin | needs_code | ok | error
        self.message = ""
        self._code = None
        self._got_code = threading.Event()
        self._lock = threading.Lock()

    def info(self):
        return {"status": self.status, "message": self.message}

    def submit_code(self, code):
        code = "".join(c for c in str(code) if c.isdigit())
        if self.status == "needs_code" and len(code) == 6:
            self._code = code
            self._got_code.set()
            return True
        return False

    def run(self, user_asked=False):
        """One sync. Doesn't nag Apple for codes unless someone tapped 'sign in'."""
        if self.status == "needs_signin" and not user_asked:
            return
        if not self._lock.acquire(blocking=False):
            return
        try:
            self._run()
        finally:
            self._lock.release()

    def _run(self):
        if not BIN.exists():
            self.status, self.message = "error", "icloudpd is not installed"
            return
        self.dest.mkdir(parents=True, exist_ok=True)
        cookies = HERE / "state" / "icloud"
        cookies.mkdir(parents=True, exist_ok=True)
        cmd = [str(BIN), "-u", self.username, "-p", self.password,
               "--password-provider", "parameter", "--mfa-provider", "console",
               "--cookie-directory", str(cookies), "-d", str(self.dest),
               "-a", "Favorites", "--size", "medium", "--skip-videos", "--skip-live-photos",
               "--folder-structure", "none", "--no-progress-bar", "--until-found", "40"]
        self.status, self.message = "syncing", ""
        self._got_code.clear()
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                env={**os.environ, "PYTHONUNBUFFERED": "1"})
        buf, asked, started = "", False, time.time()
        while proc.poll() is None:
            ready, _, _ = select.select([proc.stdout], [], [], 1)
            if ready:
                chunk = os.read(proc.stdout.fileno(), 4096).decode("utf-8", "replace")
                buf = (buf + chunk)[-4000:]
            if not asked and "authentication code" in buf:
                asked = True
                self.status, self.message = "needs_code", "Apple sent a code to your iPhone"
                if self._got_code.wait(timeout=15 * 60):
                    proc.stdin.write((self._code + "\n").encode()); proc.stdin.flush()
                    self.status, self.message = "syncing", "Signing in"
                else:
                    proc.kill()
                    self.status, self.message = "needs_signin", "Apple sign-in needed"
                    return
            if time.time() - started > 3 * 3600:
                proc.kill()
        tail = [l for l in buf.strip().splitlines() if l.strip()][-3:]
        print("iCloud Favorites:", " | ".join(tail), flush=True)
        if proc.returncode == 0:
            self.status, self.message = "ok", ""
        elif "authentication code" in buf or "Invalid" in buf:
            self.status, self.message = "needs_signin", "Apple sign-in needed"
        else:
            self.status, self.message = "error", (tail[-1] if tail else "iCloud sync failed")[:120]
