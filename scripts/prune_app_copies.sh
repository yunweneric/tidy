#!/bin/bash
# Leaves exactly two copies of Tidy on this Mac:
#
#   /Applications/Tidy.app                                 the installed release
#   build/macos/Build/Products/Debug-dev/Tidy Dev.app     the debug build
#
# Every other Tidy*.app — a Release build left over from packaging, older
# flavors, stray build folders, a Tidy Dev copied into /Applications — is
# deleted and unregistered from Launch Services, so Spotlight and Launchpad
# stop listing duplicates. Run by scripts/build_debug.sh and scripts/release.sh;
# safe to run on its own.
#
# Usage: scripts/prune_app_copies.sh [--unregister-only PATH]...
#   --unregister-only PATH   keep PATH on disk but take it out of Launch
#                            Services (release.sh uses this to keep a failed
#                            release's build for a --skip-build retry)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEEP_RELEASE="/Applications/Tidy.app"
KEEP_DEBUG="$ROOT/build/macos/Build/Products/Debug-dev/Tidy Dev.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

UNREGISTER_ONLY=()
while [ $# -gt 0 ]; do
  case "$1" in
    --unregister-only)
      p="${2:?--unregister-only needs a path}"
      # Absolute, so it compares equal to what mdfind and find print.
      [ "${p#/}" = "$p" ] && p="$ROOT/$p"
      UNREGISTER_ONLY+=("$p")
      shift
      ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

is_kept() {
  [ "$1" = "$KEEP_RELEASE" ] || [ "$1" = "$KEEP_DEBUG" ]
}

is_unregister_only() {
  local p
  for p in ${UNREGISTER_ONLY[@]+"${UNREGISTER_ONLY[@]}"}; do
    [ "$1" = "$p" ] && return 0
  done
  return 1
}

# Every Tidy bundle Spotlight knows about, plus the usual places in case
# Spotlight has not indexed them yet.
candidates() {
  mdfind "kMDItemCFBundleIdentifier == 'com.yunweneric.tidy*'" 2>/dev/null || true
  find "$ROOT/build" -maxdepth 6 -name "Tidy*.app" -type d -prune 2>/dev/null || true
  for a in /Applications/Tidy*.app "$HOME"/Applications/Tidy*.app; do
    [ -d "$a" ] && echo "$a"
  done
  return 0
}

removed=0
while IFS= read -r app; do
  [ -z "$app" ] && continue
  [ -d "$app" ] || continue
  is_kept "$app" && continue
  # Never touch bundles outside this repo's build folder or the Applications
  # folders — an archive, a mounted DMG, a copy someone put elsewhere.
  case "$app" in
    "$ROOT"/build/*|/Applications/*|"$HOME"/Applications/*) ;;
    *) continue ;;
  esac
  "$LSREGISTER" -u "$app" >/dev/null 2>&1 || true
  if is_unregister_only "$app"; then
    echo "Kept on disk, unregistered: $app"
    continue
  fi
  rm -rf "$app"
  echo "Removed: $app"
  removed=$((removed + 1))
done < <(candidates | sort -u)

# Separate derived-data folders from earlier one-off builds.
for dir in "$ROOT"/build/macos-*; do
  [ -d "$dir" ] || continue
  rm -rf "$dir"
  echo "Removed: $dir"
done

# Launch Services can keep listing a bundle after it is deleted, which is what
# makes Spotlight and Launchpad show ghosts. Forget every registered Tidy that
# is not one of the two.
while IFS= read -r stale; do
  [ -z "$stale" ] && continue
  is_kept "$stale" && continue
  "$LSREGISTER" -u "$stale" >/dev/null 2>&1 || true
  echo "Unregistered: $stale"
done < <("$LSREGISTER" -dump 2>/dev/null \
  | sed -n 's/^path: *\(.*Tidy[^/]*\.app\) (0x[0-9a-f]*)$/\1/p' | sort -u)
"$LSREGISTER" -gc >/dev/null 2>&1 || true

for keep in "$KEEP_RELEASE" "$KEEP_DEBUG"; do
  [ -d "$keep" ] && "$LSREGISTER" -f "$keep" >/dev/null 2>&1 || true
done

echo "Removed $removed extra copies of Tidy. Left:"
for keep in "$KEEP_RELEASE" "$KEEP_DEBUG"; do
  [ -d "$keep" ] && echo "  $keep"
done
exit 0
