"""Read the settings: settings.json (shared, kept in GitHub, updated automatically)
with config.json on top (private: links, tokens, passwords; never in GitHub).
A key in config.json wins over the same key in settings.json.

config.json is read forgiving the usual hand-editing slips.

Mac TextEdit and Word turn straight quotes into curly ones, which breaks JSON.
We straighten them, and drop a stray comma left after deleting a line. If the file still can't be read, the dashboard starts with
the example settings and shows the problem on screen instead of not starting.
"""
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
CURLY = {"“": '"', "”": '"', "„": '"', "‘": "'", "’": "'", " ": " "}


def _shared():
    try:
        return json.loads((HERE / "settings.json").read_text(encoding="utf-8-sig"))
    except Exception:
        return {}


def load_config():
    """Return (settings, problem). problem is None when config.json is fine."""
    cfg = _shared()
    try:
        raw = (HERE / "config.json").read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        return cfg, "config.json is missing from the kitchen-dashboard folder"
    for bad, good in CURLY.items():
        raw = raw.replace(bad, good)
    raw = re.sub(r",\s*([\]}])", r"\1", raw)  # a leftover comma after deleting the last line
    try:
        cfg.update(json.loads(raw))
        return cfg, None
    except json.JSONDecodeError as e:
        line = raw.splitlines()[e.lineno - 1].strip() if e.lineno <= len(raw.splitlines()) else ""
        return cfg, f"config.json has a typo on line {e.lineno} ({e.msg}): {line[:80]}"
