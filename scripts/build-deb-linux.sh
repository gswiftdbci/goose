#!/usr/bin/env bash
# Build a fork .deb (+ portable zip) of the goose Linux desktop.
#
# Stamps a provenance suffix onto ui/desktop/package.json for the build only, so the
# resulting package version differs from upstream's identically-numbered .deb. Without
# this the fork package is "goose 1.64.0" and upstream's is "goose 1.64.0": dpkg cannot
# tell them apart and an explicit install of upstream's file silently replaces ours.
#
#   scripts/build-deb-linux.sh                 # -> 1.64.0+fork1
#   scripts/build-deb-linux.sh +fork2          # custom suffix
#   FORK_VARIANT=vulkan scripts/build-deb-linux.sh
#
# Expects the engine already staged at ui/desktop/src/bin/goose (CI steps 345-349 of
# .github/workflows/build-cli-linux.yml), which is what --features-less `cargo build
# --release -p goose-cli --bin goose` produces for the standard variant.
set -euo pipefail

STAMP="${1:-+fork1}"
VARIANT="${FORK_VARIANT:-standard}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP="$ROOT/ui/desktop"
PKG="$DESKTOP/package.json"

cd "$DESKTOP"

BASE="$(node -p "require('./package.json').version")"
STAMPED="${BASE}${STAMP}"

if [ ! -x "src/bin/goose" ]; then
  echo "FATAL: src/bin/goose missing or not executable." >&2
  echo "       Build the engine and stage it first, or the deb ships with no backend." >&2
  exit 1
fi

restore_version() { git -C "$ROOT" checkout -- ui/desktop/package.json; }
trap restore_version EXIT

npm pkg set version="$STAMPED"
echo "package version: $BASE -> $STAMPED (restored on exit)"
"src/bin/goose" --version

# --targets keeps this runnable on a box without rpmbuild/flatpak-builder. Invoked directly
# rather than via `pnpm run make` because pnpm forwards the `--targets` list unreliably, and a
# stray maker (rpm/flatpak) aborts the whole run after the expensive package step.
ELECTRON_ARCH=x64 GOOSE_DESKTOP_LINUX_VARIANT="$VARIANT" \
  pnpm run build-goose-acp-client
ELECTRON_ARCH=x64 GOOSE_DESKTOP_LINUX_VARIANT="$VARIANT" \
  pnpm run i18n:compile
rm -rf out/make
ELECTRON_ARCH=x64 GOOSE_DESKTOP_LINUX_VARIANT="$VARIANT" \
  pnpm exec electron-forge make --platform=linux --arch=x64 \
  --targets=@electron-forge/maker-deb,@electron-forge/maker-zip

echo
echo "=== artifacts ==="
find out/make/deb out/make/zip -name '*.deb' -o -name '*.zip' | while read -r f; do
  printf '%s  %s\n' "$(sha256sum "$f" | cut -c1-16)" "$f"
done
echo
echo "=== package metadata ==="
dpkg-deb -I "$(find out/make/deb -name '*.deb' | head -1)" | sed -n '1,14p'
