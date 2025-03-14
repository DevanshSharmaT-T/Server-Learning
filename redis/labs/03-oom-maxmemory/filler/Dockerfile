# syntax=docker/dockerfile:1
FROM python:3.13-alpine
ENV PYTHONUNBUFFERED=1
RUN adduser -D -H -u 10001 app
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY filler.py .
USER app
CMD ["python", "filler.py"]
