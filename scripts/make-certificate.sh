#!/usr/bin/env bash
# Makes a self-signed code signing certificate, valid for 20 years.
#   scripts/make-certificate.sh out.p12 password
#
# Make the release certificate once and keep it: an app signed with another
# one is a new app to macOS, which then asks for every permission again.

set -euo pipefail
OUT="$1" PASSWORD="$2"
DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
cat > "$DIR/config" <<'CONFIG'
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = Parrot Updates
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONFIG
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$DIR/config" \
    -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
# macOS reads only the older p12 encryption; LibreSSL has no -legacy and needs none.
LEGACY=""
openssl version | grep -q "^OpenSSL 3" && LEGACY="-legacy"
openssl pkcs12 -export $LEGACY -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
    -name "Parrot Updates" -passout "pass:$PASSWORD" -out "$OUT"
