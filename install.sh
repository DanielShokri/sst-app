#!/usr/bin/env bash
# Installs Daber, or replaces it with the latest version.
#   curl -fsSL https://raw.githubusercontent.com/DanielShokri/sst-app/main/install.sh | bash
#
# macOS blocks the first launch only of apps that a browser marked as
# downloaded. curl doesn't add that mark, so there is no Open Anyway step.
# Apple hasn't checked the app; this script checks that it carries this
# project's signature before installing it.
#
#   DABER_INSTALL_DIR   where Daber.app goes (default: /Applications, or
#                        ~/Applications when that isn't writable)

set -euo pipefail

URL="https://github.com/DanielShokri/sst-app/releases/latest/download/Daber.zip"
# The requirement macOS ties the app's permissions to (ADR-005).
SIGNED='identifier "io.github.danielshokri.sst-app" and certificate leaf = H"04d113d434aa8da4c40caa821ac0f2d483721091"'

ID="io.github.danielshokri.sst-app"

fail() { echo "✗ $*" >&2; exit 1; }

# Whether $1 is this app, and not another one with its name.
ours() { [ "$(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null)" = "$ID" ]; }

# Quits and removes the copy at $1.
remove() {
    if pkill -f "^$1/Contents/MacOS/"; then
        echo "→ quitting the running copy"
        for _ in $(seq 20); do pgrep -f "^$1/Contents/MacOS/" >/dev/null || break; sleep 0.25; done
    fi
    rm -rf "$1"
}

# In a function, so that a download cut short runs nothing.
main() {
    [ "$(uname -s)" = Darwin ] || fail "Daber runs only on a Mac."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "Daber needs a Mac with Apple silicon."
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "Daber needs macOS 14 or later."

    local dir="${DABER_INSTALL_DIR:-/Applications}"
    [ -n "${DABER_INSTALL_DIR:-}" ] || [ -w "$dir" ] || dir="$HOME/Applications"
    local app="$dir/Daber.app"
    [ ! -e "$app" ] || ours "$app" || fail "$app is another app. Move it away first."

    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    echo "→ downloading Daber"
    curl -fsSL "$URL" -o "$TMP/Daber.zip"
    ditto -x -k "$TMP/Daber.zip" "$TMP"
    codesign --verify --deep --strict -R="$SIGNED" "$TMP/Daber.app" \
        || fail "The download isn't signed by this project. Nothing was installed."

    echo "→ installing to $app"
    mkdir -p "$dir"
    remove "$app"
    # Daber's name before it was Daber. An update keeps the old file name.
    if ours "$dir/Parrot.app"; then remove "$dir/Parrot.app"; fi
    ditto "$TMP/Daber.app" "$app"
    open "$app"
    echo "✓ Daber $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") is installed. Allow the microphone and Accessibility when it asks."
}

main
