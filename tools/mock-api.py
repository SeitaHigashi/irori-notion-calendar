#!/usr/bin/env python3
"""Fake Notion API for testing (settings.json: pluginSettings.notion-calendar.apiBase = "http://10.0.2.2:8788").
Keeps pages in memory, knows the database "0"*32, accepts the token "test"."""
import datetime, json, uuid
from http.server import BaseHTTPRequestHandler, HTTPServer

DB = "0" * 32

def page(pid, title, start):
    return {"id": pid, "url": "https://www.notion.so/" + pid, "parent": {"database_id": DB},
            "properties": {"Name": {"title": [{"plain_text": title}]}, "Date": {"date": {"start": start}}}}

def today(days=0):
    return (datetime.date.today() + datetime.timedelta(days)).isoformat()

PAGES = {p["id"]: p for p in [page("1" * 32, "Mock all day", today()), page("2" * 32, "Mock dinner", today() + "T19:00:00+09:00"),
                              page("3" * 32, "Mock tomorrow", today(1))]}

class H(BaseHTTPRequestHandler):
    def reply(self, code, data):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def do(self):
        if self.headers.get("Authorization") != "Bearer test":
            return self.reply(401, {})
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or "{}")
        print(self.command, self.path, json.dumps(body), flush=True)
        parts = self.path.strip("/").split("/")[1:]
        if parts == ["databases", DB, "query"]:
            return self.reply(200, {"results": list(PAGES.values()), "has_more": False})
        pid = parts[1] if parts[0] == "pages" and len(parts) > 1 else uuid.uuid4().hex
        if self.command == "POST" and parts == ["pages"]:
            PAGES[pid] = page(pid, "", "")
        if pid not in PAGES:
            return self.reply(404, {})
        for name, value in body.get("properties", {}).items():
            if "title" in value:
                value = {"title": [{"plain_text": value["title"][0]["text"]["content"]}]}
            PAGES[pid]["properties"][name] = value
        self.reply(200, PAGES[pid])

    do_GET = do_POST = do_PATCH = do

HTTPServer(("0.0.0.0", 8788), H).serve_forever()
