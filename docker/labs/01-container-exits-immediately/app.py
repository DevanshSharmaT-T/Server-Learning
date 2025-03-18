"""Greeting service. Do not change this file: the bugs are elsewhere.

Requires the GREETING environment variable. Listens on port 8000.
"""

import os
import signal
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

GREETING = os.environ.get("GREETING")
if not GREETING:
    print("ERROR: the GREETING environment variable is not set", file=sys.stderr, flush=True)
    sys.exit(1)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        body = f"{GREETING}\n".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def handle_sigterm(signum, frame):
    print("received SIGTERM, shutting down", flush=True)
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)
server = ThreadingHTTPServer(("0.0.0.0", 8000), Handler)
print("greeting service listening on 0.0.0.0:8000", flush=True)
server.serve_forever()
