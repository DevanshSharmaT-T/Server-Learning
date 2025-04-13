#!/bin/sh
# Creates a key and a self-signed certificate in /root/tls on first start,
# then runs OpenSSL's small test server on port 4433.
set -eu
mkdir -p /root/tls
cd /root/tls

if [ ! -e self.crt ]; then
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
    -keyout self.key -out self.crt -days 30 \
    -subj "/CN=localhost" \
    -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
  chmod 600 self.key
fi

# -www: answer every HTTP GET with a status page about the TLS session.
exec openssl s_server -accept 4433 -cert self.crt -key self.key -www
