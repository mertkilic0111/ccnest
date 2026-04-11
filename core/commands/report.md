---
name: report
description: View or export the latest /scan report. Read-only — renders .claude/state/scan-report.html and optionally converts it to PDF. Never re-runs scanners.
---

# /report

Replay the most recent `/scan` result without re-running any scanner. The HTML artifact is produced by `/scan` Step 6; `/report` only reads it.

## Usage

```
/report           # render scan-report.html inline
/report pdf       # convert scan-report.html → scan-report.pdf
```

## Inputs

- `.claude/state/scan-report.html` — written by `/scan` Step 6.
- `.claude/state/fingerprint.json` — used only to compare timestamps for the stale check.

## Procedure

### Step 1 — Locate the report

Check that `.claude/state/scan-report.html` exists. If it does not, print:

```
No scan report found. Run /scan first.
```

and exit. Do not spawn any agent and do not attempt to regenerate the file.

### Step 2 — Staleness check

Parse the `generated` timestamp from the HTML frontmatter. Compare it against `fingerprint.json`'s mtime and against `.claude/state/changed-files.log` (if present). If either is newer than the report, prepend a warning to the output:

```
⚠ scan-report.html is stale (generated <age> ago, project changed since). Re-run /scan for fresh results.
```

Continue anyway — the user asked to see what is on disk.

### Step 3 — Dispatch by mode

#### Mode: view (default)

Render `scan-report.html` inline. Preserve the severity tables, duplicate clusters, and the top-5 list in the same order as the file. Do not re-rank, re-group, or drop rows. If the terminal cannot show colors, keep the severity labels as plain text headings.

#### Mode: pdf

Convert the HTML to PDF and write it to `.claude/state/scan-report.pdf`. Use the first available tool on the host:

1. `wkhtmltopdf .claude/state/scan-report.html .claude/state/scan-report.pdf`
2. `chromium --headless --disable-gpu --print-to-pdf=.claude/state/scan-report.pdf .claude/state/scan-report.html`
3. `google-chrome --headless --disable-gpu --print-to-pdf=.claude/state/scan-report.pdf .claude/state/scan-report.html`

If none are available, print the list of tools tried and stop — do not fabricate a PDF. On success print:

```
PDF saved → .claude/state/scan-report.pdf
```

### Step 4 — Summary line

After rendering (or exporting), print a one-line footer with the report's `generated` timestamp, `variant`, and `scope` so the user knows which sweep they are looking at.

## Rules

- `/report` is read-only. It must never spawn `security-scanner`, `auth-checker`, `duplicate-detector`, or any other agent.
- Never edit `scan-report.html`. If it is malformed, print the parse error and ask the user to re-run `/scan`.
- Never write anywhere outside `.claude/state/`. The only new file `/report` may create is `scan-report.pdf`.
- Do not combine `/report` with `/scan` or `/check` in the same turn — `/report` is a passive viewer.
