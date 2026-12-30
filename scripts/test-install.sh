#!/usr/bin/env bash
# Installs the published app on a CI machine with install.sh and with Homebrew,
# and checks that macOS doesn't hold its first launch.
#   scripts/test-install.sh

set -euo pipefail
cd "$(dirname "$0")/.."
APP=/Applications/Parrot.app

opens() {
    if xattr -r "$APP" | grep -q com.apple.quarantine; then echo "✗ $1: marked as downloaded"; exit 1; fi
    [ "${2:-}" = running ] || open "$APP"
    for _ in $(seq 30); do
        if pgrep -f "^$APP/Contents/MacOS/parrot" >/dev/null; then echo "✓ $1: Parrot opens"; return; fi
        sleep 1
    done
    echo "✗ $1: Parrot didn't start"; exit 1
}

bash < install.sh
opens "install.sh" running
bash < install.sh
opens "install.sh over a running copy" running
pkill -x parrot; rm -rf "$APP"

# The tap as it will be after this change is merged.
TAP="$(mktemp -d)"
git init -q -b main "$TAP"
cp -R Casks "$TAP/"
git -C "$TAP" add .
git -C "$TAP" -c user.name=ci -c user.email=ci@localhost commit -qm tap
brew tap danielshokri/parrot "$TAP"
brew install --cask danielshokri/parrot/parrot
opens "Homebrew"
brew uninstall --cask danielshokri/parrot/parrot
[ ! -e "$APP" ] || { echo "✗ Homebrew left the app behind"; exit 1; }
echo "✓ Homebrew: uninstalled"
