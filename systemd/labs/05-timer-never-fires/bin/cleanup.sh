#!/bin/sh
# Deletes upload leftovers older than 1 minute from /var/tmp/uploads.
mkdir -p /var/tmp/uploads
removed=$(find /var/tmp/uploads -type f -mmin +1 -print -delete | wc -l)
echo "cleanup: removed $removed old files"
