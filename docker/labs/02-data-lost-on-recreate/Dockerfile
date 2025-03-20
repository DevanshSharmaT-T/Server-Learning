# syntax=docker/dockerfile:1
FROM python:3.12-alpine

ENV PYTHONUNBUFFERED=1 \
    DATA_DIR=/var/lib/notes

# Non-root user, and a data directory it owns.
RUN adduser -D -H -u 10001 app \
 && mkdir -p /var/lib/notes \
 && chown app:app /var/lib/notes

WORKDIR /app
COPY app.py .

USER app
EXPOSE 8000
CMD ["python", "app.py"]
