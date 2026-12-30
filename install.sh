#!/usr/bin/env bash
# Installs Parrot, or replaces it with the latest version.
#   curl -fsSL https://raw.githubusercontent.com/DanielShokri/sst-app/main/install.sh | bash
#
# macOS blocks the first launch only of apps that a browser marked as
# downloaded. curl doesn't add that mark, so there is no Open Anyway step.
# Apple hasn't checked the app; this script checks that it carries this
# project's signature before installing it.
#
#   PARROT_INSTALL_DIR   where Parrot.app goes (default: /Applications, or
#                        ~/Applications when that isn't writable)

set -euo pipefail

URL="https://github.com/DanielShokri/sst-app/releases/latest/download/Parrot.zip"
# The requirement macOS ties the app's permissions to (ADR-005).
SIGNED='identifier "io.github.danielshokri.sst-app" and certificate leaf = H"04d113d434aa8da4c40caa821ac0f2d483721091"'

fail() { echo "✗ $*" >&2; exit 1; }

# In a function, so that a download cut short runs nothing.
main() {
    [ "$(uname -s)" = Darwin ] || fail "Parrot runs only on a Mac."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "Parrot needs a Mac with Apple silicon."
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "Parrot needs macOS 14 or later."

    local dir="${PARROT_INSTALL_DIR:-/Applications}"
    [ -n "${PARROT_INSTALL_DIR:-}" ] || [ -w "$dir" ] || dir="$HOME/Applications"
    local app="$dir/Parrot.app"

    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    echo "→ downloading Parrot"
    curl -fsSL "$URL" -o "$TMP/Parrot.zip"
    ditto -x -k "$TMP/Parrot.zip" "$TMP"
    codesign --verify --deep --strict -R="$SIGNED" "$TMP/Parrot.app" \
        || fail "The download isn't signed by this project. Nothing was installed."

    if pgrep -x parrot >/dev/null; then
        echo "→ quitting the running Parrot"
        pkill -x parrot || true
        for _ in $(seq 20); do pgrep -x parrot >/dev/null || break; sleep 0.25; done
    fi

    echo "→ installing to $app"
    mkdir -p "$dir"
    rm -rf "$app"
    ditto "$TMP/Parrot.app" "$app"
    open "$app"
    echo "✓ Parrot $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") is installed. Allow the microphone and Accessibility when it asks."
}

main
