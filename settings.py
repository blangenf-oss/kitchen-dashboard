"""Read config.json, forgiving the usual hand-editing slips.

Mac TextEdit and Word turn straight quotes into curly ones, which breaks JSON.
We straighten them, and drop a stray comma left after deleting a line. If the file still can't be read, the dashboard starts with
the example settings and shows the problem on screen instead of not starting.
"""
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
CURLY = {"“": '"', "”": '"', "„": '"', "‘": "'", "’": "'", " ": " "}


def load_config():
    """Return (settings, problem). problem is None when config.json is fine."""
    try:
        raw = (HERE / "config.json").read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        return json.loads((HERE / "config.example.json").read_text()), "config.json is missing from the kitchen-dashboard folder"
    for bad, good in CURLY.items():
        raw = raw.replace(bad, good)
    raw = re.sub(r",\s*([\]}])", r"\1", raw)  # a leftover comma after deleting the last line
    try:
        return json.loads(raw), None
    except json.JSONDecodeError as e:
        line = raw.splitlines()[e.lineno - 1].strip() if e.lineno <= len(raw.splitlines()) else ""
        return (json.loads((HERE / "config.example.json").read_text()),
                f"config.json has a typo on line {e.lineno} ({e.msg}): {line[:80]}")
