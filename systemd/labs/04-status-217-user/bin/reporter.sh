#!/bin/sh
# Appends a line to its report file every 10 seconds.
echo "reporter running as $(id -un), writing to $STATE_DIRECTORY/report.log"
while true; do
  echo "$(date -u +%FT%TZ) ok" >> "$STATE_DIRECTORY/report.log"
  sleep 10
done
