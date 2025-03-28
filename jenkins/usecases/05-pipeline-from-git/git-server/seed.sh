#!/bin/sh
# Pushes the contents of /repo (your ./repo folder) to /srv/git/app.git.
# Runs on every `docker compose up`; commits only when something changed.
set -eu

git config --global user.name "Seed Script"
git config --global user.email "seed@example.invalid"
git config --global init.defaultBranch main
git config --global --add safe.directory '*'

if [ ! -d /srv/git/app.git ]; then
  git init --bare /srv/git/app.git
fi

rm -rf /tmp/work
git clone /srv/git/app.git /tmp/work
cd /tmp/work
git checkout -B main
find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -R /repo/. .
git add -A
if git diff --cached --quiet; then
  echo "seed: no changes"
else
  git commit -q -m "Update from ./repo at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  git push -q origin HEAD:main
  echo "seed: pushed $(git rev-parse --short HEAD)"
fi
