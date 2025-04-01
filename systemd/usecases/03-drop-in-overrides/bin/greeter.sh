#!/bin/sh
# Prints "$GREETING, $NAME" every $INTERVAL seconds. --loud: in capitals.
msg="$GREETING, $NAME"
[ "${1:-}" = "--loud" ] && msg=$(echo "$msg" | tr '[:lower:]' '[:upper:]')
while true; do
  echo "$msg"
  sleep "${INTERVAL:-5}"
done
