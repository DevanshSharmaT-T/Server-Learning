#!/usr/bin/env bash
# Exits 0 when the setup works, 1 otherwise.
set -u
cd "$(dirname "$0")"

BOX="docker compose exec -T box"
pass=0
fail=0

check() {
  local name="$1"; shift
  if bash -c "$*" >/dev/null 2>&1; then
    echo "PASS  $name"; pass=$((pass + 1))
  else
    echo "FAIL  $name"; fail=$((fail + 1))
  fi
}

# Runs a command every 2 s until it succeeds, at most $2 times (default 30).
wait_for() {
  for _ in $(seq 1 "${2:-30}"); do
    bash -c "$1" >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

wait_for "$BOX curl -ks https://localhost:4433/" \
  || echo "the test server in container box did not answer within 60 s"

check "key and certificate exist" \
  "$BOX test -s /root/tls/self.key -a -s /root/tls/self.crt"
check "the private key is readable by root only (600)" \
  "[ \"\$($BOX stat -c %a /root/tls/self.key)\" = 600 ]"
check "the certificate is self-signed (subject = issuer)" \
  "$BOX sh -c '[ \"\$(openssl x509 -in /root/tls/self.crt -noout -subject | cut -d= -f2-)\" = \"\$(openssl x509 -in /root/tls/self.crt -noout -issuer | cut -d= -f2-)\" ]'"
check "the certificate names localhost in subjectAltName" \
  "$BOX openssl x509 -in /root/tls/self.crt -noout -ext subjectAltName | grep -q 'DNS:localhost'"
check "the key belongs to the certificate" \
  "$BOX sh -c '[ \"\$(openssl x509 -in /root/tls/self.crt -noout -pubkey)\" = \"\$(openssl pkey -in /root/tls/self.key -pubout)\" ]'"
check "the certificate is valid for at least one more day" \
  "$BOX openssl x509 -in /root/tls/self.crt -noout -checkend 86400"
check "s_client without a CA file reports 18 (self-signed certificate)" \
  "$BOX sh -c 'openssl s_client -connect localhost:4433 -servername localhost </dev/null 2>/dev/null' | grep -q 'Verify return code: 18'"
check "s_client trusting the certificate reports 0 (ok)" \
  "$BOX sh -c 'openssl s_client -connect localhost:4433 -servername localhost -CAfile /root/tls/self.crt -verify_hostname localhost </dev/null 2>/dev/null' | grep -q 'Verify return code: 0 (ok)'"
check "curl without --cacert refuses the connection" \
  "! $BOX curl -fsS https://localhost:4433/"
check "curl with --cacert connects" \
  "$BOX curl -fsS --cacert /root/tls/self.crt https://localhost:4433/"

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
