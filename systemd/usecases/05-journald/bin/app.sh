#!/bin/sh
# Writes log lines with a priority prefix: <3> error, <4> warning, <6> info,
# <7> debug. journald reads the prefix (SyslogLevelPrefix=yes, the default),
# stores the priority, and removes the prefix from the message.
n=0
while true; do
  n=$((n + 1))
  echo "<6>request $n handled in 12 ms"
  echo "<7>cache lookup for request $n"
  [ $((n % 3)) -eq 0 ] && echo "<4>request $n slow: 950 ms"
  [ $((n % 5)) -eq 0 ] && echo "<3>request $n failed: upstream timed out"
  sleep 2
done
