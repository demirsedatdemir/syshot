#!/usr/bin/env bash
#
# Builds build/Syshot.app.
#
#   SIGN_IDENTITY  codesign identity. Default "-" (ad-hoc).
#                  Use "Developer ID Application: …" for a notarizable build.
#   ARCHS          architectures to build. Default "arm64 x86_64" (universal).
#   VERSION        marketing version. Default: contents of ./VERSION.
#   BUILD_NUMBER   bundle version. Default: git commit count.
#
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(cat VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || true)}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
ARCHS="${ARCHS:-arm64 x86_64}"
APP="build/Syshot.app"

arch_flags=()
for arch in $ARCHS; do arch_flags+=(--arch "$arch"); done

echo "==> Compiling Syshot $VERSION ($BUILD_NUMBER) for: $ARCHS"
swift build -c release "${arch_flags[@]}"
BIN="$(swift build -c release "${arch_flags[@]}" --show-bin-path)/syshot"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM records the deployment target as the SDK version, which makes AppKit
# treat the app as built against an old SDK. Record the real SDK instead.
vtool -set-build-version macos 13.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
  -output "$APP/Contents/MacOS/syshot" "$BIN" >/dev/null
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuBarIcon.svg "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
/usr/libexec/PlistBuddy \
  -c "Set :CFBundleShortVersionString $VERSION" \
  -c "Set :CFBundleVersion $BUILD_NUMBER" \
  "$APP/Contents/Info.plist"

echo "==> Signing with: $SIGN_IDENTITY"
sign_flags=(--force --options runtime --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" == "Developer ID"* ]]; then sign_flags+=(--timestamp); fi
codesign "${sign_flags[@]}" "$APP"
codesign --verify --strict "$APP"

echo "==> Built $APP"
