# How it works

This document walks through install, a first session, and what the files on disk actually look like after each step. Read `architecture.md` first for the big picture.

## Install

```bash
cd your-project
curl -fsSL https://raw.githubusercontent.com/mertkilic0111/ccnest/main/bin/install.sh | bash
```

What the installer does, in order:

1. **Detect the OS** (Mac, Linux, git-bash on Windows). Mac `sed` and Linux `sed` have incompatible `-i` flags; the installer picks the right form.
2. **Resolve the latest version** from the GitHub Releases API.
3. **Download the tarball** `ccnest-<version>.tar.gz` and extract it to a temp directory. If the download fails, fall back to `git clone`.
4. **Run `fingerprint.sh`** against your project root. This writes `.claude/state/fingerprint.json`.
5. **Copy `core/`** into `.claude/`:
   - `core/agents/*.md` → `.claude/agents/`
   - `core/hooks/*.sh` → `.claude/hooks/`
   - `core/commands/*.md` → `.claude/commands/`
   - `core/rules/*.md` → `.claude/rules/`
   - `core/scripts/*.sh` → `.claude/scripts/`
   - `core/templates/*` → `.claude/templates/`
   - `VERSION` → `.claude/VERSION`
6. **Copy the detected language module** from `lang/<lang>/` into the same `.claude/` subtrees. The language files merge alongside the core files, so a scanner can find both `security-scanner.md` and `php-security.md` in `.claude/agents/`.
7. **Create or merge `CLAUDE.md`.**
   - If `CLAUDE.md` does not exist: create it with the ccnest block wrapped in `<!-- ccnest:start --> / <!-- ccnest:end -->` markers.
   - If it exists without markers: append the block at the end.
   - If it exists with markers: delete the old block content and write the new one between the same markers. User content outside the markers is never touched.
8. **Create or merge `.claude/settings.json`.**
   - If missing: copy the template.
   - If present: use `python3` to merge hooks by command-string deduplication. Existing user hooks are preserved; ccnest hooks are added only if not already there. If `python3` is unavailable, ccnest warns and leaves the existing file alone — the user can merge manually.
9. **Initialize empty state files** (`changed-files.log`, `stop-loop-counter`).
10. **Print a summary** and remind the user to restart Claude Code so the new hooks load.

When the installer finishes, your project has a `.claude/` subtree that looks like this:

```
.claude/
├── VERSION
├── settings.json
├── agents/
│   ├── auth-checker.md
│   ├── batch-editor.md
│   ├── duplicate-detector.md
│   ├── fingerprint-agent.md
│   ├── impact-analysis.md
│   ├── link-checker.md
│   ├── security-scanner.md
│   ├── smoke-runner.md
│   ├── <lang>-security.md        ← from lang/ module
│   └── generated/                ← future project-specific agents
├── commands/
│   ├── baseline.md
│   ├── check.md
│   ├── scan.md
│   ├── report.md
│   └── update-ecosystem.md
├── fixtures/                     ← smoke fixtures live here
├── hooks/
│   ├── enforce-postcheck.sh
│   ├── intent-router.sh
│   ├── session-report.sh
│   ├── track-changes.sh
│   └── <lang>-input-guard.sh     ← from lang/ module
├── rules/
│   ├── auto-trigger-rules.md
│   ├── data-flow-analysis.md
│   ├── input-security.md
│   ├── read-before-write.md
│   ├── smoke-test-rules.md
│   ├── <lang>-rules.md           ← from lang/ module
│   └── custom/                   ← user rules, protected from update
├── scripts/
│   ├── doctor.sh
│   ├── fingerprint.sh
│   ├── generate.sh
│   ├── smoke.sh
│   └── update.sh
├── state/
│   ├── changed-files.log
│   ├── fingerprint.json
│   └── stop-loop-counter
└── templates/
    ├── CLAUDE.md.tmpl
    ├── agent.md.tmpl
    ├── fixture.sh.tmpl
    ├── settings.json.tmpl
    └── system-analysis.md.tmpl
```

## First session

Open Claude Code in the project. Three things happen before your first prompt renders:

1. The `SessionStart` hook runs `session-report.sh` and prints:

   ```
   [ccnest v0.1.0 active]
     language:       php
     framework:      laravel
     auth-mw:        Auth::check
     db-access:      eloquent-orm
     project-map:    no
     pending edits:  0
     agents to gen:  0

   Compaction reminder: before any non-trivial change, read
   .claude/state/project-map.json and .claude/rules/read-before-write.md.
   ```

2. The compaction reminder will print again on every future session and after every context compaction. It is a soft nudge to re-read the brain after the context window is pruned.

3. `project-map: no` tells you the deep analysis has not run yet. Run `/update-ecosystem` to create it — the installer only runs the fast grep-based `fingerprint.sh`, which is enough to pick the right language module but not enough to drive project-aware scanners.

## A typical change

```
user:    add a refund handler to the orders module
```

What happens next, step by step:

1. **UserPromptSubmit hook fires.** `intent-router.sh` reads the prompt, notices the keyword `add`, and emits a context block reminding the agent to read `project-map.json` and run `/baseline`.

2. **Main session reads the context.** It opens `.claude/state/project-map.json` (if present) and `.claude/rules/read-before-write.md`. If `project-map.json` is missing, the session runs `/update-ecosystem` first.

3. **`/baseline` runs.** The command dispatches three agents in parallel:
   - `impact-analysis` on the existing order handlers — who calls them, what depth.
   - `security-scanner` on the target files — what findings already exist so new edits do not make them worse.
   - `auth-checker` on the entry-points dir containing the order handlers.

4. **Data-flow walkthrough** — the main session (not a subagent) reads the target files and produces an 8-step trace: entry → auth → validate → sanitize → logic → persist → response → error. This trace is written into the session context, not to disk.

5. **Change plan.** `/baseline` prints the plan, lists the files to read first, and touches `.claude/state/pre-audit-done.flag`.

6. **Main session makes the edits.** For each file it writes:
   - `PostToolUse` hook appends the path to `changed-files.log`.
   - The same hook removes `post-audit-done.flag` (any flag from a previous audit is now invalid).

7. **User says "we're done".**

8. **Stop hook fires.** `enforce-postcheck.sh` reads `changed-files.log`. It has entries. It checks for `post-audit-done.flag` — missing. It blocks with exit code 2 and prints:

   ```
   [ccnest] BLOCK: post-change audit required before session end.
   2 file(s) were modified this session. Before you stop, you MUST
   run the auditor to confirm nothing was broken.
   ```

9. **Main session runs `/check`.** Three agents in parallel on the changed files. Any HIGH or CRITICAL finding triggers a sequential fix chain: read the file, apply the minimal fix using the project's own helpers, re-run just the responsible agent against just that file, repeat until clean.

10. **`smoke-runner` fires** because a changed file is under `entry_points_dir`. It runs any existing fixtures and authors new ones for the refund handler, with 5 tests.

11. **Post-audit flag set.** The main session touches `.claude/state/post-audit-done.flag`. The Stop hook will now let the session end.

12. **Session ends.** The next session opens with zero pending changes and the audit clean.

## How state moves between runs

The `.claude/state/` directory is the only persistent memory between sessions:

- `fingerprint.json` and `project-map.json` — the brain. Usually stable; refreshed manually via `/update-ecosystem`.
- `changed-files.log` — appended during PostToolUse, read by `/check` and by the Stop hook. Not cleared automatically; the user can `: > changed-files.log` after a clean session.
- `post-audit-done.flag` and `pre-audit-done.flag` — tiny marker files. Presence means "audit happened". Any new edit removes the post-audit flag.
- `stop-loop-counter` — the Stop-hook guard. Counts how many times the hook has blocked in a row. Resets when the audit completes or when the user ends the session.
- `pending-generations.txt` — suggestions for project-specific agents, written by `fingerprint-agent`. Consumed by `generate.sh`.

## Uninstall

No uninstall script in v0.1. To remove ccnest:

```bash
rm -rf .claude/
# then open CLAUDE.md and delete everything between <!-- ccnest:start --> / <!-- ccnest:end -->
```

A clean uninstall script is planned for v0.2.
