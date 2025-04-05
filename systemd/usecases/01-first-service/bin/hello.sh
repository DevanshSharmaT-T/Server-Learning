#!/bin/sh
# A stand-in for a real program: stays in the foreground and prints a line
# every 5 seconds. systemd sends stdout to the journal.
n=0
while true; do
  n=$((n + 1))
  echo "hello from systemd, line $n"
  sleep 5
done
