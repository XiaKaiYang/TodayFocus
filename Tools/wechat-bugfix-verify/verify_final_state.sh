#!/usr/bin/env bash
# Final user-visible state verification after installing the fixed Release build.
#
# Verifies the Phase-2 acceptance list:
#   1. /Applications/TodayFocus.app is the installed build (sha256 / codesign recorded)
#   2. app launched NORMALLY with "open -a /Applications/TodayFocus.app" and no OCR-dump env,
#      and is still running after the settle time
#   3. TodayFocus main window exists
#   4. morning AND evening briefing feeds contain ZERO deterministic WeChat cards (actionType open_wechat)
#   5. persisted LastCapturedContact / RecentCapturedMessages remain empty (screen-recording TCC is
#      invalid after ad-hoc re-sign, so capture must be skipped and must not write junk)
#   6. no OCR dump is written on a normal launch (TODAYFOCUS_WECHAT_OCR_DUMP env gate respected)
#   7. no crash / DiagnosticReport for TodayFocus during the run
#   8. evidence that capture was skipped because of TCC is captured from unified log (expected, not a failure)
#   9. app is left RUNNING as the final user-visible state
#
# IMPORTANT: this quits (if needed) and relaunches the installed app, and leaves it running.
#
# Usage: verify_final_state.sh [--label LABEL] [--settle SECONDS] [--window-timeout SECONDS] [--no-launch] [--force-quit] [--dry-run]
#   --label          evidence subdirectory name (default: timestamp)
#   --settle         seconds to wait after the normal launch before checking process/feeds (default: 10)
#   --window-timeout extra seconds to poll for the main window after the settle time (default: 60)
#   --no-launch   do not quit/relaunch; verify the currently running instance as-is
#   --force-quit  allow SIGTERM if the graceful AppleEvent quit does not finish
#   --dry-run     print the plan and exit without touching the app
#
# Exit code 0 iff all assertions pass and the app is left running.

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
SETTLE=10
WINDOW_TIMEOUT=60
NO_LAUNCH=0
FORCE_QUIT=0
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --label)
      LABEL="$2"
      shift 2
      ;;
    --settle)
      SETTLE="$2"
      shift 2
      ;;
    --window-timeout)
      WINDOW_TIMEOUT="$2"
      shift 2
      ;;
    --no-launch)
      NO_LAUNCH=1
      shift
      ;;
    --force-quit)
      FORCE_QUIT=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

EVID="$EVIDENCE_ROOT/final-$LABEL"
LOG="$EVID/final-state.log"
mkdir -p "$EVID"
chmod 700 "$EVID" 2>/dev/null || true
: > "$LOG"

PASSED=0
FAILED=0
SNAPSHOT_LAST=""
LAUNCH_MARKER="$EVID/launch-marker"

say() {
  printf '%s\n' "$*" | tee -a "$LOG"
}

run_step() {
  "$@" >>"$LOG" 2>&1
}

assert_pass() {
  PASSED=$((PASSED + 1))
  say "ASSERTION $1: PASS"
}

assert_fail() {
  FAILED=$((FAILED + 1))
  say "ASSERTION $1: FAIL - $2"
}

if [ "$DRY_RUN" -eq 1 ]; then
  say "DRY RUN - no app will be touched. Evidence dir would be: $EVID"
  say "  1. record installed app sha256/codesign + pre-launch prefs state + window state"
  say "  2. if app running: quit gracefully; then launch normally with: open -a $APP_PATH (NO env dump)"
  say "  3. wait $SETTLE s; verify process, executable path, window, prefs feeds, capture keys, OCR dump, crash reports"
  say "  4. collect unified-log TCC evidence (screen-recording code requirement mismatch) - expected"
  say "  5. leave the app running; print PASS/FAIL per assertion"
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

snapshot_prefs() {
  local label="$1"
  local prefs_path
  if ! prefs_path="$(bash "$SELF_DIR/backup_prefs.sh" --dir "$EVID" --label "$label" --quiet)"; then
    say "WARN: prefs export failed for label $label"
    SNAPSHOT_LAST=""
    return 1
  fi
  SNAPSHOT_LAST="$prefs_path"
  say "prefs snapshot: $prefs_path"
  run_step python3 "$DUMP_STATE" --prefs "$prefs_path" --json-out "$EVID/state-$label.json"
  return 0
}

snapshot_windows() {
  local label="$1"
  bash "$WINDOW_STATE" > "$EVID/window-state-$label-onscreen.txt" 2>&1 || true
  bash "$WINDOW_STATE" --all > "$EVID/window-state-$label-all.txt" 2>&1 || true
  bash "$WINDOW_STATE" --all --json > "$EVID/window-state-$label-all.json" 2>&1 || true
}

todayfocus_pid() {
  pgrep -x TodayFocus | head -1
}

app_executable() {
  local pid="$1"
  ps -p "$pid" -o comm= | tr -d ' '
}

quit_todayfocus() {
  if ! pgrep -x TodayFocus >/dev/null 2>&1; then
    say "TodayFocus is not running"
    return 0
  fi
  say "quitting TodayFocus (graceful AppleEvent)"
  osascript -e 'tell application id "com.example.FocusSession" to quit' >>"$LOG" 2>&1 || true
  local i=0
  while [ "$i" -lt 24 ]; do
    if ! pgrep -x TodayFocus >/dev/null 2>&1; then
      say "TodayFocus quit"
      return 0
    fi
    sleep 0.5
    i=$((i + 1))
  done
  if [ "$FORCE_QUIT" -eq 1 ]; then
    say "WARN: graceful quit timed out, sending SIGTERM (--force-quit)"
    pkill -TERM -x TodayFocus >>"$LOG" 2>&1 || true
    sleep 2
    if ! pgrep -x TodayFocus >/dev/null 2>&1; then
      say "TodayFocus quit after SIGTERM"
      return 0
    fi
  fi
  say "ERROR: TodayFocus still running; cannot verify a clean normal launch"
  return 1
}

launch_todayfocus_normally() {
  say "launching TodayFocus NORMALLY (no OCR-dump env): open -a $APP_PATH"
  touch "$LAUNCH_MARKER"
  open -a "$APP_PATH" >>"$LOG" 2>&1
  local i=0
  while [ "$i" -lt 40 ]; do
    if pgrep -x TodayFocus >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
    i=$((i + 1))
  done
  if ! pgrep -x TodayFocus >/dev/null 2>&1; then
    say "ERROR: TodayFocus did not start after open -a $APP_PATH"
    return 1
  fi
  say "TodayFocus started pid=$(todayfocus_pid)"
  return 0
}

dump_signature() {
  if [ -s "$DUMP_PATH" ]; then
    shasum -a 256 "$DUMP_PATH" | awk '{print $1}'
  else
    echo "missing"
  fi
}

collect_tcc_evidence() {
  local log_file="$EVID/todayfocus-log-last10m.txt"
  log show --last 10m --style compact --predicate 'process == "TodayFocus"' > "$log_file" 2>&1 || true
  grep -i -E "屏幕录制|screen recording|screen capture|screencapture|capture|permission|微信|wechat" "$log_file" > "$EVID/todayfocus-capture-lines.txt" 2>&1 || true
  log show --last 10m --style compact --predicate 'process == "tccd"' 2>/dev/null | grep -i "FocusSession" > "$EVID/tccd-focusSession-lines.txt" 2>&1 || true
  grep -i "kTCCServiceScreenCapture" "$EVID/tccd-focusSession-lines.txt" > "$EVID/tcc-screen-capture-lines.txt" 2>&1 || true
  {
    echo "TCC / capture-skip evidence (EXPECTED, not a failure)"
    echo "recordedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""
    echo "Why: Tools/build-release.sh ad-hoc re-signs the installed app, so the user's earlier"
    echo "screen-recording TCC grant no longer matches the code requirement. WeChatBridgeService."
    echo "captureActiveWeChatContextAsync() then returns early at its isScreenCaptureGranted guard"
    echo "(~line 219-223 of WeChatBridgeService.swift) and writes NOTHING. Do not repair TCC here."
    echo ""
    if [ -s "$EVID/tcc-screen-capture-lines.txt" ]; then
      echo "tccd lines: code requirement mismatch for kTCCServiceScreenCapture:"
      cat "$EVID/tcc-screen-capture-lines.txt"
    else
      echo "INFO: no tccd kTCCServiceScreenCapture lines matched in the last 10m."
      echo "      Capture-skip evidence is still provided by: empty persisted capture keys,"
      echo "      zero WeChat cards in both feeds, no OCR dump, and no screen-capture TCC prompt."
    fi
    echo ""
    echo "todayfocus capture-related log lines (may be empty; the app does not log the skip):"
    cat "$EVID/todayfocus-capture-lines.txt" 2>/dev/null
  } > "$EVID/tcc-capture-evidence.txt"
}

# ------------------------------------------------------------------ main flow

say "=== final user-visible state verification ==="
say "evidenceDir=$EVID"
say "app=$APP_PATH"
say "settle=$SETTLE seconds"

record_app_info "$EVID/app-info-before-launch.txt"
say "installed binary:"
grep -E "binarySha256|binarySize|Signature|Identifier" "$EVID/app-info-before-launch.txt" | tee -a "$LOG"

snapshot_windows "00-before-launch"
snapshot_prefs "00-before-launch"
PREFS_BEFORE="$SNAPSHOT_LAST"
DUMP_BEFORE="$(dump_signature)"
say "OCR dump signature before launch: $DUMP_BEFORE"
if [ -s "$DUMP_PATH" ]; then
  cp "$DUMP_PATH" "$EVID/pre-existing-ocr-dump.json"
  chmod 600 "$EVID/pre-existing-ocr-dump.json"
  say "preserved pre-existing OCR dump copy: $EVID/pre-existing-ocr-dump.json"
fi

if [ "$NO_LAUNCH" -eq 1 ]; then
  if ! pgrep -x TodayFocus >/dev/null 2>&1; then
    say "ERROR: --no-launch given but TodayFocus is not running"
    exit 1
  fi
  say "--no-launch: verifying the currently running instance without relaunching"
else
  if pgrep -x TodayFocus >/dev/null 2>&1; then
    say "TodayFocus is already running; quitting only to prove the normal launch path"
    if ! quit_todayfocus; then
      exit 1
    fi
  fi
  if ! launch_todayfocus_normally; then
    assert_fail APP_RUNNING "open -a $APP_PATH did not start the app"
    say "RESULT: FAIL"
    exit 1
  fi
fi

say "settling for $SETTLE seconds"
sleep "$SETTLE"

PID="$(todayfocus_pid)"
if [ -n "$PID" ]; then
  assert_pass APP_RUNNING
  EXECUTABLE="$(app_executable "$PID")"
  say "running pid=$PID executable=$EXECUTABLE"
  if [ "$EXECUTABLE" = "$APP_PATH/Contents/MacOS/TodayFocus" ]; then
    assert_pass APP_EXECUTABLE_IS_INSTALLED
  else
    assert_fail APP_EXECUTABLE_IS_INSTALLED "running executable is $EXECUTABLE"
  fi
else
  assert_fail APP_RUNNING "TodayFocus process is gone after settle"
  EXECUTABLE=""
fi

say "polling up to $WINDOW_TIMEOUT seconds for the TodayFocus main window (cold launch can be slow)"
WINDOW_PRESENT=0
WINDOW_WAIT=0
while [ "$WINDOW_WAIT" -lt "$WINDOW_TIMEOUT" ]; do
  bash "$WINDOW_STATE" --all > "$EVID/window-state-10-after-launch-all.txt" 2>&1 || true
  if grep -q "todayfocus_main_window_present=yes" "$EVID/window-state-10-after-launch-all.txt" 2>/dev/null; then
    WINDOW_PRESENT=1
    break
  fi
  sleep 2
  WINDOW_WAIT=$((WINDOW_WAIT + 2))
done
say "main window presence wait: $WINDOW_WAIT s after the initial $SETTLE s settle"
snapshot_windows "10-after-launch"
WINDOW_ONSCREEN="unknown"
if grep -q "todayfocus_main_window_onscreen=yes" "$EVID/window-state-10-after-launch-all.txt" 2>/dev/null; then
  WINDOW_ONSCREEN="yes"
elif grep -q "todayfocus_main_window_onscreen=no" "$EVID/window-state-10-after-launch-all.txt" 2>/dev/null; then
  WINDOW_ONSCREEN="no"
fi
{
  echo "window presence check"
  echo "settleSeconds=$SETTLE"
  echo "windowPollSeconds=$WINDOW_WAIT"
  echo "mainWindowPresent=$([ "$WINDOW_PRESENT" -eq 1 ] && echo yes || echo no)"
  echo "mainWindowOnscreen=$WINDOW_ONSCREEN"
  echo "--- window_state --all summary ---"
  grep -E "todayfocus_main_window|frontmost_name" "$EVID/window-state-10-after-launch-all.txt" 2>/dev/null
} > "$EVID/window-presence.txt"
if [ "$WINDOW_PRESENT" -eq 1 ]; then
  assert_pass TODAYFOCUS_WINDOW_PRESENT
  say "TodayFocus main window present (onscreen=$WINDOW_ONSCREEN)"
else
  assert_fail TODAYFOCUS_WINDOW_PRESENT "no TodayFocus main window (size > 350x250) after $SETTLE s settle + $WINDOW_WAIT s poll"
fi

snapshot_prefs "10-after-launch"
PREFS_AFTER="$SNAPSHOT_LAST"
if [ -z "$PREFS_AFTER" ]; then
  assert_fail PREFS_SNAPSHOT "could not export prefs after launch"
else
  python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" > "$EVID/state-after-launch.txt" 2>>"$LOG"
  python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --json-out "$EVID/feed-state-after-launch.json" 2>>"$LOG"

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-no-wechat-card > "$EVID/assert-no-wechat-card.txt" 2>&1; then
    assert_pass NO_WECHAT_CARD_MORNING_AND_EVENING
  else
    assert_fail NO_WECHAT_CARD_MORNING_AND_EVENING "$(grep -E '  - ' "$EVID/assert-no-wechat-card.txt" | head -3 | tr '\n' ' ')"
  fi

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-no-junk > "$EVID/assert-no-junk.txt" 2>&1; then
    assert_pass NO_JUNK_WECHAT_CARD
  else
    assert_fail NO_JUNK_WECHAT_CARD "$(grep -E '  - ' "$EVID/assert-no-junk.txt" | head -3 | tr '\n' ' ')"
  fi

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-capture-empty > "$EVID/assert-capture-empty.txt" 2>&1; then
    assert_pass CAPTURE_EMPTY
  else
    assert_fail CAPTURE_EMPTY "persisted capture is not empty (see assert-capture-empty.txt)"
  fi

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-absent-string "•、>C" > "$EVID/assert-junk-title-absent.txt" 2>&1; then
    assert_pass JUNK_TITLE_ABSENT
  else
    assert_fail JUNK_TITLE_ABSENT "known junk contact/title marker still found in a feed"
  fi

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-card-count morning:5 > "$EVID/assert-morning-card-count.txt" 2>&1; then
    assert_pass MORNING_FEED_LEGIT_CARDS_5
  else
    assert_fail MORNING_FEED_LEGIT_CARDS_5 "$(grep -E '  - ' "$EVID/assert-morning-card-count.txt" | head -2 | tr '\n' ' ')"
  fi

  if python3 "$DUMP_STATE" --prefs "$PREFS_AFTER" --expect-card-count evening:5 > "$EVID/assert-evening-card-count.txt" 2>&1; then
    assert_pass EVENING_FEED_LEGIT_CARDS_5
  else
    assert_fail EVENING_FEED_LEGIT_CARDS_5 "$(grep -E '  - ' "$EVID/assert-evening-card-count.txt" | head -2 | tr '\n' ' ')"
  fi

  if [ -f "$EVID/state-00-before-launch.json" ] && [ -f "$EVID/feed-state-after-launch.json" ]; then
    python3 - "$EVID/state-00-before-launch.json" "$EVID/feed-state-after-launch.json" > "$EVID/feed-diff.txt" 2>&1 <<'PYDIFF'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    before = json.load(handle)
with open(sys.argv[2], encoding="utf-8") as handle:
    after = json.load(handle)


def card_map(state, feed_name):
    for feed in state.get("feeds", []):
        if feed.get("name") == feed_name:
            return dict((card.get("id"), card) for card in feed.get("cards", []))
    return {}


def describe(card):
    return "kind=%r actionType=%r badge=%r title=%r" % (
        card.get("kind"),
        card.get("actionType"),
        card.get("categoryBadge"),
        card.get("title"),
    )


print("feed diff: before-launch -> after-launch")
for feed_name in ("morning", "evening"):
    before_cards = card_map(before, feed_name)
    after_cards = card_map(after, feed_name)
    print("")
    print("feed " + feed_name + ": before=" + str(len(before_cards)) + " cards, after=" + str(len(after_cards)) + " cards")
    removed = [uid for uid in before_cards if uid not in after_cards]
    added = [uid for uid in after_cards if uid not in before_cards]
    for uid in removed:
        print("  REMOVED " + describe(before_cards[uid]))
    for uid in added:
        print("  ADDED " + describe(after_cards[uid]))
    wechat_after = [
        card
        for card in after_cards.values()
        if card.get("actionType") == "open_wechat"
        or "微信待办" in str(card.get("categoryBadge") or "")
    ]
    print("  wechat_cards_after=" + str(len(wechat_after)))
    for card in wechat_after:
        print("  WECHAT CARD AFTER: " + str(card.get("title")))
PYDIFF
    say "feed diff saved: $EVID/feed-diff.txt"
  fi

  grep -E "capture_verdict|capture_problem|wechatCards=|WECHAT" "$EVID/state-after-launch.txt" > "$EVID/feed-summary.txt" 2>&1 || true
  say "--- feed summary after launch ---"
  tee -a "$LOG" < "$EVID/feed-summary.txt"
fi

DUMP_AFTER="$(dump_signature)"
if [ "$DUMP_AFTER" = "missing" ] && [ "$DUMP_BEFORE" = "missing" ]; then
  assert_pass NO_OCR_DUMP_WRITTEN
elif [ "$DUMP_AFTER" = "$DUMP_BEFORE" ]; then
  assert_pass NO_OCR_DUMP_WRITTEN
else
  assert_fail NO_OCR_DUMP_WRITTEN "OCR dump appeared/changed on a normal (no-env) launch: before=$DUMP_BEFORE after=$DUMP_AFTER"
fi

sleep 2
PID_LATE="$(todayfocus_pid)"
if [ -n "$PID_LATE" ] && [ "$(app_executable "$PID_LATE")" = "$APP_PATH/Contents/MacOS/TodayFocus" ]; then
  assert_pass APP_ALIVE_AFTER_SETTLE
else
  assert_fail APP_ALIVE_AFTER_SETTLE "app no longer running as the installed binary"
fi

CRASH_REPORTS="$(find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 1 -name "TodayFocus*" -newer "$LAUNCH_MARKER" -print 2>/dev/null | head -10)"
if [ -z "$CRASH_REPORTS" ]; then
  assert_pass NO_CRASH_DIAGNOSTIC
else
  printf '%s\n' "$CRASH_REPORTS" > "$EVID/crash-reports.txt"
  assert_fail NO_CRASH_DIAGNOSTIC "new DiagnosticReport(s): $(printf '%s' "$CRASH_REPORTS" | tr '\n' ' ')"
fi

collect_tcc_evidence
if [ -s "$EVID/tcc-screen-capture-lines.txt" ]; then
  say "TCC evidence: $(wc -l < "$EVID/tcc-screen-capture-lines.txt" | tr -d ' ') screen-capture code-requirement mismatch line(s) recorded (expected)"
else
  say "TCC evidence: no tccd kTCCServiceScreenCapture line matched; capture-skip is evidenced by empty capture keys + no feeds card + no dump"
fi
say "capture-skip evidence file: $EVID/tcc-capture-evidence.txt"

record_app_info "$EVID/app-info-after-launch.txt"

ASSERT_LINES="$(grep "ASSERTION " "$LOG" | tail -20)"
{
  echo "final-state verification summary"
  echo "generatedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "evidenceDir=$EVID"
  echo "installedApp=$APP_PATH"
  echo "binarySha256=$(grep binarySha256 "$EVID/app-info-after-launch.txt" | head -1 | cut -d= -f2)"
  echo "settleSeconds=$SETTLE"
  echo "passed=$PASSED failed=$FAILED"
  echo ""
  echo "assertions:"
  printf '%s\n' "$ASSERT_LINES"
  echo ""
  echo "final state:"
  echo "  appRunning=$([ -n "$(todayfocus_pid)" ] && echo yes || echo no)"
  echo "  appPid=$(todayfocus_pid)"
  echo "  ocrDumpWrittenOnNormalLaunch=$([ "$DUMP_AFTER" != "$DUMP_BEFORE" ] && echo yes || echo no)"
  echo ""
  echo "evidence files:"
  ls -1 "$EVID" | sed 's/^/  /'
} > "$EVID/final-state-summary.txt"

say ""
say "=== SUMMARY ==="
say "evidenceDir=$EVID"
say "passed=$PASSED failed=$FAILED"
if [ "$FAILED" -gt 0 ]; then
  say "RESULT: FAIL"
  exit 1
fi
say "RESULT: PASS (app running normally; morning+evening feeds have zero WeChat cards; capture empty; no OCR dump; no crash)"
exit 0
