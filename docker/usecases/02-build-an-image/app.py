"""A tiny HTTP server that uses only the Python standard library.

Routes:
  /         greeting, container hostname and the user ID the process runs as
  /healthz  "ok", used by the image's HEALTHCHECK
"""

import os
import signal
import socket
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "8000"))
GREETING = os.environ.get("GREETING", "Hello from learn-docker/02-app")


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            self.reply(200, "ok\n")
        elif self.path == "/":
            self.reply(
                200,
                f"{GREETING}\n"
                f"hostname: {socket.gethostname()}\n"
                f"user id: {os.getuid()}\n",
            )
        else:
            self.reply(404, "not found\n")

    def reply(self, status, body):
        data = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def handle_sigterm(signum, frame):
    # As PID 1 in a container, Python would otherwise ignore SIGTERM and
    # `docker stop` would have to wait 10 seconds and then SIGKILL us.
    print("received SIGTERM, shutting down", flush=True)
    sys.exit(0)


def main():
    signal.signal(signal.SIGTERM, handle_sigterm)
    # 0.0.0.0, not 127.0.0.1: published ports arrive on the container's
    # network interface, not on its loopback.
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print(f"listening on 0.0.0.0:{PORT}", flush=True)
    try:
        server.serve_forever()
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
