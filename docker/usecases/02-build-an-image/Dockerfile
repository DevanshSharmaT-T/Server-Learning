# syntax=docker/dockerfile:1

# Pinned base image: Alpine Linux with Python 3.12. Small, and has `apk`.
FROM python:3.12-alpine

# PYTHONUNBUFFERED: print() goes straight to stdout, so `docker logs` shows
# output immediately instead of when a buffer fills up.
# PORT: read by app.py. ENV values are kept in the image and can be
# overridden at run time with `docker run -e PORT=...`.
ENV PYTHONUNBUFFERED=1 \
    PORT=8000

# Every relative path below is under /app. Created if missing.
WORKDIR /app

# --- Dependencies: change rarely, so they go first --------------------------
# Copy ONLY the dependency list, then install. As long as packages.txt does
# not change, both layers come from the cache, even when app.py changes.
# (In a typical Python project these two lines would be
#  `COPY requirements.txt .` and `RUN pip install -r requirements.txt`.
#  This app has no Python dependencies, so it installs OS packages instead.)
COPY packages.txt .
RUN xargs apk add --no-cache < packages.txt

# Unprivileged user to run the app as. Fixed UID so file ownership on volumes
# is predictable. Done before copying code so code changes keep it cached.
RUN adduser -D -H -u 10001 app

# --- Application code: changes often, so it goes last ------------------------
# `.` is filtered by .dockerignore: README.md, verify.sh etc. are not copied.
COPY . .

# Everything from here on, including the running app, is not root.
USER app

# Documentation only: tells humans and tools which port the app listens on.
# Publishing still needs `-p 8080:8000`.
EXPOSE 8000

# Docker runs this inside the container every 10s and marks the container
# healthy/unhealthy. `curl` is installed above via packages.txt.
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8000/healthz || exit 1

# Exec form (JSON array): python runs as PID 1 and receives SIGTERM directly.
CMD ["python", "app.py"]
