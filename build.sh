#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${ROOT}/Roku Remote.app"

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

swiftc -O \
  -module-cache-path "${TMPDIR:-/tmp}/swift-module-cache" \
  -o "${APP}/Contents/MacOS/Roku Remote" \
  "${ROOT}/macos/RokuRemote.swift" \
  -framework AppKit -framework WebKit -framework Foundation

codesign --force --deep --sign - "$APP"
echo "Built ${APP}"
