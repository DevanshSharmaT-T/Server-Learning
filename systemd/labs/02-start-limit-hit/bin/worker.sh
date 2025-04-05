#!/bin/sh
# Processes a queue. Needs its config file; exits 1 without it.
conf=/etc/worker/worker.conf
if [ ! -r "$conf" ]; then
  echo "config not found: $conf" >&2
  exit 1
fi
. "$conf"
echo "loaded config $conf: queue=$queue batch_size=$batch_size"
while true; do sleep 30; done
