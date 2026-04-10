---
name: update-ecosystem
description: Refresh fingerprint and project-map. Re-runs fingerprint.sh, invokes fingerprint-agent for deep analysis, and regenerates pending agent suggestions.
---

# /update-ecosystem

Refreshes ccnest's understanding of the project. Run this when the project has changed in ways that invalidate the current fingerprint or project-map — new framework, new ORM, renamed middleware, reorganized entry points.

## When to run

- First thing after pulling a large upstream change.
- After adopting a new library or framework.
- When `doctor.sh` reports a stale fingerprint or missing project-map.
- When scanners start producing false positives that suggest project-map drift.

## Procedure

### Step 1 — Re-run fingerprint.sh

Run the lightweight bash fingerprinter:

```bash
bash .claude/scripts/fingerprint.sh .
```

This overwrites `.claude/state/fingerprint.json` with fresh language, framework, auth, sanitize, and DB signals.

### Step 2 — Diff against the old fingerprint

Before overwriting, the main session should save the previous `fingerprint.json` as `.claude/state/fingerprint.prev.json` and compare the two. Report any fields that changed:

```
## fingerprint diff
- primary_language:  php → php         (unchanged)
- framework:         unknown → laravel (changed)
- auth_middleware:   requireLogin → Auth::check (changed)
- db_access:         pdo-prepared → eloquent-orm (changed)
```

Any change is a signal that the project-map needs to be rebuilt.

### Step 3 — Spawn fingerprint-agent

Dispatch `fingerprint-agent`. It performs deep analysis:
- Verifies (or corrects) the sanitize function hypothesis.
- Verifies the auth middleware hypothesis.
- Verifies the DB access pattern.
- Enumerates entry points.
- Identifies core modules and conventions.
- Writes `.claude/state/project-map.json`, `.claude/state/system-analysis.md`, and `.claude/state/pending-generations.txt`.

### Step 4 — Review discrepancies

When `fingerprint-agent` returns, read its discrepancies list. If the deep analysis disagreed with the fast fingerprint, the deep analysis wins — it read actual code, the fast script only grepped. Update the session's mental model accordingly.

### Step 5 — Generate suggested agents

If `pending-generations.txt` has entries, ask the user whether to materialize them now:

```
Suggested project-specific agents:
  - payment-auditor
  - upload-scanner

Run `bash .claude/scripts/generate.sh` to create them (writes to .claude/agents/generated/).
```

Do not run `generate.sh` automatically — the user should review the suggestions first.

### Step 6 — Summary

```
## /update-ecosystem summary

fingerprint:      <unchanged | updated>
project-map:      <created | refreshed>
system-analysis:  <written>
pending agents:   <n>

discrepancies fixed:
  - <field>: <old> → <new>
  - ...

next:
  - run `bash .claude/scripts/generate.sh` to materialize <n> suggested agents
  - re-run /scan all to refresh findings against the new project-map
```

## Rules

- Never edit project source during this command. It is diagnosis + documentation only.
- Always run `fingerprint.sh` before `fingerprint-agent`. The deep agent uses the fast output as a starting hypothesis.
- If `fingerprint-agent` fails mid-run, preserve the previous `project-map.json` — do not leave the project in a half-mapped state.
- If multiple languages are detected, the primary language's map wins in v0.1. The polyglot warning from install.sh applies.
