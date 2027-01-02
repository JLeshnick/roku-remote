#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${ROOT}/Roku Remote.app"
UNIVERSAL=0
if [[ "${1:-}" == "--universal" ]]; then
  UNIVERSAL=1
fi

rm -rf "$APP"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

cp "${ROOT}/macos/Info.plist" "${APP}/Contents/Info.plist"
cp "${ROOT}/index.html" "${APP}/Contents/Resources/index.html"
cp "${ROOT}/manifest.webmanifest" "${APP}/Contents/Resources/manifest.webmanifest"
mkdir -p "${APP}/Contents/Resources/assets/fonts" "${APP}/Contents/Resources/assets/icons"
cp "${ROOT}/assets/fonts/"*.woff2 "${APP}/Contents/Resources/assets/fonts/"
cp "${ROOT}/assets/icons/"* "${APP}/Contents/Resources/assets/icons/"

if [ -f "${ROOT}/macos/AppIcon.icns" ]; then
  cp "${ROOT}/macos/AppIcon.icns" "${APP}/Contents/Resources/AppIcon.icns"
fi

if [ -f "${ROOT}/config.local.json" ]; then
  cp "${ROOT}/config.local.json" "${APP}/Contents/Resources/config.local.json"
fi

CACHE="${TMPDIR:-/tmp}/swift-module-cache"
BIN="${APP}/Contents/MacOS/Roku Remote"
if [[ "$UNIVERSAL" -eq 1 ]]; then
  TMP_BIN="$(mktemp -d "${TMPDIR:-/tmp}/roku-universal-XXXXXX")"
  trap 'rm -rf "$TMP_BIN"' EXIT
  swiftc -O -target arm64-apple-macos12.0 -module-cache-path "$CACHE" \
    -o "${TMP_BIN}/arm64" "${ROOT}/macos/RokuRemote.swift" \
    -framework AppKit -framework WebKit -framework Foundation
  swiftc -O -target x86_64-apple-macos12.0 -module-cache-path "$CACHE" \
    -o "${TMP_BIN}/x86_64" "${ROOT}/macos/RokuRemote.swift" \
    -framework AppKit -framework WebKit -framework Foundation
  lipo -create -output "$BIN" "${TMP_BIN}/arm64" "${TMP_BIN}/x86_64"
else
  swiftc -O -module-cache-path "$CACHE" \
    -o "$BIN" "${ROOT}/macos/RokuRemote.swift" \
    -framework AppKit -framework WebKit -framework Foundation
fi

codesign --force --deep --sign - "$APP"
echo "Built ${APP}"
