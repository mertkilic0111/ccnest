# Changelog

All notable changes to ccnest are documented here. Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Windows install via PowerShell (`install.ps1`) and CMD (`install.cmd`).
- `/scan` now persists its aggregated result as `.claude/state/scan-report.html` — a standalone HTML document with severity-colored tables (Critical/High/Medium/Info), duplicate clusters, and top-5 priorities.
- `/report` command — read-only viewer for the latest scan report. `/report` renders the HTML inline, `/report pdf` exports `.claude/state/scan-report.pdf` via `wkhtmltopdf` or headless Chromium. Warns when the report is stale relative to `fingerprint.json` or `changed-files.log`.

## [0.1.0] — 2026-04-10

First public release.

### Added
- Portable install via `bin/install.sh` with tarball download from GitHub Releases and `git clone` fallback.
- `fingerprint.sh` — detects primary language, framework, auth middleware, sanitize function, DB access pattern, entry-points directory.
- 8 core agents: `security-scanner`, `auth-checker`, `impact-analysis`, `smoke-runner`, `duplicate-detector`, `batch-editor`, `fingerprint-agent`, `link-checker`.
- 4 core hooks: `track-changes`, `enforce-postcheck`, `intent-router`, `session-report`.
- 5 lazy-loaded rules: `read-before-write`, `data-flow-analysis`, `input-security`, `smoke-test-rules`, `auto-trigger-rules`.
- 4 commands: `/check`, `/baseline`, `/scan`, `/update-ecosystem`.
- Language modules for PHP, JavaScript/TypeScript, and Python, each with rules, a security agent, and a non-blocking lint hook.
- Templates: `CLAUDE.md.tmpl`, `settings.json.tmpl`, `agent.md.tmpl`, `fixture.sh.tmpl`, `system-analysis.md.tmpl`.
- Scripts: `install.sh`, `update.sh`, `doctor.sh` (13 health checks, including a registered-hooks audit), `generate.sh` (project-specific agent rendering), `smoke.sh` (fixture runner).
- Docs: `architecture.md`, `how-it-works.md`, `writing-agents.md`, full `README.md` with FAQ.
- Test mocks for PHP, JS, and Python under `test/` plus a `run-tests.sh` harness.
- GitHub Actions CI: shellcheck + fingerprint + install + doctor against every mock.

### Install safety
- Language-specific hooks copied by `copy_lang()` are auto-registered in `settings.json` as PostToolUse entries by `register_lang_hooks()`. Hooks that ship as files but are not invoked would otherwise be dead code; the new doctor check 13 audits this invariant.
- `install.sh` and `update.sh` resolve a working Python interpreter by probing `python3` → `python` → `py`. This handles Windows git-bash, where the default `python3` shim crashes on invocation.

### Design highlights
- Project-aware security: checks 1–3 of the security scanner adapt to `.claude/state/project-map.json`; checks 4–8 are universal.
- Compaction resilience: `session-report.sh` re-emits the project-map reminder on every SessionStart, including after context compaction.
- Generated-agent protection: `update.sh` preserves `.claude/agents/generated/`, `rules/custom/`, `state/`, and `fixtures/` across updates.
- CLAUDE.md safety: user content outside `<!-- ccnest:start --> / <!-- ccnest:end -->` markers is never touched by install or update.
- settings.json safety: existing hooks are preserved; ccnest hooks are merged by command-string deduplication.

### Known limitations
- Polyglot projects install only the dominant language module in v0.1. Secondary modules must be copied manually.
- No uninstall script in v0.1. Planned for v0.2.
- `install.sh` requires `curl` + `tar`; `python3` is a soft dependency for JSON merging.

[Unreleased]: https://github.com/mertkilic0111/ccnest/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/mertkilic0111/ccnest/releases/tag/v0.1.0
