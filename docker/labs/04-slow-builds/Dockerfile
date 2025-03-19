# syntax=docker/dockerfile:1
FROM python:3.12-alpine

ENV PYTHONUNBUFFERED=1

WORKDIR /app

# Copy the project into the image.
COPY . .

# Install dependencies. The sleep simulates a real dependency install
# (npm ci, pip install, bundle install...), which often takes minutes.
RUN xargs apk add --no-cache < packages.txt \
 && echo "installing dependencies (simulated slow step)..." \
 && sleep 15

RUN adduser -D -H -u 10001 app
USER app

EXPOSE 8000
CMD ["python", "app.py"]
