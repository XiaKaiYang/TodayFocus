#!/usr/bin/env bash
# Phase-2 end-to-end WeChat capture verification cycle for the junk-WeChat-todo bug.
#
# What it does (in order):
#   1. snapshot /Applications/TodayFocus.app info + prefs + decoded state + window state
#   2. quit TodayFocus gracefully
#   3. clear tmp/wechat-ocr-dump.json and relaunch TodayFocus with
#      --env TODAYFOCUS_WECHAT_OCR_DUMP=1 (Lead's instrumented build writes the OCR dump)
#   4. activate WeChat (open -a /Applications/WeChat.app) to trigger the app's
#      didActivateApplication capture; copy + analyze the OCR dump; snapshot prefs
#   5. bring TodayFocus back (didDeactivateApplication capture); copy + analyze dump; snapshot
#   6. quit TodayFocus and relaunch it NORMALLY (no env var), then snapshot again and assert:
#      the persisted junk WeChat card is gone and was written back to disk
#   7. optionally run a second WeChat activation cycle after the normal relaunch
#   8. save logs, a summary and PASS/FAIL lines under evidence/run-<label>/
#
# IMPORTANT: this QUITS and RELAUNCHES the installed app and activates WeChat.
# Run it only in an agreed build window, after the Lead has installed the fixed build.
#
# Usage:
#   activate_wechat_and_collect.sh [--label LABEL] [--settle SECONDS] [--force-quit]
#                                   [--second-cycle] [--no-dump-retry] [--dry-run]
#
#   --label         evidence subdirectory name (default: timestamp)
#   --settle        seconds to wait after app/WeChat activation (default: 8)
#   --force-quit    allow SIGTERM if the graceful AppleEvent quit does not finish
#   --second-cycle  extra WeChat activation cycle after the normal relaunch
#   --no-dump-retry do not retry with a direct executable launch if the dump is absent
#   --dry-run       print the plan and exit without touching any app
#
# Exit code: 0 when the final no-junk assertion passes and TodayFocus is running.

set -uo pipefail

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF_DIR/../.." && pwd)"
APP_PATH="/Applications/TodayFocus.app"
WECHAT_APP="/Applications/WeChat.app"
DUMP_PATH="$ROOT/tmp/wechat-ocr-dump.json"
DUMP_STATE="$SELF_DIR/dump_state.py"
WINDOW_STATE="$SELF_DIR/window_state.sh"
EVIDENCE_ROOT="$SELF_DIR/evidence"

STAMP="$(date +%Y%m%d-%H%M%S)"
LABEL="$STAMP"
SETTLE=8
FORCE_QUIT=0
SECOND_CYCLE=0
DUMP_RETRY=1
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
    --force-quit)
      FORCE_QUIT=1
      shift
      ;;
    --second-cycle)
      SECOND_CYCLE=1
      shift
      ;;
    --no-dump-retry)
      DUMP_RETRY=0
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

EVID="$EVIDENCE_ROOT/run-$LABEL"
LOG="$EVID/collect.log"
mkdir -p "$EVID"
chmod 700 "$EVID" 2>/dev/null || true
: > "$LOG"

SNAPSHOT_LAST=""
DUMP_SEEN=0
FAILURES=0

say() {
  printf '%s\n' "$*" | tee -a "$LOG"
}

run_step() {
  "$@" >>"$LOG" 2>&1
}

fail() {
  FAILURES=$((FAILURES + 1))
  say "FAIL: $*"
}

if [ "$DRY_RUN" -eq 1 ]; then
  say "DRY RUN - no app will be touched. Plan for evidence dir: $EVID"
  say "  1. record app info + prefs + decoded state + window state"
  say "  2. quit TodayFocus (osascript tell application id com.example.FocusSession to quit)"
  say "  3. rm -f $DUMP_PATH; open -a $APP_PATH --env TODAYFOCUS_WECHAT_OCR_DUMP=1"
  say "  4. open -a $WECHAT_APP (activate capture), wait, copy + analyze OCR dump, snapshot prefs"
  say "  5. open -a $APP_PATH (deactivate capture), wait, copy + analyze OCR dump, snapshot prefs"
  say "  6. quit TodayFocus; open -a $APP_PATH (normal relaunch); snapshot; assert --expect-no-junk"
  if [ "$SECOND_CYCLE" -eq 1 ]; then
    say "  7. second WeChat activation cycle after the normal relaunch + re-assert"
  fi
  say "  8. save TodayFocus unified logs + summary, exit non-zero if the junk card survives"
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
      echo "appBundleMtime=$(stat -f %Sm "$APP_PATH")"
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
    fail "prefs export failed for label $label"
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
  bash "$WINDOW_STATE" --all --json > "$EVID/window-state-$label-all.json" 2>&1 || true
  say "window state saved for $label"
}

copy_and_analyze_dump() {
  local name="$1"
  if [ -s "$DUMP_PATH" ]; then
    cp "$DUMP_PATH" "$EVID/$name.json"
    chmod 600 "$EVID/$name.json"
    local dump_bytes
    dump_bytes="$(wc -c < "$DUMP_PATH" | tr -d ' ')"
    say "OCR dump copied: $EVID/$name.json ($dump_bytes bytes)"
    run_step python3 "$DUMP_STATE" --skip-prefs --ocr-dump "$EVID/$name.json" --ocr-json-out "$EVID/$name-analysis.json"
    DUMP_SEEN=1
    return 0
  fi
  say "WARN: no OCR dump at $DUMP_PATH after '$name' (env-gated dump missing or env not delivered)"
  return 1
}

wait_for_dump() {
  local timeout="$1"
  local waited=0
  while [ "$waited" -lt "$timeout" ]; do
    if [ -s "$DUMP_PATH" ]; then
      return 0
    fi
    sleep 1
    waited=$((waited + 1))
  done
  return 1
}

todayfocus_pid() {
  pgrep -x TodayFocus | head -1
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
  say "ERROR: TodayFocus still running; refusing to continue"
  return 1
}

launch_todayfocus() {
  local mode="$1"
  if [ "$mode" = "dump" ]; then
    say "launching TodayFocus with OCR dump env: open -a $APP_PATH --env TODAYFOCUS_WECHAT_OCR_DUMP=1"
    open -a "$APP_PATH" --env TODAYFOCUS_WECHAT_OCR_DUMP=1 >>"$LOG" 2>&1
  else
    say "launching TodayFocus normally: open -a $APP_PATH"
    open -a "$APP_PATH" >>"$LOG" 2>&1
  fi
  local i=0
  while [ "$i" -lt 40 ]; do
    if pgrep -x TodayFocus >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
    i=$((i + 1))
  done
  if ! pgrep -x TodayFocus >/dev/null 2>&1; then
    say "ERROR: TodayFocus did not start"
    return 1
  fi
  local pid
  pid="$(todayfocus_pid)"
  local executable
  executable="$(ps -p "$pid" -o comm= | tr -d ' ')"
  say "TodayFocus running pid=$pid executable=$executable"
  if [ "$executable" != "$APP_PATH/Contents/MacOS/TodayFocus" ]; then
    say "ERROR: running executable is not the installed app ($APP_PATH)"
    return 1
  fi
  return 0
}

launch_todayfocus_direct_with_env() {
  say "retry: launching installed executable directly with TODAYFOCUS_WECHAT_OCR_DUMP=1"
  nohup env TODAYFOCUS_WECHAT_OCR_DUMP=1 "$APP_PATH/Contents/MacOS/TodayFocus" >>"$LOG" 2>&1 &
  local i=0
  while [ "$i" -lt 40 ]; do
    if pgrep -x TodayFocus >/dev/null 2>&1; then
      break
    fi
    sleep 0.5
    i=$((i + 1))
  done
  if ! pgrep -x TodayFocus >/dev/null 2>&1; then
    say "ERROR: direct launch with env failed"
    return 1
  fi
  say "TodayFocus running (direct env launch) pid=$(todayfocus_pid)"
  return 0
}

run_no_junk_assertion() {
  local prefs_path="$1"
  local label="$2"
  local out="$EVID/assert-no-junk-$label.txt"
  if python3 "$DUMP_STATE" --prefs "$prefs_path" --expect-no-junk > "$out" 2>&1; then
    say "ASSERTION no-junk-wechat-card ($label): PASS"
    return 0
  fi
  say "ASSERTION no-junk-wechat-card ($label): FAIL"
  grep -E "ASSERTION|  - " "$out" | head -20 | tee -a "$LOG"
  fail "junk WeChat card still persisted at stage '$label' (see $out)"
  return 1
}

save_logs() {
  say "saving TodayFocus unified logs (last 15m, filtered)"
  log show --predicate 'process == "TodayFocus"' --last 15m --style compact > "$EVID/todayfocus-log-raw.txt" 2>&1 || true
  grep -i -E "wechat|ocr|capture|dump|permission|error|fault" "$EVID/todayfocus-log-raw.txt" | tail -400 > "$EVID/todayfocus-log-filtered.txt" 2>&1 || true
  say "log files: $EVID/todayfocus-log-raw.txt , $EVID/todayfocus-log-filtered.txt"
}

# ------------------------------------------------------------------ main flow

say "=== WeChat junk-todo capture verification ==="
say "evidenceDir=$EVID"
say "app=$APP_PATH"
say "settle=$SETTLE seconds"

record_app_info "$EVID/app-info-before.txt"
snapshot_windows "00-before"
snapshot_prefs "00-before"
PREFS_00="$SNAPSHOT_LAST"
copy_and_analyze_dump "00-existing-dump" || say "no pre-existing OCR dump (expected unless the Lead already captured one)"
say "pre-cycle assertion (junk is expected to be present before the fixed build):"
python3 "$DUMP_STATE" --prefs "$PREFS_00" --expect-no-junk > "$EVID/assert-no-junk-00-before.txt" 2>&1 || true
say "see $EVID/assert-no-junk-00-before.txt"

if ! quit_todayfocus; then
  say "RESULT: FAIL (could not quit TodayFocus)"
  exit 1
fi

rm -f "$DUMP_PATH"
if ! launch_todayfocus "dump"; then
  fail "launch with dump env failed"
fi
sleep "$SETTLE"
snapshot_windows "05-dump-launch"

say "activating WeChat to trigger the app's didActivateApplication capture"
open -a "$WECHAT_APP" >>"$LOG" 2>&1
sleep "$SETTLE"
snapshot_windows "10-wechat-active"
wait_for_dump 20 || say "WARN: OCR dump still absent after WeChat activation"
copy_and_analyze_dump "10-wechat-activation" || true
snapshot_prefs "10-after-wechat-activation"

say "bringing TodayFocus back to trigger the didDeactivateApplication capture"
open -a "$APP_PATH" >>"$LOG" 2>&1
sleep 5
wait_for_dump 10 || say "WARN: OCR dump absent after deactivation capture"
copy_and_analyze_dump "20-wechat-deactivation" || true
snapshot_prefs "20-after-wechat-deactivation"

if [ "$DUMP_SEEN" -eq 0 ] && [ "$DUMP_RETRY" -eq 1 ]; then
  say "dump env did not produce a file; retrying with a direct executable launch (env propagation check)"
  if quit_todayfocus; then
    rm -f "$DUMP_PATH"
    if launch_todayfocus_direct_with_env; then
      sleep "$SETTLE"
      open -a "$WECHAT_APP" >>"$LOG" 2>&1
      sleep "$SETTLE"
      if wait_for_dump 20; then
        copy_and_analyze_dump "30-direct-env-activation" || true
        snapshot_prefs "30-direct-env-activation"
      fi
    fi
  fi
elif [ "$DUMP_SEEN" -eq 0 ]; then
  say "WARN: no OCR dump captured; ask the Lead whether the env-gated dump is implemented"
fi

DUMP_HASH_BEFORE="missing"
if [ -s "$DUMP_PATH" ]; then
  DUMP_HASH_BEFORE="$(shasum -a 256 "$DUMP_PATH" | awk '{print $1}')"
fi

say "relaunching TodayFocus NORMALLY (no dump env) to verify launch-time cleanup writes back to disk"
if ! quit_todayfocus; then
  say "RESULT: FAIL (could not quit TodayFocus before normal relaunch)"
  exit 1
fi
if ! launch_todayfocus "normal"; then
  fail "normal relaunch failed"
fi
sleep "$SETTLE"
snapshot_windows "40-after-normal-relaunch"

DUMP_HASH_AFTER="missing"
if [ -s "$DUMP_PATH" ]; then
  DUMP_HASH_AFTER="$(shasum -a 256 "$DUMP_PATH" | awk '{print $1}')"
fi
if [ "$DUMP_HASH_BEFORE" != "missing" ] && [ "$DUMP_HASH_AFTER" != "$DUMP_HASH_BEFORE" ]; then
  say "WARN: OCR dump changed after a normal (no-env) launch; the dump may not be env-gated"
fi

snapshot_prefs "50-after-normal-relaunch"
PREFS_50="$SNAPSHOT_LAST"
if [ -n "$PREFS_50" ]; then
  run_no_junk_assertion "$PREFS_50" "50-after-normal-relaunch" || true
else
  fail "no prefs snapshot found for final assertion"
fi

if [ "$SECOND_CYCLE" -eq 1 ]; then
  say "second WeChat activation cycle after the normal relaunch"
  open -a "$WECHAT_APP" >>"$LOG" 2>&1
  sleep "$SETTLE"
  snapshot_prefs "60-second-cycle-after-wechat"
  say "relaunching TodayFocus normally again after the second cycle"
  if quit_todayfocus && launch_todayfocus "normal"; then
    sleep "$SETTLE"
    snapshot_prefs "70-final-after-second-cycle"
    PREFS_70="$SNAPSHOT_LAST"
    if [ -n "$PREFS_70" ]; then
      run_no_junk_assertion "$PREFS_70" "70-final-after-second-cycle" || true
    fi
  else
    fail "second cycle relaunch failed"
  fi
fi

record_app_info "$EVID/app-info-after.txt"
save_logs

if ! pgrep -x TodayFocus >/dev/null 2>&1; then
  fail "TodayFocus is not running at the end of the cycle"
fi

say ""
say "=== SUMMARY ==="
say "evidenceDir=$EVID"
say "failures=$FAILURES"
if [ "$FAILURES" -gt 0 ]; then
  say "RESULT: FAIL"
  exit 1
fi
say "RESULT: PASS (no junk WeChat card persisted after capture + normal relaunch)"
exit 0
