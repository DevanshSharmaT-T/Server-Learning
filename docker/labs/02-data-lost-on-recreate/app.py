"""Notes service. Do not change this file: the bug is elsewhere.

  POST /notes   body = one note, appended to the notes file
  GET  /notes   all notes, one per line
  GET  /healthz "ok"

Notes are stored in $DATA_DIR/notes.txt (DATA_DIR is set in the Dockerfile).
"""

import os
import signal
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DATA_DIR = os.environ.get("DATA_DIR", "/var/lib/notes")
NOTES_FILE = os.path.join(DATA_DIR, "notes.txt")
lock = threading.Lock()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            return self.reply(200, "ok\n")
        if self.path == "/notes":
            try:
                with open(NOTES_FILE, encoding="utf-8") as f:
                    return self.reply(200, f.read())
            except FileNotFoundError:
                return self.reply(200, "")
        self.reply(404, "not found\n")

    def do_POST(self):
        if self.path != "/notes":
            return self.reply(404, "not found\n")
        length = int(self.headers.get("Content-Length", "0"))
        note = self.rfile.read(length).decode("utf-8", "replace").replace("\n", " ").strip()
        if not note:
            return self.reply(400, "empty note\n")
        with lock, open(NOTES_FILE, "a", encoding="utf-8") as f:
            f.write(note + "\n")
        self.reply(201, f"saved to {NOTES_FILE}\n")

    def reply(self, status, body):
        data = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def handle_sigterm(signum, frame):
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)
os.makedirs(DATA_DIR, exist_ok=True)
print(f"notes service: storing notes in {NOTES_FILE}", flush=True)
ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
