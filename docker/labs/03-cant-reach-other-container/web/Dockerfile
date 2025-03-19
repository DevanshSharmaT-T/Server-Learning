# syntax=docker/dockerfile:1
FROM python:3.12-alpine

ENV PYTHONUNBUFFERED=1

RUN adduser -D -H -u 10001 app

WORKDIR /app
COPY app.py .

USER app
EXPOSE 8000
CMD ["python", "app.py"]
