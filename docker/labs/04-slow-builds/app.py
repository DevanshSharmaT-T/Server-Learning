"""Report service. Do not change this file for the fix (but do edit it to
test the build cache: any change to it counts as "a code change")."""

import os
import signal
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = "1"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        body = f"report service, version {VERSION}\n".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def handle_sigterm(signum, frame):
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)
port = int(os.environ.get("PORT", "8000"))
print(f"report service listening on 0.0.0.0:{port}", flush=True)
ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
