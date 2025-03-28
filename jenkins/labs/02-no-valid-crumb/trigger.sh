#!/usr/bin/env bash
# Starts a build of the `release` job. Maintained by the release team.
# "It worked for years. Jenkins must have broken something."
set -eu

JENKINS_URL=${JENKINS_URL:-http://localhost:8080}
JENKINS_USER=${JENKINS_USER:-admin}
JENKINS_PASSWORD=${JENKINS_PASSWORD:-admin}   # lab only

# Jenkins needs a CSRF crumb for POST requests: get one first.
CRUMB=$(curl -fsS -u "$JENKINS_USER:$JENKINS_PASSWORD" \
  "$JENKINS_URL/crumbIssuer/api/json" \
  | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')

# Start the build.
curl -fsS -u "$JENKINS_USER:$JENKINS_PASSWORD" \
  -H "Jenkins-Crumb: $CRUMB" \
  -X POST "$JENKINS_URL/job/release/build"

echo "release build requested"
