#!/bin/sh
# Startup wrapper: prints a banner, then starts the greeting service.
echo "start.sh: starting greeting service on port 8000"
cd /app
python3 app.py &
echo "start.sh: done"
