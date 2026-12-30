#!/usr/bin/env bash
# Runs a real update on a CI machine: installs version 1.0.0, serves 1.0.1 from
# this machine, and waits for the running app to replace and reopen itself.
# Uses a throwaway certificate and update key.
#   scripts/test-update.sh

set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
PORT=8123
APP="$HOME/Applications/Parrot.app"
LOG="$HOME/Library/Logs/parrot"

version() { plutil -extract CFBundleVersion raw "$1/Contents/Info.plist"; }
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^[# ]*designated => //p'; }

scripts/make-certificate.sh "$WORK"
export PARROT_SIGN_IDENTITY="$(scripts/import-certificate.sh "$WORK")"
openssl rand -base64 32 > "$WORK/sparkle.key"
export PARROT_UPDATE_KEY="$(swift scripts/update-public-key.swift < "$WORK/sparkle.key")"
export PARROT_FEED_URL="http://localhost:$PORT/appcast.xml"
for v in 1.0.0 1.0.1; do PARROT_BUILD_DIR="$WORK/$v" scripts/build-app.sh "$v"; done

# macOS keeps an app's permissions while it satisfies the requirement of the
# app they were given to.
OLD="$(requirement "$WORK/1.0.0/Parrot.app")"
echo "→ $OLD"
case "$OLD" in *certificate*) ;; *) echo "the identity isn't tied to the certificate"; exit 1 ;; esac
codesign --verify --verbose -R="$OLD" "$WORK/1.0.1/Parrot.app"

scripts/make-appcast.sh "$WORK/1.0.1/Parrot.app" "$WORK/sparkle.key" "http://localhost:$PORT" "$WORK/feed"
python3 -m http.server "$PORT" --directory "$WORK/feed" > "$WORK/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER; pkill -x parrot || true' EXIT

mkdir -p "$HOME/Applications"
rm -rf "$APP"
ditto "$WORK/1.0.0/Parrot.app" "$APP"
open "$APP"
for _ in $(seq 60); do
    sleep 2
    if [ "$(version "$APP" 2>/dev/null)" = 1.0.1 ] && grep -qs "Parrot 1.0.1 starting" "$LOG"/*; then
        codesign --verify --deep --strict -R="$OLD" "$APP"
        echo "✓ 1.0.0 updated itself to 1.0.1 and reopened"
        exit 0
    fi
done
echo "✗ still $(version "$APP") after 2 minutes"
cat "$LOG"/* "$WORK/server.log" || true
log show --last 3m --style compact --predicate 'subsystem CONTAINS "sparkle" OR process == "Autoupdate"' | tail -40 || true
exit 1
