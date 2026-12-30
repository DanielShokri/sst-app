#!/usr/bin/env bash
# Zips a signed Parrot.app and writes the signed appcast that offers it as an
# update: <out>/Parrot-<version>.zip and <out>/appcast.xml.
#   scripts/make-appcast.sh Parrot.app sparkle.key download-url out
#
# The appcast holds only this version; every installed app reads the latest.

set -euo pipefail
APP="$1" KEY="$2" URL="${3%/}/" OUT="$4"
cd "$(dirname "$0")/.."
SPARKLE_BIN=.build/artifacts/sparkle/Sparkle/bin
VERSION="$(plutil -extract CFBundleVersion raw "$APP/Contents/Info.plist")"
ZIP="$OUT/Parrot-$VERSION.zip"

mkdir -p "$OUT"
ditto -c -k --keepParent "$APP" "$ZIP"
"$SPARKLE_BIN/generate_appcast" --ed-key-file "$KEY" --download-url-prefix "$URL" --maximum-versions 1 "$OUT"
# Read back what was written: the archive's signature and the feed's own.
SIGNATURE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$OUT/appcast.xml" | head -1)"
"$SPARKLE_BIN/sign_update" --ed-key-file "$KEY" --verify "$ZIP" "$SIGNATURE"
"$SPARKLE_BIN/sign_update" --ed-key-file "$KEY" --verify "$OUT/appcast.xml"
