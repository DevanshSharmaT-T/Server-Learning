# syntax=docker/dockerfile:1
FROM python:3.12-alpine

# Unbuffered output so `docker compose logs app` shows lines immediately.
ENV PYTHONUNBUFFERED=1 \
    PORT=8000

# Unprivileged user, created before the code is copied so this layer stays
# cached across code changes.
RUN adduser -D -H -u 10001 app

WORKDIR /app
COPY app.py .

USER app
EXPOSE 8000

# No HEALTHCHECK here: docker-compose.yml defines it, next to the
# depends_on that uses it. Either place works; Compose overrides the image's.
CMD ["python", "app.py"]
