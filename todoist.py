"""Todoist checklists for the dashboard.

Each list on the screen is one Todoist project, picked by its name in config.json.
Tapping an item on the screen completes it in Todoist; tapping again undoes it.
Uses Todoist's API v1 with your personal API token (kept only in config.json).
"""
import json
import os
import time
import urllib.parse
import urllib.request

API = os.environ.get("TODOIST_API", "https://api.todoist.com/api/v1/")  # override only for testing


class Todoist:
    def __init__(self, token):
        self.token = token
        self._projects = {"time": 0, "by_name": {}}

    def _req(self, method, path, params=None):
        url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
        req = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {self.token}"})
        with urllib.request.urlopen(req, timeout=20) as r:
            body = r.read()
        return json.loads(body) if body.strip() else {}

    def _paged(self, path, params=None):
        params, out = dict(params or {}, limit=200), []
        while True:
            data = self._req("GET", path, params)
            out += data.get("results", [])
            if not data.get("next_cursor"):
                return out
            params["cursor"] = data["next_cursor"]

    def project_id(self, name):
        if time.time() - self._projects["time"] > 600:
            self._projects = {"time": time.time(),
                              "by_name": {p["name"].strip().lower(): p["id"] for p in self._paged("projects")}}
        return self._projects["by_name"].get(name.strip().lower())

    def items(self, project_name):
        pid = self.project_id(project_name)
        if not pid:
            return None  # no project by that name
        tasks = self._paged("tasks", {"project_id": pid})
        tasks.sort(key=lambda t: (t.get("section_id") or "", t.get("child_order", 0)))
        return [{"id": t["id"], "text": t["content"], "indent": 1 if t.get("parent_id") else 0} for t in tasks]

    def close(self, task_id):
        self._req("POST", f"tasks/{urllib.parse.quote(task_id)}/close")

    def reopen(self, task_id):
        self._req("POST", f"tasks/{urllib.parse.quote(task_id)}/reopen")
