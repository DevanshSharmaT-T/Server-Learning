# tool: checks disk usage every 15 seconds.
# Works fine when started with "sh /opt/tool/run.sh".
while true; do
  echo "tool running: / is $(df -P / | awk 'NR==2 { print $5 }') full"
  sleep 15
done
