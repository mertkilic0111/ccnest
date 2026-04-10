# Contributing to ccnest

Thank you for considering a contribution. ccnest is a small, opinionated kit, so the bar for what belongs in core is deliberately high. This document explains how to propose changes and what kinds of contributions are most valuable.

## Quick start

```bash
git clone https://github.com/mertkilic0111/ccnest.git
cd ccnest
```

There is nothing to build. ccnest is bash + markdown. Edit files directly and test against the mock projects under `test/`.

To smoke-test your changes locally:

```bash
bash test/run-tests.sh
```

This creates temporary installs against the mock PHP, JS, and Python projects and confirms that fingerprint, install, and doctor all pass.

## Absolute rules

These rules are not up for discussion. A PR that violates any of them will be closed.

1. **English only.** Every filename, comment, variable name, commit message, and doc line must be English. ccnest ships to a global audience.
2. **No project-specific references.** Do not use real client names, internal domain terms, or examples that tie a rule to one codebase. Use generic names: `User`, `Order`, `Product`, `cleanInput()`, `authMiddleware`.
3. **Zero runtime dependencies.** Every script must run on a clean machine with only `bash`, `grep`, `sed`, `find`, `curl`, and `tar`. `python3` is tolerated as a soft dependency for JSON merging in `install.sh` / `update.sh`, with a graceful fallback.
4. **No nested subagent spawning.** An agent never spawns another agent. Only the main session, acting on a command, dispatches. See `docs/architecture.md`.
5. **Token efficiency.** `CLAUDE.md.tmpl` stays under 60 lines. Rule files stay short (roughly under 100 lines). Agent descriptions stay under 200 characters.
6. **Read-only by default.** New agents request only `Read, Grep, Glob` unless there is a concrete and fenced reason to add Write or Edit.

## What kinds of contributions are welcome

### High-value

- **New universal checks in existing agents.** If you find a class of bug that the scanner should catch in any language, propose the check pattern and a sample finding.
- **Language module improvements.** PHP, JS, and Python modules are in `lang/`. Adding a rule or a check for the existing three is welcome. Adding a fourth language (Go, Ruby, Java) is planned for v0.2 — talk to us in an issue first.
- **Hook robustness.** Edge cases where a hook misbehaves (wrong file path parsed, stop loop stuck, etc.) are always worth fixing.
- **Doctor checks.** New health checks that catch stale or broken ccnest installs.
- **Test mocks.** Expanding `test/mock-*/` with realistic structures that exercise edge cases.

### Please open an issue first

- **New core agents.** A new agent is a permanent commitment. Open an issue describing the problem the agent solves, why an existing agent cannot extend to cover it, and what the report format would look like.
- **New commands.** Same story. Commands are the top of the stack and adding one is a public API change.
- **Framework detection changes.** `fingerprint.sh` is conservative on purpose. Expanding its detection set is welcome, but let's discuss the patterns first.

### Not in scope

- **Editor integrations.** ccnest is a Claude Code kit, not an IDE plugin. IDE-specific features should live in separate projects.
- **Language-server style deep analysis.** ccnest uses grep and file reads, not an AST parser. Contributions that require tree-sitter or language-specific parsers belong in a different tool.
- **Network I/O at scan time.** Agents do not call the internet during a scan. Don't add a check that hits an API or runs `npm audit`.

## Workflow

1. **Fork and branch.** Create a branch named `feat/<short>` or `fix/<short>`.
2. **Make the change.** Keep the diff focused. One concern per PR.
3. **Test locally.**
   ```bash
   bash test/run-tests.sh
   ```
4. **Run shellcheck on any changed `.sh`.**
   ```bash
   shellcheck bin/*.sh core/hooks/*.sh core/scripts/*.sh lang/*/hooks/*.sh
   ```
5. **Update `CHANGELOG.md`** with a single line under `## [Unreleased]`.
6. **Open the PR.** Link the issue if one exists. Fill out the PR template.
7. **Expect review.** Small changes usually merge within a week.

## Commit messages

Conventional commits, lightly enforced:

- `feat: add link-checker extension for TypeScript path aliases`
- `fix: tighten php-input-guard skip pattern to match only real test files`
- `docs: clarify how-it-works session walkthrough`
- `chore: bump VERSION to 0.1.1`

One line is enough. The body is optional, and should explain _why_, not _what_ — the diff already shows the what.

## Writing new agents

Read `docs/writing-agents.md` before you open a PR that adds an agent. The checklist at the bottom of that document is what reviewers will run through.

## Writing new rules

Rules are lazy-loaded markdown. Keep them:

- Short (under 100 lines ideally).
- Scoped (one topic per file).
- Generic (no project-specific references).
- Actionable ("do X" / "do not do Y", with a reason).

New rule files must be added to `auto-trigger-rules.md` so the main session knows when to load them.

## Reporting a security issue

**Do not open a public issue for security vulnerabilities in ccnest itself.** See `SECURITY.md` for the reporting process.

## Code of conduct

All contributors are expected to follow the `CODE_OF_CONDUCT.md`. Be kind, be patient, assume good intent.
