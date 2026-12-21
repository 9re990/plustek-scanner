#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/OpticFilm Scan.app"
MACOS="$APP/Contents/MacOS"
RESOURCES="$APP/Contents/Resources"

rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"

swiftc -parse-as-library \
  -O \
  -sdk "$(xcrun --show-sdk-path)" \
  -target arm64-apple-macos14.0 \
  -framework SwiftUI \
  -framework AppKit \
  -framework UniformTypeIdentifiers \
  "$ROOT/Sources/OpticFilmScanApp.swift" \
  "$ROOT/Sources/ContentView.swift" \
  "$ROOT/Sources/ScannerService.swift" \
  -o "$MACOS/OpticFilmScan"

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/app icon.icns" "$RESOURCES/AppIcon.icns"
chmod +x "$MACOS/OpticFilmScan"

echo "Built $APP"
