#!/usr/bin/env bash
#
# Developer install: builds for this Mac only, signs with your local
# development certificate if you have one, installs into /Applications
# and relaunches.
#
# A stable signing identity matters here: macOS ties the Screen Recording
# permission to the signature, so ad-hoc builds ask for it again every time.
#
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/{print $2; exit}')"
fi
export SIGN_IDENTITY="${SIGN_IDENTITY:--}"
export ARCHS="${ARCHS:-$(uname -m)}"

./scripts/build-app.sh

DEST="/Applications/Syshot.app"
echo "==> Installing to $DEST"
pkill -x syshot 2>/dev/null || true
rm -rf "$DEST"
cp -R build/Syshot.app "$DEST"
open "$DEST"
echo "==> Installed and launched"
