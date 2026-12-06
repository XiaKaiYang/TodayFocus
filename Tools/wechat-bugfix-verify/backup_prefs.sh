#!/usr/bin/env bash
# Export the TodayFocus UserDefaults domain to a timestamped evidence plist.
#
# READ-ONLY with respect to the app and its data: it only calls "defaults export".
# PRIVACY: the exported plist contains account tokens / user data. Files are chmod 600
# and the evidence directory is git-ignored; never paste plist contents in reports.
#
# Usage: backup_prefs.sh [--dir DIR] [--label LABEL] [--bundle ID] [--quiet]
#   --dir     evidence directory (default: Tools/wechat-bugfix-verify/evidence)
#   --label   filename label (default: before) -> prefs-<label>-<stamp>.plist
#   --bundle  UserDefaults domain (default: com.example.FocusSession)
#   --quiet   suppress diagnostics
#
# Prints the exported plist path on stdout (diagnostics go to stderr).

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLE_ID="com.example.FocusSession"
EVIDENCE_DIR="$ROOT/Tools/wechat-bugfix-verify/evidence"
LABEL="before"
QUIET=0

while [ $# -gt 0 ]; do
  case "$1" in
    --dir)
      EVIDENCE_DIR="$2"
      shift 2
      ;;
    --label)
      LABEL="$2"
      shift 2
      ;;
    --bundle)
      BUNDLE_ID="$2"
      shift 2
      ;;
    --quiet)
      QUIET=1
      shift
      ;;
    -h|--help)
      sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$EVIDENCE_DIR"
chmod 700 "$EVIDENCE_DIR" 2>/dev/null || true
OUT="$EVIDENCE_DIR/prefs-$LABEL-$STAMP.plist"
ERR="$OUT.err"

if ! defaults export "$BUNDLE_ID" "$OUT" 2>"$ERR"; then
  echo "ERROR: defaults export '$BUNDLE_ID' failed:" >&2
  cat "$ERR" >&2
  rm -f "$ERR"
  exit 1
fi
rm -f "$ERR"

if [ ! -s "$OUT" ]; then
  echo "ERROR: exported plist is empty: $OUT" >&2
  exit 1
fi
chmod 600 "$OUT"
if ! plutil -lint "$OUT" >/dev/null 2>&1; then
  echo "ERROR: plutil -lint rejected exported plist: $OUT" >&2
  exit 1
fi

KEY_COUNT="$(plutil -convert xml1 -o - "$OUT" 2>/dev/null | grep -c '<key>')"
if [ "$QUIET" -eq 0 ]; then
  echo "==> exported prefs '$BUNDLE_ID' -> $OUT ($KEY_COUNT keys, chmod 600)" >&2
fi
printf '%s\n' "$OUT"
