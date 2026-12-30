#!/usr/bin/env bash
# Makes a self-signed code signing certificate, valid for 20 years: cert.pem
# and key.pem in the given folder.
#   scripts/make-certificate.sh folder
#
# The release certificate was made once and is kept in
# packaging/release-keys.enc. An app signed with another one is a new app to
# macOS, which then asks for every permission again.

set -euo pipefail
OUT="$1"
CONFIG="$(mktemp)"
trap 'rm -f "$CONFIG"' EXIT
cat > "$CONFIG" <<'EOF'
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
EOF
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$CONFIG" \
    -keyout "$OUT/key.pem" -out "$OUT/cert.pem" 2>/dev/null
