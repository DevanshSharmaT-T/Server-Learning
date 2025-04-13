# Debian 13 with OpenSSL, Nginx and Certbot from the distribution.
# Same first lines in every setup of this section, so Docker builds them once.
FROM debian:13

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl openssl nginx certbot python3-certbot-nginx procps \
 && rm -rf /var/lib/apt/lists/* \
 && rm -f /etc/nginx/sites-enabled/default

WORKDIR /root

RUN mkdir -p /etc/learn
# Switched on by start.sh once a certificate exists.
COPY nginx/https.conf /etc/learn/https.conf
COPY --chmod=755 bin/start.sh bin/dns-auth.sh bin/dns-cleanup.sh /usr/local/bin/
CMD ["/usr/local/bin/start.sh"]
