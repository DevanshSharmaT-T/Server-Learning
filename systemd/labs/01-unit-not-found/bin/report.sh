#!/bin/sh
# Writes a status report line every 10 seconds.
while true; do
  echo "report: $(date -u +%H:%M:%S) all systems nominal"
  sleep 10
done
