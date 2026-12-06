# WeChat junk-todo bug — QA verification toolkit

Bug being verified: TodayFocus's WeChat perception treated the whole-window OCR text of a
公众号 article page as chat messages. It produced a persisted junk card
「微信待办 · 事务推进」 with contact 「•、>C」 and article fragments as
checklist items (actionType `open_wechat`), so the junk survived restarts.

Fix under verification (owned by Lead + capture-dev + briefing-dev):
- `Apps/FocusSessionApp/Perception/WeChatCaptureSanitizer.swift` — OCR confidence classifier
  (chatting / article / other / empty), substantive-message filter, persisted-capture validator.
- `AIWorkspaceBriefingService` — quality gate + deterministic card reconcile and write-back,
  removing the persisted junk card on launch/reconcile.
- `WeChatBridgeService` — env-gated OCR dump:
  launch with `TODAYFOCUS_WECHAT_OCR_DUMP=1` and the app writes
  <repo-root>/tmp/wechat-ocr-dump.json (raw OCR text + bounding boxes)
  so QA can verify the classifier against the real window.

This directory contains only QA scripts, fixtures and evidence. **No app sources, project
files, tests or user data are modified by these scripts.**

## Scripts

| script | purpose |
| --- | --- |
| `backup_prefs.sh` | `defaults export com.example.FocusSession` to `evidence/prefs-<label>-<stamp>.plist` (chmod 600). Read-only. |
| `dump_state.py` | decode WeChat capture keys + morning/evening AI briefing feeds, print WeChat cards and items, detect junk. Assertion modes below. Also analyzes the OCR dump JSON (`--ocr-dump`). |
| `activate_wechat_and_collect.sh` | Phase-2 end-to-end cycle: quit app, relaunch with dump env, activate WeChat, collect dumps/prefs/window state, relaunch normally, assert junk card gone. Prints a PASS/FAIL summary. |
| `run_focused_tests.sh` | xcodegen generate + `xcodebuild test` for the two new suites; fallback build-for-testing + test-without-building. |
| `window_state.sh` (+ `helpers/window_state.swift`) | read-only frontmost app + TodayFocus/WeChat window bounds, on-screen state, PIDs, executable paths. No screenshots. |
| `evidence/` | generated evidence. Git-ignored and permission-restricted because prefs exports contain account tokens. |

## Environment verified in Phase 1 (2026-11-04)

- macOS 26.6.2 (25G83), Xcode 26.6 (17F113), xcodegen 2.45.2, Swift 6.3.3, Python 3.13.2
- App: /Applications/TodayFocus.app, bundle `com.example.FocusSession`, adhoc signed, arm64
- Build+install: `Tools/build-release.sh` — Release into build/release-dd, quits the running
  app, moves the old /Applications app to ~/.Trash, installs + adhoc re-signs the new one.
- WeChat: /Applications/WeChat.app (owner process name `微信`). The main chat window is the
  1079x933 `微信` window; a 公众号 article page uses a separate ~910x640 `消息阅读` window,
  and both pass the app's window filter (width > 350, height > 250) — this is a likely root-cause path
  for the junk capture.
- The DSH terminal has no Screen Recording/Accessibility TCC permission, so QA never screenshots or
  drives System Events. Only the TodayFocus app has the permission and writes the OCR dump.

## Baseline (bug present, before the fixed build)

Captured read-only in `evidence/baseline-*` right before the instrumented build replaced the app:

- Both feeds (`todayfocus.ai_workspace_briefing_feed_json` and
  `..._evening_feed_json`) had a WeChat card at index 2:
  contact `•、>C`, items like `太，男子失去大部分记忆，甚至…⑧ Q`, `•问AI`, `民…`.
  `dump_state.py --expect-no-junk` correctly FAILED (rc=1) on that data.
- Window baseline: frontmost was DeepSeek Harness; WeChat 1079x933 main window and a 910x640
  `消息阅读` (article) window were present; TodayFocus main window on screen.
- The instrumented build cleared the invalid capture keys (`LastCapturedContact` /
  `RecentCapturedMessages`) on launch, while the two persisted feeds still contained the junk
  card — exactly the state the briefing reconcile must fix and write back.

## Quick commands (safe, read-only)

```bash
# 1. backup current prefs into evidence/
bash Tools/wechat-bugfix-verify/backup_prefs.sh --label before

# 2. decode current persisted state (WeChat capture + both feeds + WeChat cards)
python3 Tools/wechat-bugfix-verify/dump_state.py

# 3. the core post-fix assertion: no junk WeChat card in either feed
python3 Tools/wechat-bugfix-verify/dump_state.py --expect-no-junk

# 4. save machine-readable state alongside a run
python3 Tools/wechat-bugfix-verify/dump_state.py --json-out Tools/wechat-bugfix-verify/evidence/state.json

# 5. analyze an OCR dump (raw text + Vision bounding boxes)
python3 Tools/wechat-bugfix-verify/dump_state.py --skip-prefs --ocr-dump auto
python3 Tools/wechat-bugfix-verify/dump_state.py --skip-prefs \
  --ocr-dump tmp/wechat-ocr-dump.json \
  --ocr-json-out Tools/wechat-bugfix-verify/evidence/ocr-dump-analysis.json

# 6. read-only window/process state
bash Tools/wechat-bugfix-verify/window_state.sh
bash Tools/wechat-bugfix-verify/window_state.sh --all --json
```

## Assertion modes of dump_state.py

| mode | PASS means | typical use |
| --- | --- | --- |
| `--expect-no-junk` | no deterministic WeChat card is junk; a clean card with a real contact and substantive items is allowed | **primary post-fix assertion** |
| `--expect-no-wechat-card` | no deterministic WeChat card at all | when WeChat shows no trustworthy chat and no card should exist |
| `--expect-clean-card` | exactly one WeChat card, valid contact, >= 2 substantive items, no article/OCR noise | when a real chat was captured |
| `--expect-capture-clean` | persisted `LastCapturedContact` + `RecentCapturedMessages` look like a real chat | live capture classifier check |
| `--expect-capture-invalid` | persisted capture is empty or junk (launch-time cleanup removed old junk) | no-chat scenario check |

Exit codes: `0` all requested assertions pass, `1` an assertion failed, `2` data unreadable.

## Focused tests

```bash
bash Tools/wechat-bugfix-verify/run_focused_tests.sh
# options: --no-generate  --fallback  --timeout 1800  --label <name>
```

Runs only:
`-only-testing:FocusSessionAppTests/WeChatCaptureQualityTests` and
`-only-testing:FocusSessionAppTests/WeChatBriefingCardTests`.
Result bundle, full xcodebuild log and a summary land in `evidence/tests-<label>/`.
xcodegen rewrites FocusSession.xcodeproj, so this must run in the agreed build window (and before the
Release build, so the new source/test files are part of the project).

## Phase-2 runbook (agreed build window only)

1. Lead confirms capture-dev + briefing-dev are done and all source changes are on disk.
2. Run focused tests (also runs xcodegen generate):
   `bash Tools/wechat-bugfix-verify/run_focused_tests.sh`
3. Build + install Release (installs to /Applications, backs up the old app to ~/.Trash):
   `bash Tools/build-release.sh`
   Run it as a background job; it takes minutes. QA verifies the installed binary hash/size via the
   `app-info-*` evidence files.
4. End-to-end capture cycle + assertions:
   `bash Tools/wechat-bugfix-verify/activate_wechat_and_collect.sh --label release-$(date +%Y%m%d-%H%M%S) --second-cycle`
   It quits/relaunches TodayFocus, activates WeChat, collects OCR dumps + prefs + window state,
   relaunches normally and asserts the junk card is gone from disk.
5. Report evidence paths + PASS/FAIL per assertion. Do not fix source; message the Lead with failures.

## Evidence layout for a run

```text
evidence/run-<label>/
  collect.log                      full script transcript
  app-info-before.txt              installed binary sha256/size, codesign -dv, running pid
  app-info-after.txt
  prefs-<stage>-<stamp>.plist      UserDefaults exports (chmod 600, contains tokens)
  state-<stage>.json               decoded capture + feeds + WeChat cards
  assert-no-junk-<stage>.txt       assertion output
  00-existing-dump.json            OCR dump present before the cycle (if any)
  10-wechat-activation.json        OCR dump after WeChat activation (+ *-analysis.json)
  20-wechat-deactivation.json      OCR dump after WeChat deactivation
  window-state-*.txt / -all.json   frontmost app + window bounds at each stage
  todayfocus-log-raw.txt           log show --predicate 'process == "TodayFocus"' --last 15m
  todayfocus-log-filtered.txt      wechat/ocr/capture/dump/permission/error lines
```

## Safety / privacy notes

- Evidence prefs exports contain account tokens and user data. `evidence/` is git-ignored and
  files are chmod 600; never paste plist contents into reports or commits.
- The scripts only ever read prefs, activate WeChat / TodayFocus and relaunch TodayFocus (per the
  user's request for this fix). They never modify user data destructively; the only writes are nested
  evidence files. build-release.sh itself moves the old app to ~/.Trash (rollback possible).
- `window_state.sh` uses public window metadata only; no screenshots, no System Events.
- LaunchServices has several stale TodayFocus.app copies registered. The scripts always launch the
  explicit `/Applications/TodayFocus.app` path and verify the running process executable path is
  /Applications/TodayFocus.app/Contents/MacOS/TodayFocus.
- If the OCR dump does not appear with `open -a <app> --env ...`, the cycle script automatically
  retries once by launching the executable directly with the env var set, and records which path worked.

## Phase-2 final verification (installed Release, everyday user state)

Scripts added for the Lead's final acceptance run:

- `run_phase2.sh` — one-shot: pre-install snapshot -> xcodegen + focused tests ->
  Tools/build-release.sh -> verify_final_state.sh. Prints PASS/FAIL and writes everything under
  evidence/final-<label>/.
- `verify_final_state.sh` — normal launch (`open -a /Applications/TodayFocus.app`, NO env dump),
  then asserts: app process + installed executable path, main window exists (polls up to
  --window-timeout, default 60 s because the cold post-build launch can be slow), both feeds have
  ZERO WeChat cards, the known junk title is absent, persisted capture is empty, no OCR dump is
  written, no crash DiagnosticReport, app still alive; also collects tccd screen-recording evidence
  (expected invalid grant after ad-hoc re-sign) and leaves the app running.

```bash
bash Tools/wechat-bugfix-verify/run_phase2.sh --settle 12                            # full one-shot
bash Tools/wechat-bugfix-verify/verify_final_state.sh --label <name> --settle 12    # verify only
```

Final result 2026-11-04 01:21 (+08:00): **PASS**

- evidence: `Tools/wechat-bugfix-verify/evidence/final-20261104-012045/` (see PHASE2-RESULT.md there)
- installed build sha256 54e42b88... adhoc; `codesign --verify --strict` PASS
- focused tests: 10 + 23 = 33 tests, 0 failures
- final state: app running (pid 49088), window onscreen 1194x888; morning 5 cards / evening 5 cards,
  0 WeChat cards; junk title absent; capture empty; no OCR dump; no crash
- TCC note: kTCCServiceScreenCapture code-requirement mismatch logged at launch (expected after
  ad-hoc re-sign); capture skipped and wrote nothing. User must re-enable Screen Recording later.

An earlier verify attempt (evidence/final-20261104-011715/) failed only a QA timing assertion because
the window was checked at 12 s before the slow cold launch; the script now polls for the window.
No application defect was involved; the rerun above is authoritative.
