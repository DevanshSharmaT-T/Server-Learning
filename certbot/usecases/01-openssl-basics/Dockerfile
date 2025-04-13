# Debian 13 with OpenSSL, Nginx and Certbot from the distribution.
# Same first lines in every setup of this section, so Docker builds them once.
FROM debian:13

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl openssl nginx certbot python3-certbot-nginx procps \
 && rm -rf /var/lib/apt/lists/* \
 && rm -f /etc/nginx/sites-enabled/default

WORKDIR /root

COPY --chmod=755 bin/start.sh /usr/local/bin/start.sh
CMD ["/usr/local/bin/start.sh"]
