#!/bin/sh
# Archives /etc into /var/backups/demo and keeps the newest 5 archives.
set -eu
dest=/var/backups/demo
mkdir -p "$dest"
file="$dest/etc-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -czf "$file" -C / etc 2>/dev/null
echo "backup written: $file ($(du -h "$file" | cut -f1))"
ls -1t "$dest"/etc-*.tar.gz | tail -n +6 | xargs -r rm --
