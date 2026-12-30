#!/usr/bin/env bash
# Runs a real update on a CI machine: installs the first release's source as
# version 1.0.0, serves this one as 1.0.1 from this machine, and waits for the
# running app to replace and reopen itself. The first release was called
# Parrot, so this covers the new name, and moving the user's files, too. An
# update keeps the app's file name.
# Uses a throwaway certificate and update key.
#   scripts/test-update.sh

set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
PORT=8123
OLD_SOURCE="$WORK/v1.0.1"
APP="$HOME/Applications/Parrot.app"
LOG="$HOME/Library/Logs/daber"
CONFIG="$HOME/.config"
SUPPORT="$HOME/Library/Application Support"

version() { plutil -extract CFBundleVersion raw "$1/Contents/Info.plist"; }
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^[# ]*designated => //p'; }

scripts/make-certificate.sh "$WORK"
export DABER_SIGN_IDENTITY="$(scripts/import-certificate.sh "$WORK")"
openssl rand -base64 32 > "$WORK/sparkle.key"
export DABER_UPDATE_KEY="$(swift scripts/update-public-key.swift < "$WORK/sparkle.key")"
export DABER_FEED_URL="http://localhost:$PORT/appcast.xml"
DABER_BUILD_DIR="$WORK/1.0.1" scripts/build-app.sh 1.0.1
git fetch -q --depth 1 origin tag v1.0.1
git worktree add -q "$OLD_SOURCE" v1.0.1
PARROT_SIGN_IDENTITY="$DABER_SIGN_IDENTITY" PARROT_UPDATE_KEY="$DABER_UPDATE_KEY" PARROT_FEED_URL="$DABER_FEED_URL" \
    PARROT_BUILD_DIR="$WORK/1.0.0" "$OLD_SOURCE/scripts/build-app.sh" 1.0.0

# macOS keeps an app's permissions while it satisfies the requirement of the
# app they were given to.
OLD="$(requirement "$WORK/1.0.0/Parrot.app")"
echo "→ $OLD"
case "$OLD" in *certificate*) ;; *) echo "the identity isn't tied to the certificate"; exit 1 ;; esac
codesign --verify --verbose -R="$OLD" "$WORK/1.0.1/Daber.app"

scripts/make-appcast.sh "$WORK/1.0.1/Daber.app" "$WORK/sparkle.key" "http://localhost:$PORT" "$WORK/feed"
python3 -m http.server "$PORT" --directory "$WORK/feed" > "$WORK/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER; pkill -f "^$APP/" || true' EXIT

mkdir -p "$HOME/Applications"
rm -rf "$APP"
ditto "$WORK/1.0.0/Parrot.app" "$APP"
rm -rf "$CONFIG/parrot" "$CONFIG/daber" "$SUPPORT/parrot" "$SUPPORT/daber"
mkdir -p "$CONFIG/parrot" "$SUPPORT/parrot/models/tinyasr"
echo '{"hotkey": {"mode": "hold"}}' > "$CONFIG/parrot/settings.json"
open "$APP"
for _ in $(seq 60); do
    sleep 2
    if [ "$(version "$APP" 2>/dev/null)" = 1.0.1 ] && grep -qs "Daber 1.0.1 starting" "$LOG"/*; then
        codesign --verify --deep --strict -R="$OLD" "$APP"
        grep -q hold "$CONFIG/daber/settings.json"
        [ -d "$SUPPORT/daber/models/tinyasr" ]
        [ ! -e "$CONFIG/parrot" ]
        [ ! -e "$SUPPORT/parrot" ]
        echo "✓ Parrot 1.0.0 updated itself to Daber 1.0.1, kept its settings and reopened"
        exit 0
    fi
done
echo "✗ still $(version "$APP") after 2 minutes"
cat "$LOG"/* "$HOME/Library/Logs/parrot"/* "$WORK/server.log" || true
log show --last 3m --style compact --predicate 'subsystem CONTAINS "sparkle" OR process == "Autoupdate"' | tail -40 || true
exit 1
