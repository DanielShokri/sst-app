#!/usr/bin/env bash
# Installs a built Daber.app on a CI machine with install.sh and with
# Homebrew, and checks that macOS doesn't hold its first launch.
#   scripts/test-install.sh build/Daber.app
#
# Both normally download the latest release and install.sh checks its
# certificate; here they get this app from this machine instead.

set -euo pipefail
BUILT="$(cd "$1" && pwd)"
cd "$(dirname "$0")/.."
APP=/Applications/Daber.app
OLD=/Applications/Parrot.app
PORT=8124
RELEASE="https://github.com/DanielShokri/sst-app/releases/latest/download"
WORK="$(mktemp -d)"

opens() {
    if xattr -r "$APP" | grep -q com.apple.quarantine; then echo "✗ $1: marked as downloaded"; exit 1; fi
    [ "${2:-}" = running ] || open "$APP"
    for _ in $(seq 30); do
        if pgrep -f "^$APP/Contents/MacOS/daber" >/dev/null; then echo "✓ $1: Daber opens"; return; fi
        sleep 1
    done
    echo "✗ $1: Daber didn't start"; exit 1
}

mkdir "$WORK/www"
ditto -c -k --keepParent "$BUILT" "$WORK/www/Daber.zip"
# Bound to 127.0.0.1: on any address, the server first looks up the machine's
# own name, which can take minutes.
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/www" >/dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER; pkill -f "^$APP/" || true' EXIT
curl -fsS --retry 20 --retry-delay 1 --retry-connrefused -o /dev/null "http://127.0.0.1:$PORT/Daber.zip"

grep -q 'certificate leaf = H"[0-9a-f]\{40\}"' install.sh
sed -e "s|$RELEASE|http://127.0.0.1:$PORT|" -e 's| and certificate leaf = H"[0-9a-f]*"||' install.sh > "$WORK/install.sh"
grep -q "127.0.0.1" "$WORK/install.sh"

ditto "$BUILT" "$OLD"
bash < "$WORK/install.sh"
opens "install.sh" running
[ ! -e "$OLD" ] || { echo "✗ install.sh left Parrot.app behind"; exit 1; }
bash < "$WORK/install.sh"
opens "install.sh over a running copy" running
sed -i '' 's|identifier "[^"]*"|identifier "someone.else"|' "$WORK/install.sh"
if bash < "$WORK/install.sh"; then echo "✗ install.sh accepted another app"; exit 1; fi
opens "install.sh refused another signature" running
pkill -f "^$APP/"; sleep 1; rm -rf "$APP"

# The tap as it will be after this change is merged.
git init -q -b main "$WORK/tap"
cp -R Casks "$WORK/tap/"
sed -i '' "s|$RELEASE|http://127.0.0.1:$PORT|" "$WORK/tap/Casks/daber.rb"
git -C "$WORK/tap" add .
git -C "$WORK/tap" -c user.name=ci -c user.email=ci@localhost commit -qm tap
brew tap danielshokri/daber "$WORK/tap"
brew install --cask danielshokri/daber/daber
opens "Homebrew"
brew uninstall --cask danielshokri/daber/daber
[ ! -e "$APP" ] || { echo "✗ Homebrew left the app behind"; exit 1; }
echo "✓ Homebrew: uninstalled"
