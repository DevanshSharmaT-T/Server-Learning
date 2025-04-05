#!/bin/sh
# A small program that only needs its own state directory. At start it tries
# a few things a compromised program would do and reports what was allowed.
try() {
  if sh -c "$2" 2>/dev/null; then echo "probe $1: allowed"; else echo "probe $1: denied"; fi
}

echo "running as $(id -un) (uid $(id -u))"
try "write /etc"         "touch /etc/probe-$$ && rm /etc/probe-$$"
try "write /root"        "touch /root/probe-$$ && rm /root/probe-$$"
try "write /usr/local"   "touch /usr/local/probe-$$ && rm /usr/local/probe-$$"
try "read /etc/shadow"   "cat /etc/shadow >/dev/null"
try "see PID 1"         "[ -r /proc/1/status ]"

n=0
while true; do
  n=$((n + 1))
  echo "note $n" >> "$STATE_DIRECTORY/notes.txt"
  sleep 5
done
