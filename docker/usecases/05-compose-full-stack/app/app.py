"""Page-view counter backed by Redis, using only the Python standard library.

Redis speaks a simple text protocol (RESP), so a few lines of socket code are
enough here; a real app would use a client library such as redis-py.

Configuration comes from environment variables (set in docker-compose.yml):
  REDIS_HOST      host name of Redis: the Compose service name, never localhost
  REDIS_PORT      default 6379
  REDIS_PASSWORD  sent with AUTH if set
  GREETING        first line of the page

Routes:
  /         greeting and a counter incremented on every request
  /healthz  "ok" if this process is alive (used by the Compose healthcheck)
  /readyz   "ready" if Redis answers PING, 503 otherwise
"""

import os
import signal
import socket
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "8000"))
REDIS_HOST = os.environ.get("REDIS_HOST", "redis")
REDIS_PORT = int(os.environ.get("REDIS_PORT", "6379"))
REDIS_PASSWORD = os.environ.get("REDIS_PASSWORD", "")
GREETING = os.environ.get("GREETING", "Hello from the full stack")


# --- Minimal Redis client ----------------------------------------------------

def _encode(*args):
    out = [b"*%d\r\n" % len(args)]
    for arg in args:
        data = str(arg).encode()
        out.append(b"$%d\r\n%s\r\n" % (len(data), data))
    return b"".join(out)


def _read_reply(f):
    line = f.readline()
    if not line:
        raise ConnectionError("Redis closed the connection")
    kind, rest = line[:1], line[1:].rstrip(b"\r\n").decode()
    if kind == b"+":
        return rest
    if kind == b"-":
        raise RuntimeError(f"Redis error: {rest}")
    if kind == b":":
        return int(rest)
    if kind == b"$":
        length = int(rest)
        if length == -1:
            return None
        return f.read(length + 2)[:-2].decode()
    raise RuntimeError(f"unexpected Redis reply: {line!r}")


def redis(*command):
    """Open a connection, authenticate, run one command, return its reply."""
    with socket.create_connection((REDIS_HOST, REDIS_PORT), timeout=3) as sock:
        f = sock.makefile("rb")
        if REDIS_PASSWORD:
            sock.sendall(_encode("AUTH", REDIS_PASSWORD))
            _read_reply(f)
        sock.sendall(_encode(*command))
        return _read_reply(f)


# --- HTTP ---------------------------------------------------------------------

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            self.reply(200, "ok\n")
        elif self.path == "/readyz":
            try:
                redis("PING")
                self.reply(200, "ready\n")
            except Exception as exc:
                self.reply(503, f"not ready: {exc}\n")
        elif self.path == "/":
            try:
                count = redis("INCR", "hits")
            except Exception as exc:
                print(f"redis error: {exc}", file=sys.stderr, flush=True)
                self.reply(503, f"cannot reach Redis at {REDIS_HOST}:{REDIS_PORT}: {exc}\n")
                return
            self.reply(
                200,
                f"{GREETING}\n"
                f"This page has been viewed {count} times.\n"
                f"Served by container {socket.gethostname()}\n",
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
    print("received SIGTERM, shutting down", flush=True)
    sys.exit(0)


def main():
    signal.signal(signal.SIGTERM, handle_sigterm)
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print(f"listening on 0.0.0.0:{PORT}, Redis at {REDIS_HOST}:{REDIS_PORT}", flush=True)
    try:
        server.serve_forever()
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
