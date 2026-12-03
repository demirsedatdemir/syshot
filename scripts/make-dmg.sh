#!/usr/bin/env bash
#
# Builds build/Syshot-<version>.dmg: a disk image with the app next to a
# shortcut to /Applications, ready to drag across.
#
# Runs scripts/build-app.sh first; see that script for SIGN_IDENTITY etc.
#
#   NOTARY_PROFILE  optional `notarytool` keychain profile. When set (and the
#                   app is signed with a Developer ID), the DMG is notarized
#                   and stapled.
#
# Uses dmgbuild (https://dmgbuild.readthedocs.io), installed into build/.venv
# on first run. It writes the Finder layout directly, so no Finder window
# pops up and it also works on a headless CI machine.
#
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(cat VERSION)}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
DMG="build/Syshot-$VERSION.dmg"
VENV="build/.venv"

./scripts/build-app.sh

if [[ ! -x "$VENV/bin/dmgbuild" ]]; then
  echo "==> Installing dmgbuild into $VENV"
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install --quiet "dmgbuild>=1.6,<2"
fi

echo "==> Building $DMG"
rm -f "$DMG"
"$VENV/bin/dmgbuild" -s scripts/dmg-settings.py \
  -D app="build/Syshot.app" \
  -D icon="Resources/AppIcon.icns" \
  "Syshot" "$DMG"

if [[ "$SIGN_IDENTITY" != "-" ]]; then
  codesign --force --sign "$SIGN_IDENTITY" "$DMG"
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Notarizing (this can take a few minutes)"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi

echo "==> Done: $DMG"
shasum -a 256 "$DMG"
