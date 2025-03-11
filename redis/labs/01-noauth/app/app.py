"""Visit counter. Every request to / increments a counter in Redis."""
import os

import redis
from flask import Flask

app = Flask(__name__)

r = redis.Redis(
    host=os.environ.get("REDIS_HOST", "redis"),
    port=int(os.environ.get("REDIS_PORT", "6379")),
    # None when the variable is not set: then no AUTH is sent.
    password=os.environ.get("REDIS_PASSWORD"),
    decode_responses=True,
)


@app.get("/")
def index():
    try:
        visits = r.incr("visits")
    except redis.RedisError as e:
        # Show the real error instead of a generic 500 page.
        return f"Redis error: {type(e).__name__}: {e}\n", 500
    return f"Visits: {visits}\n"


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000)
