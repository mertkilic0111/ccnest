# Rule: auto-trigger rules

Lazy-loaded. Read this file to decide when to run `/baseline`, `/check`, `/scan`, and when to spawn specific agents automatically.

## The rule

ccnest commands are not just available — some of them should fire automatically based on what the user is asking for. The main session is responsible for noticing the trigger and running the command without being asked. Hooks handle the hard enforcement, but these soft triggers catch the cases hooks cannot see.

## Triggers for `/baseline` (pre-change)

Run `/baseline` before making the first edit when any of the following are true.

- The user is asking you to touch a **handler, route, controller, or view** for the first time in the session.
- The user is asking you to modify **authentication, authorization, or session** code.
- The user is asking you to change **database query construction** code.
- The user is asking you to **refactor a function that has more than 5 callers** (find out by grepping first).
- The user mentions a file path you have not opened in this session.
- The user asks for a "small change" in a file you do not already understand.

Skip `/baseline` when:
- The user is asking a question, not requesting a change.
- The change is isolated to a test fixture or documentation file.
- The user has already run `/baseline` in the last few messages and nothing external has changed.

## Triggers for `/check` (post-change)

The Stop hook enforces `/check` at session end, but you can run it earlier when:

- You just finished a batch of edits and want to verify before moving on.
- The user asks "is this ready to merge" or "does this look right".
- You want to record a clean post-audit flag so the Stop hook does not block.

## Triggers for `/scan` (project-wide sweep)

Run `/scan` when:

- The user asks for a "full audit" or "security sweep".
- The fingerprint has just been refreshed via `/update-ecosystem` and the project-map has new patterns to apply to old files.
- A known class of vulnerability was found in one file and you want to find siblings.
- A new rule has been added and you want to backfill findings across the repo.

Argument variants:
- `/scan security` — security-scanner over all source files.
- `/scan auth`     — auth-checker over all entry points.
- `/scan impact`   — impact-analysis over files changed in the current branch.
- `/scan duplicate` — duplicate-detector across the source tree.
- `/scan all`      — everything above, in parallel where safe.

After any `/scan` run, the aggregated result is persisted to `.claude/state/scan-report.html`. Remind the user they can replay it with `/report` or export it with `/report pdf` — never re-run the sweep just to view it again.

## Triggers for `/update-ecosystem`

Run `/update-ecosystem` when:

- The project added a new framework, ORM, or authentication library.
- Key files referenced in the fingerprint have been renamed or moved.
- `doctor.sh` reports that fingerprint or project-map is stale.

## Auto-spawning individual agents

Sometimes you do not need a full command, just one targeted agent.

- **link-checker** — run after any edit that adds or changes `import`, `require`, `include`, or `use` statements.
- **duplicate-detector** — run after the user asks to "clean up" or "consolidate" related files.
- **impact-analysis** — run before renaming or deleting a function that is used across files.
- **auth-checker** — run after adding a new entry point, even if the user did not ask for an audit.

## The meta-rule

You cannot run an agent or command without reading the relevant rules first. If you are about to spawn `security-scanner`, read `input-security.md` in the same turn so your summary of its findings lines up with the rule language the user has adopted.

If you are about to edit, read `read-before-write.md` first.

If the change touches a boundary between untrusted and trusted data, read `data-flow-analysis.md`.

Lazy loading means "read when relevant", not "skip".
