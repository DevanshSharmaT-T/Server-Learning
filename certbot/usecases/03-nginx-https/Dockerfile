# Debian 13 with OpenSSL, Nginx and Certbot from the distribution.
# Same first lines in every setup of this section, so Docker builds them once.
FROM debian:13

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl openssl nginx certbot python3-certbot-nginx procps \
 && rm -rf /var/lib/apt/lists/* \
 && rm -f /etc/nginx/sites-enabled/default

WORKDIR /root

COPY ext/ /etc/learn/
COPY nginx/site.conf /etc/nginx/conf.d/site.conf
COPY nginx/tls.conf /etc/nginx/snippets/learn-tls.conf
COPY --chmod=755 bin/make-certs.sh bin/start.sh /usr/local/bin/
CMD ["/usr/local/bin/start.sh"]
