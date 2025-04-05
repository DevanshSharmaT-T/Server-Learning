#!/bin/sh
# Stand-in for an API server. Shows where its settings and its secret come from.
# Never print a real secret; this prints only its length.
set -eu
password=$(cat "$CREDENTIALS_DIRECTORY/db-password")

echo "running as $(id -un) (uid $(id -u))"
echo "listen port $LISTEN_PORT, log level $LOG_LEVEL"
echo "connecting to $DB_HOST as $DB_USER, password loaded (${#password} chars)"
echo "credentials directory: $CREDENTIALS_DIRECTORY"
while true; do sleep 60; done
