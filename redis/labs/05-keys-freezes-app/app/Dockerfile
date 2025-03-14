# syntax=docker/dockerfile:1
FROM python:3.13-alpine

# Unbuffered output so `docker compose logs app` shows lines immediately.
ENV PYTHONUNBUFFERED=1

# Unprivileged user.
RUN adduser -D -H -u 10001 app

WORKDIR /app
# Dependencies first: this layer stays cached when only app.py changes.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .

USER app
EXPOSE 8000
CMD ["python", "app.py"]
