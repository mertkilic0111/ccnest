---
name: check
description: Post-change audit. Runs security-scanner, auth-checker, impact-analysis in parallel, smoke-runs changed handlers, and marks the session as audited.
---

# /check

Post-change audit. Runs after edits to verify nothing was broken before the session ends. The Stop hook (`enforce-postcheck.sh`) will block session-end until this command has been run on the current batch of changes.

## When to run

- Automatically enforced at session end if any files were edited.
- Manually, any time you want to confirm a batch of edits is safe before moving on.
- After a batch-editor run, to verify nothing downstream broke.

## Inputs

- `.claude/state/changed-files.log` — the list of files edited this session.
- `.claude/state/project-map.json` — project conventions used by the scanners.
- `.claude/state/fingerprint.json` — language and framework.

## Procedure

### Step 1 — Load state

Read `.claude/state/changed-files.log`. If empty, print "no changes to audit" and exit.

Read `.claude/state/project-map.json` and `.claude/state/fingerprint.json` to confirm the project's conventions are available. If `project-map.json` is missing, continue but note that scanners will fall back to universal checks.

### Step 2 — Read relevant rules

Before dispatching agents, read in the main session:
- `.claude/rules/read-before-write.md`
- `.claude/rules/input-security.md` (the scanner uses it as the check taxonomy)
- `.claude/rules/data-flow-analysis.md` if any changed file is in `entry_points_dir`

### Step 3 — Parallel audit

Spawn these three agents **in parallel** (single turn, three Agent calls). Each receives the changed-files list as context:

1. `security-scanner` — 8 adaptive + universal checks.
2. `auth-checker` — middleware presence on every changed entry point.
3. `impact-analysis` — blast radius for each changed file, depth 3.

Do not run them sequentially. Do not spawn any subagent from inside these agents (they are leaves).

### Step 4 — Aggregate results

When all three reports return, merge them into a single view grouped by file:

```
<file-path>
  security:  <findings|clean>
  auth:      <findings|clean>
  impact:    <risk level, top callers>
```

### Step 5 — Fix chain (sequential, only on CRITICAL or HIGH)

If any CRITICAL or HIGH finding exists, the main session proposes concrete fixes one at a time, smallest first:

1. Read the offending file.
2. Apply the minimal fix using the project's own helpers (from project-map).
3. Re-run the single responsible agent against the single file to confirm the fix.
4. Move to the next finding.

Do not batch fixes unless `duplicate-detector` confirmed the pattern appears in 3+ files — in which case dispatch `batch-editor` with an explicit rationale.

### Step 6 — Smoke test (if endpoints changed)

If any changed file is under `entry_points_dir`, spawn `smoke-runner`. Let it run existing fixtures and author new ones for uncovered handlers. Report pass/fail counts.

### Step 7 — Mark audited

If the audit ends with zero CRITICAL and zero HIGH findings (or all findings have been fixed in this same run):

```bash
touch .claude/state/post-audit-done.flag
```

This tells `enforce-postcheck.sh` that the current batch is safe and the session can end.

If findings remain unresolved, do NOT touch the flag. The Stop hook will block on the next attempt and remind the user to continue fixing.

### Step 8 — Summary

Print a summary in ≤200 words:

```
## /check summary

files audited:    <n>
security:         <clean | <n> findings>
auth:             <clean | <n> findings>
impact:           <max risk level>
smoke:            <n passed, <n> failed, <n> authored>

fixes applied:    <n>
flag set:         <yes | no — remaining work: ...>

next:             <merge-ready | fix X before merge | run /scan for sweep>
```

## Rules

- Never skip Step 3 even if the changeset is small. Parallel execution is cheap and catches cross-cutting issues.
- Never mark the post-audit flag if any unresolved HIGH or CRITICAL remains.
- Never touch files not listed in `changed-files.log` unless a finding explicitly points at them.
- The main session does all editing. Agents report.
