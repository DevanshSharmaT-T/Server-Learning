"""Admin API for the session store."""
import os
import time

import redis
from flask import Flask, jsonify

app = Flask(__name__)

r = redis.Redis(
    host=os.environ.get("REDIS_HOST", "redis"),
    decode_responses=True,
)


@app.get("/sessions/count")
def sessions_count():
    """How many users are logged in? Used by the admin dashboard."""
    started = time.perf_counter()
    count = len(r.keys("session:*"))
    took_ms = (time.perf_counter() - started) * 1000
    return jsonify(active_sessions=count, took_ms=round(took_ms, 1))


@app.get("/ping")
def ping():
    """Latency-sensitive health endpoint (the load balancer calls it)."""
    started = time.perf_counter()
    r.ping()
    return jsonify(redis_ping_ms=round((time.perf_counter() - started) * 1000, 1))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000, threaded=True)
