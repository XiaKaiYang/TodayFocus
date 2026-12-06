#!/usr/bin/env bash
# One-shot Phase 2 for the WeChat junk-todo fix:
#   1. xcodegen generate + focused tests (WeChatBriefingCardTests + WeChatCaptureQualityTests)
#   2. Tools/build-release.sh exactly as-is (Release rebuild + replace /Applications app + adhoc sign)
#   3. normal launch + final user-visible assertions (no junk WeChat card, capture empty, no crash)
#
# Evidence is written to Tools/wechat-bugfix-verify/evidence/final-<label>/.
# Run this as a background job: it takes several minutes (tests + Release build).
#
# Usage: run_phase2.sh [--label LABEL] [--skip-tests] [--settle SECONDS] [--dry-run]
#   --label       evidence dir suffix (default: timestamp)
#   --skip-tests  skip the focused-test step (install + verify only)
#   --settle      seconds to wait after the normal launch (default: 12)
#   --dry-run     print the plan and exit without building/installing
#
# Exit code 0 iff tests pass, install succeeds and every final assertion passes.

set -uo pipefail

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
APP_PATH="/Applications/TodayFocus.app"
DUMP_PATH="$ROOT/tmp/wechat-ocr-dump.json"
DUMP_STATE="$SELF_DIR/dump_state.py"
WINDOW_STATE="$SELF_DIR/window_state.sh"
EVIDENCE_ROOT="$SELF_DIR/evidence"

STAMP="$(date +%Y%m%d-%H%M%S)"
LABEL="$STAMP"
SKIP_TESTS=0
SETTLE=12
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --label)
      LABEL="$2"
      shift 2
      ;;
    --skip-tests)
      SKIP_TESTS=1
      shift
      ;;
    --settle)
      SETTLE="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

EVID="$EVIDENCE_ROOT/final-$LABEL"
LOG="$EVID/phase2.log"
TESTS_EVID="$EVIDENCE_ROOT/tests-$LABEL"

mkdir -p "$EVID"
chmod 700 "$EVID" 2>/dev/null || true
: > "$LOG"

FAILED=0

say() {
  printf '%s\n' "$*" | tee -a "$LOG"
}

fail() {
  FAILED=$((FAILED + 1))
  say "FAIL: $*"
}

if [ "$DRY_RUN" -eq 1 ]; then
  say "DRY RUN - no build/install/launch. Evidence dir would be: $EVID"
  say "  step 0: provenance + pre-install snapshot (app info, prefs, decoded feeds, window state)"
  say "  step 1: xcodegen generate + focused tests (both WeChat suites, expect 10 + 23 tests)"
  if [ "$SKIP_TESTS" -eq 1 ]; then
    say "          (skipped via --skip-tests)"
  fi
  say "  step 2: Tools/build-release.sh (Release arm64, replace $APP_PATH, adhoc sign)"
  say "  step 3: verify_final_state.sh --label $LABEL --settle $SETTLE (normal launch + final assertions)"
  exit 0
fi

record_app_info() {
  local out="$1"
  {
    echo "recordedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "appPath=$APP_PATH"
    if [ -x "$APP_PATH/Contents/MacOS/TodayFocus" ]; then
      echo "binarySha256=$(shasum -a 256 "$APP_PATH/Contents/MacOS/TodayFocus" | awk '{print $1}')"
      echo "binarySize=$(stat -f %z "$APP_PATH/Contents/MacOS/TodayFocus")"
      echo "bundleMtime=$(stat -f %Sm "$APP_PATH")"
      echo "shortVersion=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist" 2>/dev/null)"
      echo "runningPid=$(pgrep -x TodayFocus | head -1)"
      echo "--- codesign ---"
      codesign -dv "$APP_PATH" 2>&1 | head -12
    else
      echo "ERROR: $APP_PATH missing"
    fi
  } > "$out"
}

say "=== Phase 2 one-shot: tests -> build/install -> final verification ==="
say "startedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
say "evidenceDir=$EVID"
say "app=$APP_PATH"
say "settle=$SETTLE seconds"

if pgrep -f "xcodebuild" >/dev/null 2>&1; then
  say "ERROR: another xcodebuild is already running; aborting to avoid DerivedData conflicts"
  exit 2
fi
if pgrep -x TodayFocus >/dev/null 2>&1; then
  say "INFO: TodayFocus currently running (pid $(pgrep -x TodayFocus | head -1)); build-release.sh will quit it during install"
fi

say ""
say "STEP 0/3: provenance + pre-install snapshot"
{
  echo "date=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "repo=$ROOT"
  echo "gitHead=$(git -C "$ROOT" rev-parse HEAD 2>/dev/null)"
  echo "--- git status --short (first 60 lines) ---"
  git -C "$ROOT" status --short 2>/dev/null | head -60
} > "$EVID/provenance.txt" 2>&1
record_app_info "$EVID/app-info-pre-install.txt"
say "pre-install app: $(grep -E 'binarySha256|binarySize' "$EVID/app-info-pre-install.txt" | tr '\n' ' ')"

PREFS_PRE=""
if PREFS_PRE="$(bash "$SELF_DIR/backup_prefs.sh" --dir "$EVID" --label pre-install --quiet)"; then
  say "pre-install prefs: $PREFS_PRE"
  python3 "$DUMP_STATE" --prefs "$PREFS_PRE" --json-out "$EVID/state-pre-install.json" >>"$LOG" 2>&1
else
  say "WARN: pre-install prefs snapshot failed"
fi
bash "$WINDOW_STATE" --all --json > "$EVID/window-state-pre-install.json" 2>&1 || true
if [ -s "$DUMP_PATH" ]; then
  cp "$DUMP_PATH" "$EVID/pre-existing-ocr-dump.json"
  chmod 600 "$EVID/pre-existing-ocr-dump.json"
  say "preserved pre-existing OCR dump: $EVID/pre-existing-ocr-dump.json"
fi

if [ "$SKIP_TESTS" -eq 0 ]; then
  say ""
  say "STEP 1/3: xcodegen generate + focused tests (both WeChat suites)"
  if bash "$SELF_DIR/run_focused_tests.sh" --label "$LABEL" >>"$LOG" 2>&1; then
    say "STEP 1/3 RESULT: PASS"
  else
    fail "focused tests FAILED - aborting before install"
    say "see: $TESTS_EVID/xcodebuild.log"
    grep -E "error:|TEST FAILED|\*\* TEST" "$TESTS_EVID/xcodebuild.log" 2>/dev/null | tail -20 | tee -a "$LOG" || true
    say "RESULT: FAIL (focused tests; nothing was installed)"
    exit 1
  fi
  grep -E "Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)|\*\* TEST" "$TESTS_EVID/xcodebuild.log" 2>/dev/null | tail -10 | tee -a "$LOG" || true
  cp "$TESTS_EVID/xcodebuild.log" "$EVID/focused-tests-xcodebuild.log" 2>/dev/null || true
  cp "$TESTS_EVID/test-results-"*.xcresult 2>/dev/null "$EVID/" || true
  say "focused test evidence: $TESTS_EVID"
else
  say ""
  say "STEP 1/3: skipped focused tests (--skip-tests)"
fi

say ""
say "STEP 2/3: Tools/build-release.sh (Release arm64 rebuild + replace $APP_PATH + adhoc sign)"
if bash "$ROOT/Tools/build-release.sh" 2>&1 | tee -a "$LOG" > "$EVID/build-release.log"; then
  say "STEP 2/3 RESULT: PASS"
else
  fail "build-release.sh FAILED - aborting"
  say "see: $EVID/build-release.log"
  grep -E "error:|BUILD FAILED|codesign|TodayFocus 仍在运行" "$EVID/build-release.log" 2>/dev/null | tail -20 | tee -a "$LOG" || true
  say "RESULT: FAIL (build/install)"
  exit 1
fi

INSTALLED_OK=1
if [ -x "$APP_PATH/Contents/MacOS/TodayFocus" ]; then
  if codesign --verify --strict "$APP_PATH" >>"$LOG" 2>&1; then
    say "codesign --verify --strict: PASS (adhoc)"
  else
    INSTALLED_OK=0
    fail "codesign --verify --strict FAILED on $APP_PATH"
  fi
  record_app_info "$EVID/app-info-post-install.txt"
  say "post-install app: $(grep -E 'binarySha256|binarySize|Signature' "$EVID/app-info-post-install.txt" | tr '\n' ' ')"
  :
else
  INSTALLED_OK=0
  fail "installed app missing after build-release.sh: $APP_PATH"
fi
if [ "$INSTALLED_OK" -ne 1 ]; then
  say "RESULT: FAIL (install verification)"
  exit 1
fi

say ""
say "STEP 3/3: normal launch + final user-visible assertions"
if bash "$SELF_DIR/verify_final_state.sh" --label "$LABEL" --settle "$SETTLE" --window-timeout 90 >>"$LOG" 2>&1; then
  say "STEP 3/3 RESULT: PASS"
  FINAL_RC=0
else
  fail "final state verification FAILED"
  FINAL_RC=1
fi
if [ -f "$EVID/final-state-summary.txt" ]; then
  say "--- final-state summary ---"
  while IFS= read -r line; do
    say "$line"
  done < "$EVID/final-state-summary.txt"
fi

{
  echo "Phase 2 one-shot summary"
  echo "generatedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "evidenceDir=$EVID"
  echo "label=$LABEL"
  echo "settleSeconds=$SETTLE"
  echo "focusedTests: see focused-tests-xcodebuild.log"
  echo "buildInstalled: $(grep -E 'binarySha256' "$EVID/app-info-post-install.txt" 2>/dev/null | head -1)"
  echo "failureCount=$FAILED"
  echo ""
  echo "finalStateSummary: $EVID/final-state-summary.txt"
  echo "evidenceFiles:"
  ls -1 "$EVID" | sed 's/^/  /'
} > "$EVID/phase2-summary.txt"

say ""
say "=== PHASE 2 SUMMARY ==="
say "evidenceDir=$EVID"
say "failures=$FAILED"
if [ "$FAILED" -gt 0 ] || [ "$FINAL_RC" -ne 0 ]; then
  say "RESULT: FAIL"
  exit 1
fi
say "RESULT: PASS (focused tests green, fixed Release installed, app running normally, junk WeChat card gone from morning+evening feeds)"
exit 0
