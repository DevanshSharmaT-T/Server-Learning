#!/bin/sh
# Crashes on its first 2 starts, like a program whose database is not up yet,
# then runs normally. The start counter lives in $STATE_DIRECTORY
# (/var/lib/flaky, created by StateDirectory=flaky), so it survives restarts.
count_file="$STATE_DIRECTORY/starts"
starts=$(( $(cat "$count_file" 2>/dev/null || echo 0) + 1 ))
echo "$starts" > "$count_file"

echo "start number $starts"
if [ "$starts" -le 2 ]; then
  echo "cannot reach the database, giving up" >&2
  exit 1
fi

echo "connected, running"
while true; do sleep 60; done
