#!/usr/bin/env bash
# Puts a signing certificate in a temporary keychain on a CI machine and
# prints its SHA-1, for PARROT_SIGN_IDENTITY.
#   scripts/import-certificate.sh folder     (with cert.pem and key.pem)
#
# The certificate is self-signed. macOS still blocks the first launch, as with
# any app that isn't notarized, but it ties the Microphone and Accessibility
# grants to the certificate, so they survive updates signed with the same one.

set -euo pipefail
FROM="$1"
DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
KEYCHAIN="${RUNNER_TEMP:-/tmp}/parrot-signing.keychain-db"
PASSWORD="$(uuidgen)"

# The system's LibreSSL writes a .p12 that `security` can read.
/usr/bin/openssl pkcs12 -export -inkey "$FROM/key.pem" -in "$FROM/cert.pem" \
    -name "Parrot Updates" -passout "pass:$PASSWORD" -out "$DIR/cert.p12"
security create-keychain -p "$PASSWORD" "$KEYCHAIN" >&2
security set-keychain-settings -lut 21600 "$KEYCHAIN" >&2
security unlock-keychain -p "$PASSWORD" "$KEYCHAIN" >&2
security import "$DIR/cert.p12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >&2
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" login.keychain-db >&2
# Not `-v`: a self-signed certificate is not "valid" to macOS, only usable.
security find-identity -p codesigning "$KEYCHAIN" | awk '/^ *1\)/ { print $2; exit }'
