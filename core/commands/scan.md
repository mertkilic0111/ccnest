---
name: scan
description: Full-project sweep. Variants security|auth|impact|duplicate|all. Runs scanners across the entire tree, not just changed files.
---

# /scan

Project-wide sweep. Unlike `/check` and `/baseline` (which scope to changed or target files), `/scan` runs auditors against the entire source tree.

## Usage

```
/scan                # shorthand for /scan all
/scan security       # security-scanner over everything
/scan auth           # auth-checker over every entry point
/scan impact <sym>   # impact-analysis for a single symbol
/scan duplicate      # duplicate-detector over the tree
/scan all            # security + auth + duplicate, in parallel
```

## Inputs

- `.claude/state/project-map.json`
- `.claude/state/fingerprint.json`

The command ignores `.claude/state/changed-files.log` — this is a full sweep.

## Procedure

### Step 1 — Parse variant

Read the argument after the command. Default to `all`.

### Step 2 — Load context

Read `project-map.json` and `fingerprint.json`. If project-map is missing, print a warning and ask the user whether to run `/update-ecosystem` first. Do not proceed with `security` or `auth` variants without a project-map — fall back only at the user's explicit request.

### Step 3 — Dispatch

#### Variant: security

- Read `.claude/rules/input-security.md`.
- Spawn `security-scanner` with full-tree scope (not changed-files).
- Expect a long report. Do not truncate — findings matter.

#### Variant: auth

- Spawn `auth-checker` with full-tree scope.

#### Variant: impact

- Requires a symbol argument. If the user did not provide one, ask.
- Spawn `impact-analysis` with the symbol as target.

#### Variant: duplicate

- Spawn `duplicate-detector`.

#### Variant: all

- Spawn `security-scanner`, `auth-checker`, and `duplicate-detector` **in parallel**. Do not include `impact` here — that variant needs a target.

### Step 4 — Aggregate

When all agents return, group findings by file and by severity:

```
## /scan <variant> summary

Scope: full tree (<n> files)

### Critical
<file> — <finding>

### High
<file> — <finding>

### Medium
<file> — <finding>

### Info
<file> — <finding>

### Duplicate clusters
- #1 <n files, ~<lines>> — <extraction suggestion>
- #2 ...
```

### Step 5 — Prioritize

At the end of the summary, list the top 5 items to fix first, ranked by severity then by fix cost. Do not recommend mass fixes — the user should choose.

### Step 6 — Persist report

Write the full aggregated result to `.claude/state/scan-report.html` so `/report` can replay it later. Overwrite any previous file — only the latest sweep is kept.

The file must be a standalone HTML document with:

- A frontmatter block at the top containing `generated` (ISO-8601 timestamp), `variant`, and `scope` (file count).
- One table per severity (`Critical`, `High`, `Medium`, `Info`) with columns `File | Line | Finding | Suggested fix`. Omit empty severities.
- A `Duplicate clusters` table with columns `Cluster | Files | ~Lines | Extraction suggestion` when the duplicate variant ran.
- A `Top 5 priorities` ordered list that mirrors Step 5.

Severity headings must be color-coded via inline CSS so the file renders without a stylesheet:

- `Critical` → `#c0392b` (red)
- `High` → `#e67e22` (orange)
- `Medium` → `#f1c40f` (yellow)
- `Info` → `#7f8c8d` (gray)

After writing, print exactly:

```
Report saved → .claude/state/scan-report.html (use /report to view, /report pdf to export).
```

### Step 7 — Optional follow-up

If any cluster of findings shares a pattern that could be fixed in one pass, mention `batch-editor` as an option and supply a concrete pattern/replacement pair the user can review.

## Rules

- Never edit files during `/scan`. It is a read-only command.
- Do not combine `/scan` with `/check` in the same turn — they have different scopes and mixing them produces confusing reports.
- `/scan all` can be slow on large repos. Warn the user if `fingerprint.json` reports more than 5,000 files in scope and ask whether to narrow the variant.
