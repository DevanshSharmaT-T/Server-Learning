#!/bin/sh
# A private CA in /root/ca: root CA, intermediate CA, and a server certificate
# for www.example.test. Nginx gets the server key and the full chain in /etc/nginx/tls.
set -eu
mkdir -p /root/ca /etc/nginx/tls
cd /root/ca

newkey() {
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1"
  chmod 600 "$1"
}

# 1. Root CA: self-signed, 10 years. In real life its key stays offline.
newkey root.key
openssl req -x509 -key root.key -days 3650 -subj "/CN=Learn Root CA" -out root.crt

# 2. Intermediate CA: signed by the root, 5 years, may only sign server certificates.
newkey intermediate.key
openssl req -new -key intermediate.key -subj "/CN=Learn Intermediate CA" -out intermediate.csr
openssl x509 -req -in intermediate.csr -CA root.crt -CAkey root.key -CAcreateserial \
  -days 1825 -extfile /etc/learn/intermediate.ext -out intermediate.crt

# 3. Server certificate: signed by the intermediate, 90 days.
#    Dates as in the runbook, so every environment gets the same validity window.
newkey www.key
openssl req -new -key www.key -subj "/CN=www.example.test" -out www.csr
openssl x509 -req -in www.csr -CA intermediate.crt -CAkey intermediate.key -CAcreateserial \
  -not_before 20240101000000Z -not_after 20240331000000Z \
  -extfile /etc/learn/server.ext -out www.crt

# Nginx wants the server certificate first, then the intermediate.
cat www.crt intermediate.crt > www.fullchain.pem

install -m 600 www.key /etc/nginx/tls/www.key
install -m 644 www.crt www.fullchain.pem /etc/nginx/tls/
