#!/usr/bin/env bash
# Run the two focused XCTest suites for the WeChat junk-todo fix.
#
# Steps:
#   1. verify both new test files exist (dev work must be complete first)
#   2. xcodegen generate (picks up the new test files into the project)
#   3. xcodebuild test -only-testing the two WeChat suites, result bundle in evidence/
#   4. if TEST_HOST / code-signature infrastructure errors occur, fall back to
#      xcodebuild build-for-testing + test-without-building
#
# IMPORTANT: xcodegen rewrites FocusSession.xcodeproj. Run only in the agreed build window
# (the Lead coordinates all builds); do not run concurrently with a Release build.
#
# Usage: run_focused_tests.sh [--no-generate] [--fallback] [--timeout SECONDS] [--label LABEL]
#   --no-generate  skip xcodegen generate (use the current project file)
#   --fallback     force the build-for-testing + test-without-building path
#   --timeout      per-xcodebuild timeout in seconds (default: 1800)
#   --label        evidence subdirectory suffix (default: timestamp)
#
# Exit code: 0 when the focused tests pass, non-zero otherwise.

set -uo pipefail

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
EVIDENCE_ROOT="$SELF_DIR/evidence"
DD="$ROOT/build/qa-tests-dd"

STAMP="$(date +%Y%m%d-%H%M%S)"
LABEL="$STAMP"
GENERATE=1
FORCE_FALLBACK=0
TIMEOUT=1800

while [ $# -gt 0 ]; do
  case "$1" in
    --no-generate)
      GENERATE=0
      shift
      ;;
    --fallback)
      FORCE_FALLBACK=1
      shift
      ;;
    --timeout)
      TIMEOUT="$2"
      shift 2
      ;;
    --label)
      LABEL="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

EVID="$EVIDENCE_ROOT/tests-$LABEL"
LOG="$EVID/xcodebuild.log"
mkdir -p "$EVID"
chmod 700 "$EVID" 2>/dev/null || true
: > "$LOG"

say() {
  printf '%s\n' "$*" | tee -a "$LOG"
}

run_limited() {
  local seconds="$1"
  shift
  if command -v perl >/dev/null 2>&1; then
    perl -e 'alarm shift; exec @ARGV' "$seconds" "$@"
  else
    "$@"
  fi
}

if ! command -v xcodebuild >/dev/null 2>&1; then
  say "ERROR: xcodebuild not found"
  exit 2
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  say "ERROR: xcodegen not found"
  exit 2
fi

CAPTURE_TEST="$ROOT/Tests/FocusSessionAppTests/WeChatCaptureQualityTests.swift"
BRIEFING_TEST="$ROOT/Tests/FocusSessionAppTests/WeChatBriefingCardTests.swift"
RUN_CAPTURE=1
RUN_BRIEFING=1
if [ ! -f "$CAPTURE_TEST" ]; then
  RUN_CAPTURE=0
  say "SKIP suite WeChatCaptureQualityTests (file missing: $CAPTURE_TEST)"
else
  say "suite WeChatCaptureQualityTests: $CAPTURE_TEST"
fi
if [ ! -f "$BRIEFING_TEST" ]; then
  RUN_BRIEFING=0
  say "SKIP suite WeChatBriefingCardTests (file missing: $BRIEFING_TEST)"
else
  say "suite WeChatBriefingCardTests: $BRIEFING_TEST"
fi
if [ "$RUN_CAPTURE" -eq 0 ] && [ "$RUN_BRIEFING" -eq 0 ]; then
  say "ERROR: no WeChat test files present; capture/briefing dev work is not complete yet"
  exit 2
fi
ONLY_ARGS=""
if [ "$RUN_CAPTURE" -eq 1 ]; then
  ONLY_ARGS="$ONLY_ARGS -only-testing:FocusSessionAppTests/WeChatCaptureQualityTests"
fi
if [ "$RUN_BRIEFING" -eq 1 ]; then
  ONLY_ARGS="$ONLY_ARGS -only-testing:FocusSessionAppTests/WeChatBriefingCardTests"
fi
say "focused -only-testing args:$ONLY_ARGS"

say "=== focused WeChat tests ==="
say "evidenceDir=$EVID"
say "derivedData=$DD"
say "timeout=$TIMEOUT seconds per xcodebuild invocation"
xcodebuild -version | tee -a "$LOG"
xcodegen --version | tee -a "$LOG"

if [ "$GENERATE" -eq 1 ]; then
  say "regenerating FocusSession.xcodeproj with xcodegen"
  shasum -a 256 "$ROOT/project.yml" 2>/dev/null | tee -a "$LOG"
  shasum -a 256 "$ROOT/FocusSession.xcodeproj/project.pbxproj" 2>/dev/null | tee -a "$LOG"
  ( cd "$ROOT" && xcodegen generate ) 2>&1 | tee -a "$LOG"
  GENERATE_STATUS=$?
  if [ "$GENERATE_STATUS" -ne 0 ]; then
    say "ERROR: xcodegen generate failed (status $GENERATE_STATUS)"
    exit 1
  fi
  shasum -a 256 "$ROOT/FocusSession.xcodeproj/project.pbxproj" 2>/dev/null | tee -a "$LOG"
  say "project regenerated; resulting project diff:"
  git -C "$ROOT" status --short FocusSession.xcodeproj | tee -a "$LOG" || true
fi

run_primary() {
  cd "$ROOT" || return 1
  run_limited "$TIMEOUT" xcodebuild test \
    -project "$ROOT/FocusSession.xcodeproj" \
    -scheme FocusSessionApp \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "$DD" \
    -skipMacroValidation \
    -resultBundlePath "$EVID/test-results-$LABEL.xcresult" \
    $ONLY_ARGS \
    -parallel-testing-enabled NO \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox' \
    2>&1 | tee -a "$LOG"
  return "$?"
}

run_build_for_testing() {
  cd "$ROOT" || return 1
  run_limited "$TIMEOUT" xcodebuild build-for-testing \
    -project "$ROOT/FocusSession.xcodeproj" \
    -scheme FocusSessionApp \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "$DD" \
    -skipMacroValidation \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox' \
    2>&1 | tee -a "$LOG"
  return "$?"
}

run_test_without_building() {
  cd "$ROOT" || return 1
  run_limited "$TIMEOUT" xcodebuild test-without-building \
    -project "$ROOT/FocusSession.xcodeproj" \
    -scheme FocusSessionApp \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "$DD" \
    -skipMacroValidation \
    -resultBundlePath "$EVID/test-results-$LABEL-fallback.xcresult" \
    $ONLY_ARGS \
    -parallel-testing-enabled NO \
    2>&1 | tee -a "$LOG"
  return "$?"
}

summarize() {
  say "--- test summary (grep of xcodebuild log) ---"
  grep -E "Test Suite '.*' (passed|failed)|Executed [0-9]+ tests?|TEST (SUCCEEDED|FAILED)|error: " "$LOG" | tail -80 | tee -a "$LOG" || true
}

PRIMARY_OK=0
if [ "$FORCE_FALLBACK" -eq 0 ]; then
  say "xcodebuild test (focused suites)"
  if run_primary; then
    PRIMARY_OK=1
  fi
else
  say "--fallback requested: skipping the direct xcodebuild test attempt"
fi

FALLBACK_OK=0
if [ "$PRIMARY_OK" -eq 0 ]; then
  INFRA_ERROR=0
  if grep -q -i -E "TEST_HOST|code signature|could not be loaded|Failed to launch|not valid for use in process|Bundle .*couldn't be loaded|Library not loaded" "$LOG"; then
    INFRA_ERROR=1
  fi
  if [ "$FORCE_FALLBACK" -eq 1 ] || [ "$INFRA_ERROR" -eq 1 ]; then
    say "direct xcodebuild test failed with a TEST_HOST/code-signing style error; falling back to build-for-testing + test-without-building"
    say "xcodebuild build-for-testing"
    if run_build_for_testing; then
      say "build-for-testing OK; running test-without-building"
      if run_test_without_building; then
        FALLBACK_OK=1
      fi
    else
      say "ERROR: build-for-testing failed"
    fi
  else
    say "direct xcodebuild test failed for non-infrastructure reasons; not retrying fallback automatically"
  fi
fi

summarize

say ""
say "=== SUMMARY ==="
say "evidenceDir=$EVID"
say "xcodebuildLog=$LOG"
if [ "$PRIMARY_OK" -eq 1 ]; then
  say "RESULT: PASS (focused suites passed; primary xcodebuild test path)"
  exit 0
fi
if [ "$FALLBACK_OK" -eq 1 ]; then
  say "RESULT: PASS (focused suites passed; build-for-testing + test-without-building fallback)"
  exit 0
fi
say "RESULT: FAIL (focused WeChat suites did not pass)"
exit 1
