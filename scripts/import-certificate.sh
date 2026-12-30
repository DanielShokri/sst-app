#!/usr/bin/env bash
# Puts a signing certificate in a temporary keychain on a CI machine and
# prints its SHA-1, for PARROT_SIGN_IDENTITY.
#   scripts/import-certificate.sh cert.p12 password
#
# The certificate may be self-signed. macOS then still blocks the first
# launch, as with any app that isn't notarized, but it ties the Microphone and
# Accessibility grants to the certificate, so they survive updates signed with
# the same one.

set -euo pipefail
P12="$1" PASSWORD="$2"
KEYCHAIN="${RUNNER_TEMP:-/tmp}/parrot-signing.keychain-db"
KEYCHAIN_PASSWORD="$(uuidgen)"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >&2
security set-keychain-settings -lut 21600 "$KEYCHAIN" >&2
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >&2
security import "$P12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >&2
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" login.keychain-db >&2
# Not `-v`: a self-signed certificate is not "valid" to macOS, only usable.
security find-identity -p codesigning "$KEYCHAIN" | awk '/^ *1\)/ { print $2; exit }'
