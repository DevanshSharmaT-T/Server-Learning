# syntax=docker/dockerfile:1
FROM python:3.12-alpine

ENV PYTHONUNBUFFERED=1

RUN adduser -D -H -u 10001 app

WORKDIR /app
COPY app.py start.sh ./

USER app
EXPOSE 8000

# Run the wrapper script through sh, so it works even if the file lost its
# executable bit somewhere along the way.
CMD ["sh", "/app/start.sh"]
