# syntax=docker/dockerfile:1
# One image, two programs: producer.py and consumer.py.
# docker-compose.yml picks which one runs with `command:`.
FROM python:3.13-alpine

ENV PYTHONUNBUFFERED=1
RUN adduser -D -H -u 10001 app

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY producer.py consumer.py ./

USER app
CMD ["python", "producer.py"]
