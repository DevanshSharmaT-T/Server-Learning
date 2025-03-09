"""Product API with a Redis cache in front of a slow "database".

Pattern: cache-aside (also called lazy loading).
  1. Look in Redis.
  2. Hit  -> return it.                         (fast)
  3. Miss -> ask the database, store the answer in Redis with a TTL, return it.
"""
import json
import os
import time

import redis
from flask import Flask, Response

CACHE_TTL = int(os.environ.get("CACHE_TTL", "30"))  # seconds

app = Flask(__name__)

# One client for the whole app. It keeps a pool of connections and is safe
# to share between threads. decode_responses=True returns str, not bytes.
cache = redis.Redis(
    host=os.environ.get("REDIS_HOST", "redis"),
    port=int(os.environ.get("REDIS_PORT", "6379")),
    decode_responses=True,
    socket_timeout=2,  # never let a sick cache hang the app
)


def slow_db_lookup(product_id: int) -> dict:
    """Pretend to be an expensive database query."""
    time.sleep(1)
    return {"id": product_id, "name": f"Product {product_id}", "price": 10 + product_id}


def cache_key(product_id: int) -> str:
    return f"cache:product:{product_id}"


@app.get("/products/<int:product_id>")
def get_product(product_id: int):
    key = cache_key(product_id)
    status = "MISS"

    # 1. Try the cache. If Redis is down, carry on without it: a cache must
    #    never be the reason the app fails.
    try:
        body = cache.get(key)
    except redis.RedisError as e:
        app.logger.warning("cache read failed: %s", e)
        body, status = None, "ERROR"

    if body is not None:
        status = "HIT"
    else:
        # 2. Miss: go to the slow source of truth...
        body = json.dumps(slow_db_lookup(product_id))
        # 3. ...and remember the answer for CACHE_TTL seconds.
        try:
            cache.set(key, body, ex=CACHE_TTL)
        except redis.RedisError as e:
            app.logger.warning("cache write failed: %s", e)

    resp = Response(body, mimetype="application/json")
    resp.headers["X-Cache"] = status
    return resp


@app.post("/products/<int:product_id>/invalidate")
def invalidate(product_id: int):
    """Call this after the product changes in the database."""
    deleted = cache.delete(cache_key(product_id))
    return {"invalidated": bool(deleted)}


@app.get("/healthz")
def healthz():
    return "ok\n"


if __name__ == "__main__":
    # Flask's built-in server is fine for learning. In production use a real
    # WSGI server such as gunicorn.
    app.run(host="0.0.0.0", port=8000)
