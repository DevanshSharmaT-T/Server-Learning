# A tiny Git server: git daemon serves every repository under /srv/git over
# the unauthenticated git:// protocol on port 9418. Lab only.
FROM alpine:3.21
RUN apk add --no-cache git-daemon
COPY seed.sh /usr/local/bin/seed.sh
CMD ["git", "daemon", "--reuseaddr", "--export-all", "--base-path=/srv/git", "--verbose", "/srv/git"]
