#!/bin/bash
# Builds the debug app and leaves exactly two copies of Tidy on this Mac:
#
#   /Applications/Tidy.app                                  the installed release
#   build/macos/Build/Products/Debug-dev/Tidy Dev.app      this debug build
#
# Every other Tidy*.app is deleted and unregistered from Launch Services by
# scripts/prune_app_copies.sh, so Spotlight and Launchpad stop listing
# duplicates.
#
# `flutter build macos` is unreliable on this machine, so this drives
# xcodebuild directly, the same way the Flutter tool would. The deployment
# target is raised to 12.0 because the current Xcode no longer builds for the
# 10.15/11.0 the Pods and Runner projects still declare.
#
# Usage: scripts/build_debug.sh [--launch]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DERIVED="$ROOT/build/macos"
CONFIG="Debug-dev"
SCHEME="dev"
APP="$DERIVED/Build/Products/$CONFIG/Tidy Dev.app"
LOG="$DERIVED/build_debug.log"

mkdir -p "$DERIVED"
echo "Building $SCHEME ($CONFIG)…"
if ! xcrun xcodebuild \
  -workspace macos/Runner.xcworkspace \
  -scheme "$SCHEME" \
  -configuration "$CONFIG" \
  -derivedDataPath "$DERIVED" \
  -destination "platform=macOS,arch=$(uname -m)" \
  OBJROOT="$DERIVED/Build/Intermediates.noindex" \
  SYMROOT="$DERIVED/Build/Products" \
  COMPILER_INDEX_STORE_ENABLE=NO \
  MACOSX_DEPLOYMENT_TARGET=12.0 \
  build >"$LOG" 2>&1; then
  grep -E "error:|\*\* BUILD" "$LOG" | sort -u | head -40
  echo "Build failed — full log: $LOG"
  exit 1
fi
echo "Built: $APP"

"$ROOT/scripts/prune_app_copies.sh"

if [ "${1:-}" = "--launch" ]; then
  open "$APP"
fi
