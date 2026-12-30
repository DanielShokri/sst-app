#!/usr/bin/env bash
# Rebuilds Vendor/CTinyASR.xcframework from tinyasr's source.
#   scripts/build-tinyasr.sh
#
# Only needed to move to a newer tinyasr: the built library is checked in, so
# building Parrot needs no Rust. Needs git and cargo with the
# aarch64-apple-darwin target (rustup target add aarch64-apple-darwin).
# After changing REVISION, update TinyASRFile (revision, checksums) too: the
# library and the model files must match.

set -euo pipefail
cd "$(dirname "$0")/.."

REVISION=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
TARGET=aarch64-apple-darwin
DEST=Vendor/CTinyASR.xcframework/macos-arm64

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Sources only: the repository also holds over a gigabyte of models.
git clone -q --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git "$WORK/tinyasr"
git -C "$WORK/tinyasr" checkout -q "$REVISION" -- src include Cargo.toml README.md LICENSE

cargo build --release --features c-api --target "$TARGET" --manifest-path "$WORK/tinyasr/Cargo.toml"
cp "$WORK/tinyasr/target/$TARGET/release/libtinyasr.a" "$DEST/libtinyasr.a"
cp "$WORK/tinyasr/include/tinyasr.h" "$WORK/tinyasr/include/tinylid.h" "$DEST/Headers/"
cp "$WORK/tinyasr/LICENSE" Vendor/tinyasr-LICENSE
echo "✓ $DEST/libtinyasr.a from $REVISION"
