#!/bin/sh
# A private CA in /root/ca and two server certificates from it:
# app.example.test and api.example.test. Nginx gets keys and full chains in /etc/nginx/tls.
set -eu
mkdir -p /root/ca /etc/nginx/tls
cd /root/ca

newkey() {
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1"
  chmod 600 "$1"
}

# Root CA and intermediate CA, as in usecase 02.
newkey root.key
openssl req -x509 -key root.key -days 3650 -subj "/CN=Learn Root CA" -out root.crt
newkey intermediate.key
openssl req -new -key intermediate.key -subj "/CN=Learn Intermediate CA" -out intermediate.csr
openssl x509 -req -in intermediate.csr -CA root.crt -CAkey root.key -CAcreateserial \
  -days 1825 -extfile /etc/learn/intermediate.ext -out intermediate.crt

# One server certificate per site, each valid for exactly one name.
issue() {
  name="$1.example.test"
  newkey "$1.key"
  openssl req -new -key "$1.key" -subj "/CN=$name" -out "$1.csr"
  { cat /etc/learn/server.ext; echo "subjectAltName = DNS:$name"; } > "$1.ext"
  openssl x509 -req -in "$1.csr" -CA intermediate.crt -CAkey intermediate.key -CAcreateserial \
    -days 90 -extfile "$1.ext" -out "$1.crt"
  cat "$1.crt" intermediate.crt > "$1.fullchain.pem"
  install -m 600 "$1.key" /etc/nginx/tls/
  install -m 644 "$1.fullchain.pem" /etc/nginx/tls/
}

issue app
issue api
