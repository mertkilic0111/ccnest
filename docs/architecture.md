# Architecture

ccnest is a five-layer kit that sits on top of Claude Code. Every layer is optional in isolation — it is the composition that prevents the "AI edits without reading" failure mode. This document walks through each layer, names its files, and explains how the layers talk to each other.

## The five layers

```
┌─────────────────────────────────────────────────────────┐
│  Layer 5: Commands      /check  /baseline  /scan  ...   │
├─────────────────────────────────────────────────────────┤
│  Layer 4: Agents        security-scanner, auth-checker, │
│                         impact-analysis, link-checker,  │
│                         smoke-runner, duplicate-detector│
├─────────────────────────────────────────────────────────┤
│  Layer 3: Rules         read-before-write, input-sec,   │
│                         data-flow, smoke-test, triggers │
├─────────────────────────────────────────────────────────┤
│  Layer 2: Hooks         track-changes, enforce-postcheck│
│                         intent-router, session-report   │
├─────────────────────────────────────────────────────────┤
│  Layer 1: Fingerprint   fingerprint.json  project-map   │
└─────────────────────────────────────────────────────────┘
```

Every layer above can read from Layer 1. That is the single rule that makes the rest of the architecture coherent: nothing is hardcoded to a framework, because anything framework-specific is derivable from the fingerprint and the project map.

## Layer 1 — Fingerprint (the brain)

Files:
- `.claude/state/fingerprint.json` — written by `fingerprint.sh` (fast, grep-based).
- `.claude/state/project-map.json` — written by `fingerprint-agent` (deep, reads code).
- `.claude/state/system-analysis.md` — human-readable companion.

Purpose: one machine-readable snapshot of the project's conventions — primary language, framework, auth middleware, sanitize function, DB access pattern, entry-points directory. Every upstream layer (hooks, rules, agents, commands) reads these files before making a decision.

`fingerprint.sh` runs in seconds and populates `fingerprint.json` with best-effort hypotheses. `fingerprint-agent` runs on demand, verifies or corrects those hypotheses, enumerates entry points, and writes the richer `project-map.json` alongside `system-analysis.md`. When the two disagree, the deep agent wins — it read actual code; the fast script only grepped.

If Layer 1 is missing, upstream layers degrade gracefully: scanners fall back to universal checks, hooks print warnings but never block, and commands ask whether to run `/update-ecosystem` first.

## Layer 2 — Hooks (enforcement)

Files: `.claude/hooks/track-changes.sh`, `enforce-postcheck.sh`, `intent-router.sh`, `session-report.sh`.

Hooks are shell scripts that Claude Code runs at specific lifecycle events. They are the only layer in ccnest that can actually stop a session from ending. Their job is to make the workflow self-enforcing so the user never has to remember to run a command manually.

| Event | Hook | Behavior |
|---|---|---|
| `SessionStart` | `session-report.sh` | Prints version + fingerprint summary + compaction reminder. Fires on every session, including after context compaction. |
| `UserPromptSubmit` | `intent-router.sh` | Classifies the prompt as CHANGE or QUERY. CHANGE injects workflow context. QUERY stays silent. |
| `PostToolUse` (Edit\|Write\|MultiEdit) | `track-changes.sh` | Appends the modified file to `changed-files.log`. Invalidates the post-audit flag. |
| `Stop` | `enforce-postcheck.sh` | Blocks if edits exist and no post-audit flag. Gracefully gives up after 3 attempts. |

Hooks never edit files. They only read state, write state, and emit context. They tolerate missing state files and never crash a session.

## Layer 3 — Rules (guidance)

Files: `.claude/rules/read-before-write.md`, `data-flow-analysis.md`, `input-security.md`, `smoke-test-rules.md`, `auto-trigger-rules.md`.

Rules are short markdown files the agent reads lazily. Each rule has a clear trigger condition (when to load it) described in `auto-trigger-rules.md`. They exist to keep CLAUDE.md short — instead of stuffing every policy into the always-loaded project memo, ccnest keeps CLAUDE.md under 60 lines and puts the details behind rule files that only load when the task actually needs them.

The five rules are deliberately generic. Project-specific tuning lives in `project-map.json`, not in rule files. A rule says "use the project's sanitize function"; the map says "that function is named `cleanInput()` and lives in `lib/sanitize.php:14`."

## Layer 4 — Agents (specialists)

Files: `.claude/agents/*.md` (8 core agents plus any generated ones).

Agents are specialized Claude instances invoked via the Agent tool. Each agent has a single responsibility, a fixed report format, and a short description (under 200 characters) so Claude Code's router can pick the right one.

The eight core agents:

- **security-scanner** — 8 checks; checks 1–3 adapt to the project map, 4–8 are universal.
- **auth-checker** — verifies middleware on every entry point.
- **impact-analysis** — walks the reference graph 3 levels deep.
- **link-checker** — verifies every import resolves.
- **smoke-runner** — executes fixtures and authors new ones (`.claude/fixtures/` only).
- **duplicate-detector** — finds 3+ file repetitions.
- **batch-editor** — the only agent allowed to edit multiple files, and only after a mandatory dry-run.
- **fingerprint-agent** — writes project-map.json and system-analysis.md.

Every agent follows three hard rules:
1. Read-only by default. Exceptions (`smoke-runner`, `fingerprint-agent`, `batch-editor`) are fenced to specific directories.
2. No nested subagent spawning — the main session is the only orchestrator.
3. Fixed report format. Commands depend on consistent output.

Project-specific agents (for example `payment-auditor`, `upload-scanner`) are generated from `core/templates/agent.md.tmpl` by `generate.sh`. Generated agents are protected from `update.sh` — user-authored agents never get overwritten.

## Layer 5 — Commands (orchestration)

Files: `.claude/commands/check.md`, `baseline.md`, `scan.md`, `report.md`, `update-ecosystem.md`.

Commands are slash-invokable workflows. They are the top of the stack: the main Claude session reads the command definition, orchestrates a set of agents in parallel, aggregates the results, and writes the summary.

| Command | Timing | What it does |
|---|---|---|
| `/baseline` | before editing | Parallel impact + security + auth on target files, plus main-agent data-flow walkthrough. Produces a change plan. |
| `/check` | after editing | Parallel security + auth + impact on changed files. Sequential fix chain on CRITICAL/HIGH. Marks the post-audit flag. |
| `/scan [variant]` | manual | Full-tree sweep. Variants: `security`, `auth`, `impact <sym>`, `duplicate`, `all`. |
| `/report [pdf]` | manual | View or export the latest `/scan` report. |
| `/update-ecosystem` | manual | Re-runs `fingerprint.sh`, invokes `fingerprint-agent`, diffs, recommends generations. |

Commands are the only layer where parallel agent dispatch happens. Rule 4 (no nested spawn) means the agent _cannot_ dispatch another agent — the main session, acting on a command, is the only dispatcher.

## How a session flows

```
1. User opens Claude Code in a project.
2. SessionStart hook prints fingerprint summary + compaction reminder.
3. User submits a prompt: "add a refund handler".
4. UserPromptSubmit hook detects CHANGE keywords → injects workflow context
   reminding the agent to read project-map + run /baseline first.
5. Main session reads project-map.json and runs /baseline:
   - spawns impact-analysis, security-scanner, auth-checker in parallel
   - performs the 8-step data-flow walkthrough in the main agent
   - produces a change plan
   - touches pre-audit-done.flag
6. Main session makes the edits.
7. PostToolUse hook appends each edited file to changed-files.log and
   removes post-audit-done.flag.
8. User says "looks good, we're done".
9. Stop hook notices changed-files.log has entries and no post-audit flag:
   blocks with instructions to run /check.
10. Main session runs /check:
    - parallel security-scanner + auth-checker + impact-analysis on changed files
    - sequential fix chain on any HIGH/CRITICAL findings
    - smoke-runner if endpoints were touched
    - touches post-audit-done.flag
11. Main session ends cleanly.
```

## Principles worth preserving

- **Zero runtime dependencies.** Every script is bash. The only soft dependency is `python3` for JSON merge in `install.sh` and `update.sh`; both fall back to warning the user on manual merge.
- **English only, generic examples.** No project-specific names leak into core. All examples use names like `User`, `Order`, `cleanInput()`, `authMiddleware`.
- **Lazy loading.** CLAUDE.md stays under 60 lines. Rules are only read when triggered. Agent descriptions are under 200 characters.
- **Fingerprint-first.** No layer hardcodes a framework. Adaptation happens via `project-map.json`.
- **Main agent orchestrates.** Subagents do not spawn subagents. This keeps blast radius bounded and context traceable.
