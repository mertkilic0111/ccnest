---
name: baseline
description: Pre-change analysis. Reads targets, inspects project map, runs impact/security/auth in parallel, performs a data-flow walkthrough, and produces a change plan.
---

# /baseline

Pre-change reconnaissance. Run this BEFORE making edits on a file or symbol you do not yet fully understand. It produces the context the main session needs to write a safe, project-appropriate patch.

## When to run

- Before editing a handler, route, controller, or view for the first time in a session.
- Before modifying auth, session, or DB-query code.
- Before refactoring a function with 5+ callers.
- Whenever the user asks for "a small change" in a file you have not already read.
- The `auto-trigger-rules.md` rule has the full list.

## Inputs

- Targets specified by the caller: file paths, symbol names, or a combination.
- `.claude/state/project-map.json`
- `.claude/state/fingerprint.json`

## Procedure

### Step 1 — Locate targets

If the caller gave file paths, confirm they exist.

If the caller gave a symbol name, grep the repository (excluding `node_modules`, `vendor`, `.git`, `.claude`, `dist`, `build`, `__pycache__`, `.venv`, `venv`) and list every file that defines or references it.

If the caller gave a vague description, ask the user to narrow it — do not guess.

### Step 2 — Read the project map

Read `.claude/state/project-map.json`. Record the values the patch will likely touch:
- `sanitize_function` — the project's input cleaner.
- `auth_middleware` — the project's guard.
- `db_access` — the DB access pattern.
- `entry_points_dir` — where routes live.
- `conventions` — naming, error handling, logging, config.

If the map does not exist, run `/update-ecosystem` first and restart the baseline. Do not proceed without a map on non-trivial changes.

### Step 3 — Read the target files

Open every target file in the main session (not inside a subagent). Read the full file, not just the function you plan to edit — context from earlier lines matters.

### Step 4 — Parallel analysis

Spawn these three agents **in parallel**, each scoped to the targets:

1. `impact-analysis` — blast radius, depth 3, per target symbol or file.
2. `security-scanner` — current security posture of the target files (not the whole tree).
3. `auth-checker` — if any target is under `entry_points_dir`.

### Step 5 — Data-flow walkthrough (main agent)

Read `.claude/rules/data-flow-analysis.md`. Then, for every target handler or helper, perform the 8-step walkthrough **in the main session** — do not delegate it to a subagent. Write the trace in the session:

```
entry:      <function>
auth:       <guard or NONE>
validate:   <validator or NONE>
sanitize:   <project's helper or NONE>
logic:      <short summary>
persist:    <pattern>
response:   <shape + encoding>
error:      <path + info exposure>
```

### Step 6 — Risk + plan

From the three agent reports + the walkthrough, produce a change plan:

```
## baseline: change plan

Targets:
  - <file1>
  - <symbol2>

Current patterns (from project map):
  sanitize: <name>
  auth:     <name>
  db:       <pattern>

Current findings (before any edit):
  <n> security, <n> auth, <n> impact

Data flow trace:
  <the 8-line trace>

Risk:     <LOW | MEDIUM | HIGH | CRITICAL>

Plan:
  1. <step>
  2. <step>
  3. <step>

Files to read first (in order):
  - <path>
  - <path>

Files likely to be edited:
  - <path>

Rollback strategy:
  <one sentence: isolated edit + /check, or revert the commit>
```

### Step 7 — Mark baseline done

```bash
touch .claude/state/pre-audit-done.flag
```

This lets the main session track that the baseline ran. It does not interact with the Stop hook — that hook checks the post-audit flag only.

## Rules

- Step 5 is main-agent-only. Subagents cannot hold enough context to trace cross-file data flow.
- Do not edit any files during `/baseline`. It is read-only by definition.
- Do not mark the flag if any step was skipped — an incomplete baseline is misleading.
- If the risk is CRITICAL, explicitly recommend the user pause and confirm the plan before you start editing.
