#!/usr/bin/env bash
# Compile-on-demand wrapper for helpers/window_state.swift.
# Read-only: prints the frontmost app and TodayFocus/WeChat window metadata.
#
# Usage: window_state.sh [--all] [--json]

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SOURCE="$ROOT/Tools/wechat-bugfix-verify/helpers/window_state.swift"
CACHE_BASE="$TMPDIR"
if [ -z "$CACHE_BASE" ]; then
  CACHE_BASE="/tmp"
fi
CACHE_DIR="$CACHE_BASE/todayfocus-qa"
BIN="$CACHE_DIR/window_state"
mkdir -p "$CACHE_DIR"

if [ ! -x "$BIN" ] || [ "$SOURCE" -nt "$BIN" ]; then
  echo "==> compiling window_state helper (once)" >&2
  if ! xcrun swiftc -O -swift-version 5 "$SOURCE" -o "$BIN"; then
    echo "ERROR: swiftc failed to compile $SOURCE" >&2
    exit 1
  fi
fi

exec "$BIN" "$@"
