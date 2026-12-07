<p align="center">
  <img src="Apps/FocusSessionApp/Assets.xcassets/AppLogo.imageset/app_logo@2x.png" width="96" alt="TodayFocus">
</p>

<h1 align="center">TodayFocus</h1>

<p align="center">
  <b>A native macOS &amp; iOS focus workspace powered by a Defense-in-Depth Agent Harness — built to guard deep work, verify every fact, and keep personal memory under human control.</b>
</p>

<p align="center">
  <b>Swift 6 Native</b>&nbsp;&nbsp;·&nbsp;&nbsp;<b>Focus + AI Harness</b>&nbsp;&nbsp;·&nbsp;&nbsp;<b>Governed Memory</b>&nbsp;&nbsp;·&nbsp;&nbsp;<b>Local-First Privacy</b>
</p>

<p align="center">
  <img height="26" alt="Platform" src="https://img.shields.io/badge/Platform-macOS%2015%2B%20%7C%20iOS-111827?style=for-the-badge">
  <img height="26" alt="Swift 6" src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white&style=for-the-badge">
  <img height="26" alt="Harness Gates" src="https://img.shields.io/badge/Harness%20Gates-10%2F10%20Verified-16A34A?style=for-the-badge">
  <img height="26" alt="Privacy" src="https://img.shields.io/badge/Privacy-Fail--Safe%20Local-0284C7?style=for-the-badge">
</p>

---

- **Built for deep work, not just chat.** Native Pomodoro & planning engine, distraction blocker, and white noise — paired with an AI supervisor that knows when to stay silent.
- **Defense-in-Depth Agent Harness.** Tainted-context write downgrade, in-place context budget guard, static KV-prefix telemetry, 4-stage multimodal vision debounce, and human-edit immunity baked directly into the app runtime.
- **Verify before ship — inside the app.** Ships with a built-in Boundary + Retention regression suite (`AgentRegressionEvaluator`) and deterministic OCR / briefing quality gates.

---

## Why TodayFocus Harness?

General-purpose personal agents (like [Linger](https://github.com/simplexai-labs/linger)) focus on heavy local MoE inference engines (`PolyStrata`) and cross-app GUI automation (`Cua`). **Focus workspaces have a different — and stricter — failure mode:**

1. **A false distraction alert ruins 45 minutes of flow.** Calling a VLM on every screen tick is slow, noisy, and burns local GPU/API budget.
2. **Untrusted external data poisons long-term memory.** Reading emails, calendars, chats, or third-party `mcp__*` outputs in the same loop as memory writes creates prompt-injection & entity-resurrection risks.
3. **Oversized tool outputs crash small/local context windows.** Raw dumps trigger HTTP 400 errors or silent truncation without telling the model how to narrow its query.

**TodayFocus solves these at the Harness layer** — treating safety guardrails, budget protection, flow preservation, and regression gates as first-class primitives rather than prompt wishes.

---

## Focus Software Leaderboard

<img src="docs/readme/focus-app-leaderboard.png" width="100%" alt="Focus Software Leaderboard: TodayFocus ranked #1 (10/10 100%) on Focus + AI Harness capabilities vs AI Calendar Planners (3/10 30%), General Local Agents (3/10 30%), Pomodoro Timers (2/10 20%), and Strict App Blockers (1/10 10%).">

<details open>
<summary><b>Category Breakdown:</b> Why TodayFocus ranks #1 across 10 Focus + AI capabilities</summary>

<table>
  <tr>
    <th align="center" width="600">Rank</th>
    <th align="left" width="2600">Category / Representative Apps</th>
    <th align="center" width="1200">Score</th>
    <th align="left" width="5600">Focus + AI Capability Coverage</th>
  </tr>
  <tr>
    <td align="center"><b>#1</b></td>
    <td><b>TodayFocus</b><br><sub>(Swift 6 Native · Focus + AI Harness)</sub></td>
    <td align="center"><b>10 / 10</b></td>
    <td>
      Native timer/planner/blocker + 4-stage vision focus debounce + 0-token allowlist/dHash cache + local privacy vault exclusion + in-place <code>ContextBudgetGuard</code> + tainted-context escalation + human-edit lock + AIMD scheduler + <code>Clue → Rule</code> learning + opt-in local ecosystem bridges
    </td>
  </tr>
  <tr>
    <td align="center"><b>#2</b></td>
    <td><b>AI Calendar Planners</b><br><sub>Motion / Sunsama / Akiflow</sub></td>
    <td align="center"><b>3 / 10</b></td>
    <td>
      Task/horizon planning + calendar/email sync + cloud auto-scheduling; lacks local privacy vault exclusion, multimodal focus vision guard, and governed memory harness
    </td>
  </tr>
  <tr>
    <td align="center"><b>#3</b></td>
    <td><b>General Local Agents</b><br><sub>e.g. Linger / Another Me</sub></td>
    <td align="center"><b>3 / 10</b></td>
    <td>
      Proactive <code>Clue → Rule</code> learning + model scheduling + mail/chat bridges; built as a general assistant rather than a native focus timer/blocker with vision debounce &amp; tainted-write harness
    </td>
  </tr>
  <tr>
    <td align="center"><b>#4</b></td>
    <td><b>Pomodoro &amp; Task Timers</b><br><sub>TickTick / Forest / Focus To-Do</sub></td>
    <td align="center"><b>2 / 10</b></td>
    <td>
      Focus timer/task planning + basic distraction blocking &amp; white noise; no AI vision supervision or governed memory harness
    </td>
  </tr>
  <tr>
    <td align="center"><b>#5</b></td>
    <td><b>Strict App &amp; Site Blockers</b><br><sub>Opal / Freedom / Cold Turkey</sub></td>
    <td align="center"><b>1 / 10</b></td>
    <td>
      Strong app/website blocking; no task planner, local ecosystem perception, or AI harness
    </td>
  </tr>
</table>

</details>

---

## Harness Leaderboard: Focus-First Safety & Control

<img src="docs/readme/harness-leaderboard.png" width="100%" alt="TodayFocus Harness Leaderboard: Focus-safety and guardrail coverage across 3 architectures (TodayFocus Harness 10/10 100%, General Local Agents e.g. Linger 3/10 30%, Standard ReAct Wrappers 1/10 10%).">

> Ranked by verifiable **Harness Control & Safety Gate Coverage** inspected directly in source code (`10` concrete engineering mechanisms). Note that general personal-agent stacks like Linger lead in their own domain (local MoE expert offloading via `PolyStrata`/`BasinKV`, cross-app GUI control via `Cua`, and multi-agent `team.md`), and TodayFocus explicitly adapts Linger's preemptive `Model Scheduling` and `Clue → Rule` proactive delivery model while extending far deeper on runtime safety, context defense, and focus-flow protection.

<details open>
<summary><b>Leaderboard:</b> How TodayFocus Harness compares against general personal agents &amp; standard ReAct wrappers</summary>

<table>
  <tr>
    <th align="center" width="600">Rank</th>
    <th align="left" width="2600">Harness / Stack</th>
    <th align="center" width="1400">Focus &amp; Safety Gates</th>
    <th align="left" width="5400">Key Differentiator (Code-Verified)</th>
  </tr>
  <tr>
    <td align="center"><b>#1</b></td>
    <td><b>TodayFocus Harness</b><br><sub>(Focus-First Native Runtime)</sub></td>
    <td align="center"><b>10 / 10</b></td>
    <td>
      Tainted-context write escalation · Fail-closed side-channel · In-place <code>ContextBudgetGuard</code> · 4-stage vision debounce · Human-edit immunity &amp; user-revoked SHA-256 blacklist · Runtime Boundary/Retention gate
    </td>
  </tr>
  <tr>
    <td align="center"><b>#2</b></td>
    <td><b>General Local Agent Stacks</b><br><sub>(e.g. Linger / Another Me)</sub></td>
    <td align="center"><b>2–3 / 10</b><br><sub>(Focus/Guardrail Axis)</sub></td>
    <td>
      Strong model–engine co-design (<code>PolyStrata</code> / <code>BasinKV</code>), preemptive model scheduling, <code>Clue → Rule</code> proactive learning, <code>Wiki + Originals</code> RRF retrieval, and desktop GUI control (<code>Cua</code>); lacks focus-flow vision debounce, tainted-context write escalation, and native focus UX
    </td>
  </tr>
  <tr>
    <td align="center"><b>#3</b></td>
    <td><b>Standard ReAct / MCP Wrappers</b><br><sub>(Prompt-Only Loops)</sub></td>
    <td align="center"><b>1–2 / 10</b></td>
    <td>
      Basic tool-calling loop; typically lacks tainted-context isolation, budget error replacement, early-stop detection, and deterministic regression gates
    </td>
  </tr>
</table>

</details>

<details open>
<summary><b>Gate-by-Gate Matrix:</b> 10 inspectable Harness mechanisms in TodayFocus</summary>

| # | Harness Gate | What It Enforces | Source Module |
| :-: | :--- | :--- | :--- |
| 1 | **Tainted-Context Write Downgrade** | Any external `mcp__*` call marks the turn `contextIsTainted = true`, automatically escalating `.medium` writes (`postpone_card`, `store_memory`) to `.high` human approval | [`MemoryProposalReviewer.swift`](Apps/FocusSessionApp/Memory/MemoryProposalReviewer.swift) |
| 2 | **Human-Edit Immunity &amp; Revocation Blacklist** | Entries with `editedByHuman == true` cannot be silently overwritten by AI; deleted/rejected items enter SHA-256 `revokedContentHashes` to block re-proposal | [`MemoryProposalReviewer.swift`](Apps/FocusSessionApp/Memory/MemoryProposalReviewer.swift) |
| 3 | **Fail-Closed Background Reviewer** | Background memory review refuses to silently fall back to paid cloud LLMs without explicit consent, restricting autonomous side-channel passes to loopback endpoints | [`AIWorkspaceBriefingService.swift`](Apps/FocusSessionApp/Perception/AIWorkspaceBriefingService.swift) |
| 4 | **In-Place `ContextBudgetGuard`** | Intercepts single tool outputs `> 3,600` chars or cumulative context `> 26,000` chars, replacing them in-place with head/tail previews + query-narrowing guidance | [`AIWorkspaceBriefingService.swift`](Apps/FocusSessionApp/Perception/AIWorkspaceBriefingService.swift) |
| 5 | **Static KV-Prefix &amp; Early-Stop Guard** | Splits static system prompt from dynamic `<agent_status>` bar, tracks SHA-256 prefix stability across turns, and intercepts premature "I'll check later" non-tool stalls | [`AIWorkspaceBriefingService.swift`](Apps/FocusSessionApp/Perception/AIWorkspaceBriefingService.swift) |
| 6 | **Fail-Safe Privacy &amp; Tag Neutralization** | Default-blocks password managers/wallets (`1Password`, `Keychain`, etc.), redacts API keys/IDs/phones, neutralizes fake boundary tags, and wraps payloads as `DATA_ONLY` | [`PerceptionExclusionManager.swift`](Apps/FocusSessionApp/Perception/PerceptionExclusionManager.swift) |
| 7 | **4-Stage Vision Focus Debounce** | `0-Token metadata allowlist` → `dHash frame reuse` → `sliding-window N-strike debounce` → user "I'm researching" feedback saved to boundary regression cases | [`AIVisionCoordinator.swift`](Apps/FocusSessionApp/AIVision/AIVisionCoordinator.swift) |
| 8 | **Preemptive AIMD Model Scheduler** | Priority lanes (`toolApproval > interactiveChat > visionAudit > briefingScan > backgroundMaintenance`) with soft-cap fast lane and AIMD concurrency control | [`LocalModelScheduler.swift`](Apps/FocusSessionApp/AIVision/LocalModelScheduler.swift) |
| 9 | **Proactive `Clue → Rule` Delivery Engine** | 3-way delivery (`tell_now` / `follow_up_later` / `stay_silent`), quiet-hour window matching, and `≥ 2` pushback clues promoted during nightly review | [`ProactiveRuleEngine.swift`](Apps/FocusSessionApp/Perception/ProactiveRuleEngine.swift) |
| 10 | **Runtime Boundary &amp; Retention Gate + Diff Rollback** | Built-in `AgentRegressionEvaluator` verifies 6 Boundary + 5 Retention gates; `ExamMemoryStore` records append-only events &amp; cross-restart revision rollbacks | [`AgentRegressionEvaluator.swift`](Apps/FocusSessionApp/AIVision/AgentRegressionEvaluator.swift) |

</details>

---

## Verified Runtime Gates &amp; Test Scorecard

<img src="docs/readme/runtime-gates-scorecard.png" width="100%" alt="Regression and Quality Gates: 100% pass rate across 63 verified tests and runtime checks (AgentRegressionEvaluator 11/11, WeChatCaptureQualityTests 23/23, FocusSessionCoreTests 13/13, WeChatBriefingCardTests 10/10, AccountViewModelTests 6/6).">

All counts below are from real local `swift test` and `xcodebuild test` runs on the sanitized codebase:

| Suite / Gate | Scope | Verified Result | Source |
| :--- | :--- | :---: | :--- |
| **`AgentRegressionEvaluator` Suite** | 6 Boundary Set gates (anti-resurrection, tainted downgrade, PII guard, human-edit lock, WeChat junk gate, early-stop) + 5 Retention Set gates (BM25 retrieval, normal apps, integrity) | **11 / 11 PASS** | [`AgentRegressionEvaluator.swift`](Apps/FocusSessionApp/AIVision/AgentRegressionEvaluator.swift) |
| **`WeChatCaptureQualityTests`** | Spatial OCR classification (`chatting` vs `article` vs `other`), bubble merging, junk-article rejection | **23 / 23 PASS** | [`WeChatCaptureQualityTests.swift`](Tests/FocusSessionAppTests/WeChatCaptureQualityTests.swift) |
| **`FocusSessionCorePackageTests`** | Cross-platform session state machine (`SessionReducer`), deep links, analytics calculator | **13 / 13 PASS** | [`Packages/FocusSessionCore/Tests`](Packages/FocusSessionCore/Tests) |
| **`WeChatBriefingCardTests`** | Deterministic briefing card reconciliation, deduplication, legacy dirty-card purging | **10 / 10 PASS** | [`WeChatBriefingCardTests.swift`](Tests/FocusSessionAppTests/WeChatBriefingCardTests.swift) |
| **`AccountViewModelTests`** | Session restore, local profile fallback, bio persistence, sign-out state machine | **6 / 6 PASS** | [`AccountViewModelTests.swift`](Tests/FocusSessionAppTests/AccountViewModelTests.swift) |

---

## Cool Features

### 1. 4-Stage Focus Vision Pipeline (Zero False-Positive Interruptions)

<img src="docs/readme/anim-vision-debounce.gif" width="100%" alt="Animated walkthrough of the 4-stage Focus Vision pipeline: 0-Token Allowlist, Perceptual dHash Frame Reuse, N-Strike Sliding Window Debounce, and Boundary Feedback Regression Gate.">

<details>
<summary><b>Interactive signal timeline:</b> how the 4-stage filter keeps deep work uninterrupted</summary>

<img src="docs/readme/proactive-focus-flow.png" width="100%" alt="Focus-Flow Protection: 4-Stage Filter timeline (0-Token Allowlist, Screen dHash Reuse, N-Strike Debounce, Tainted Escalation) and Your Focus Guard live approval state.">

</details>

### 2. Context &amp; Taint Defense Loop (`ContextBudgetGuard` + Tainted-Context Isolation)

<img src="docs/readme/anim-tainted-budget.gif" width="100%" alt="Animated trace of Context and Taint Defense: ContextBudgetGuard replaces oversized payloads in-place, PII and fake XML tags are neutralized, external mcp__* turns escalate writes to human approval, and human-edited items remain locked.">

<details>
<summary><b>Baseline vs TodayFocus Harness:</b> why unbounded ReAct loops break on untrusted inputs</summary>

<img src="docs/readme/tainted-budget-architecture.png" width="100%" alt="Context and Memory Defense: Standard ReAct Loop baseline vs With TodayFocus Harness (ContextBudgetGuard 3,600 chars in-place replacement, Tainted-Context Reviewer Fail-Closed escalation, ExamMemoryStore human-edit immunity and revision rollback).">

</details>

### 3. Focus Scheduler &amp; Habit Evolution (`LocalModelScheduler` + `Clue → Rule`)

<img src="docs/readme/anim-proactive-evolution.gif" width="100%" alt="Animated walkthrough of LocalModelScheduler soft-cap preemption and ProactiveRuleEngine Clue-to-Rule overnight habit learning.">

### 4. Defense-in-Depth Focus + AI Architecture

```text
┌───────────────────────────────────────────────────────────────────────────────┐
│  Native macOS / iOS SwiftUI App · Focus Timer · Horizon Plan · App Blocker   │
└──────────────────────────────────┬────────────────────────────────────────────┘
                                   │
          ┌────────────────────────┴────────────────────────┐
          ▼                                                 ▼
┌──────────────────────────────────────────┐   ┌────────────────────────────────┐
│  Perception &amp; Guardrail Layer            │   │  Briefing &amp; Memory Harness     │
│  • PerceptionExclusionManager (PII/Vault)│   │  • Static KV Prefix + SHA-256  │
│  • 4-Stage Vision Focus Debounce         │   │  • ContextBudgetGuard (3.6k)   │
│  • WeChatCaptureSanitizer (Layout OCR)   │   │  • Tainted-Context Escalation  │
│  • LocalModelScheduler (Priority + AIMD) │   │  • Proposer-Reviewer + Rollback│
└──────────────────────────────────────────┘   └────────────────────────────────┘
```

### 5. Focus Workspace &amp; Blocker

| Current Session | Plan |
| --- | --- |
| ![Current session](docs/readme/current-session.jpg) | ![Plan dashboard](docs/readme/plan-dashboard.jpg) |

| Blocker | Analytics |
| --- | --- |
| ![Blocker dashboard](docs/readme/blocker-dashboard.jpg) | ![Analytics dashboard](docs/readme/analytics-dashboard.jpg) |

- **Daily Task &amp; Horizon Planning**: Today capture, priority tags, subtasks, and timeline goal decomposition.
- **Active Focus &amp; Distraction Blocker**: Dial timer, white noise &amp; sound cues, distraction blocker, and 4-stage AI vision focus supervision.
- **Opt-In Local Ecosystem Bridges**: On-demand connectors for Apple Calendar/Reminders/Notes, Gmail, QQ Mail (IMAP), AnkiConnect, WeChat OCR briefing sanitization, and MCP servers — all gated by `PerceptionExclusionManager` and `MemoryProposalReviewer`.

---

## Project Structure

- `Apps/FocusSessionApp`: macOS SwiftUI app, Agent Harness, Memory Store, Perception bridges, and 3D HomeGame
- `Apps/FocusSessionMobileApp`: iOS companion app target
- `Apps/FocusSessionHelper`: macOS helper target
- `Extensions/FocusSessionSafari`: Safari blocker extension
- `Packages/FocusSessionCore`: Shared Swift package for domain models, session reducer, analytics, and `todayfocus://` deep links
- `Packages/GLTFSceneKit`: SceneKit VRM/glTF loader (MIT)
- `Tests`: App-level unit &amp; regression tests
- `Tools`: Design-token audit (`Tools/design-audit/audit.py`), release builder (`Tools/build-release.sh`), and QA verification scripts

---

## Quick Start

### Requirements

- macOS 15.0+ &amp; Xcode 16+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### 1. Generate &amp; Open Project

```bash
xcodegen generate
open FocusSession.xcodeproj
```

### 2. Optional Local Configuration (Zero Secrets Committed)

- **Signing**: By default, `Config/Shared.xcconfig` disables signing so local automation and CI build cleanly. For signed builds, copy `Config/LocalSigning.xcconfig.example` to `Config/LocalSigning.xcconfig` and set `FOCUSSESSION_DEVELOPMENT_TEAM`.
- **AI Vision**: Configure local Ollama (`http://127.0.0.1:11434`, e.g., `qwen2.5-vl:7b`) or your own OpenAI-compatible endpoint inside **Settings › AI Vision**.
- **Cloud Sync (Optional)**: Set `TODAYFOCUS_SUPABASE_URL` and `TODAYFOCUS_SUPABASE_ANON_KEY` in your scheme environment or `UserDefaults` if you self-host Supabase sync.

### 3. Run Tests

```bash
# Core domain Swift package tests
cd Packages/FocusSessionCore && swift test

# Design token audit
python3 Tools/design-audit/audit.py
```

For macOS app test suites (using `-skipMacroValidation` when running from sandboxed CLI environments):

```bash
xcodebuild test \
  -project FocusSession.xcodeproj \
  -scheme FocusSessionApp \
  -destination 'platform=macOS,arch=arm64' \
  -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox' \
  -only-testing:FocusSessionAppTests/WeChatCaptureQualityTests \
  -only-testing:FocusSessionAppTests/WeChatBriefingCardTests \
  -only-testing:FocusSessionAppTests/AccountViewModelTests
```
