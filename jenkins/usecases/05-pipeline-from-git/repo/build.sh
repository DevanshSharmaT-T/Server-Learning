#!/bin/sh
# "Builds" the app: copies the source into build/ and stamps a version file.
set -eu
rm -rf build
mkdir -p build
cp src/hello.sh build/hello.sh
echo "commit=${GIT_COMMIT:-unknown}" > build/VERSION
echo "build: done"
