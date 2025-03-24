#!/bin/sh
# Runs the built app and checks its output.
set -eu
out=$(sh build/hello.sh)
echo "app says: $out"
[ "$out" = "Hello from app.git" ]
echo "test: passed"
