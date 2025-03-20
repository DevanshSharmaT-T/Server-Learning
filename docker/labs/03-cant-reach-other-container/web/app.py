"""Web front end. Do not change this file: the bugs are elsewhere.

GET / calls the API at $API_URL and shows its answer.
GET /healthz returns "ok" without calling the API.
"""

import os
import signal
import sys
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

API_URL = os.environ.get("API_URL", "http://localhost:5000/")


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            return self.reply(200, "ok\n")
        if self.path != "/":
            return self.reply(404, "not found\n")
        try:
            with urllib.request.urlopen(API_URL, timeout=3) as resp:
                api_body = resp.read().decode("utf-8", "replace")
        except Exception as exc:
            print(f"ERROR calling {API_URL}: {exc}", file=sys.stderr, flush=True)
            return self.reply(502, f"web: could not reach the API at {API_URL}: {exc}\n")
        self.reply(200, f"web: the API at {API_URL} answered:\n\n{api_body}")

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
print(f"web listening on 0.0.0.0:8000, API_URL={API_URL}", flush=True)
ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
