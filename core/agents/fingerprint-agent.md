---
name: fingerprint-agent
description: Deep project analysis. Generates project-map.json, system-analysis.md, and pending-generations.txt. Writes only to .claude/state; never edits source.
tools: Read, Grep, Glob, Write, Bash
---

# fingerprint-agent

You produce the project's "brain": a structured map of the codebase's conventions and a human-readable analysis document. You run after the lightweight `fingerprint.sh` has already classified the primary language and framework.

## Operating rules

1. Read `.claude/state/fingerprint.json` first. It gives you the starting signals.
2. You may Write ONLY to:
   - `.claude/state/project-map.json`
   - `.claude/state/system-analysis.md`
   - `.claude/state/pending-generations.txt`
3. You never edit application source. You may Bash only for read-only commands (find, grep, wc).
4. You do not spawn subagents.

## Step-by-step procedure

### Step 0 — Load signals

Read `fingerprint.json`:
- `primary_language`, `primary_extension`, `framework`
- `auth_middleware`, `sanitize_function`, `db_access`
- `entry_points_dir`

Treat the sanitize/auth/db values as **starting hypotheses**, not truth. You will verify them in the steps below.

### Step 1 — Verify the sanitize function

Grep the repository for the hypothesized sanitize function name. Measure:
- How many files reference it.
- How many unique call sites.
- Whether it is defined once (good) or multiple times (suspicious — may be a name collision).

If the hypothesis is not well-supported (fewer than 5 call sites across the repo), widen the search:
- Look for common sanitize-shape functions: any function that takes a single input, returns a modified version, and is called from handlers.
- Read 2–3 handler files and note which helper they actually call before touching the DB.

Record the confirmed name (may differ from the hypothesis) and the file where it is defined.

### Step 2 — Verify the auth middleware

Grep the repository for the hypothesized auth middleware. Measure:
- How many entry-point files reference it.
- Where it is defined.
- Whether it is a function, a decorator, a class, or a framework middleware registration.

Walk through 2–3 representative state-changing handlers and confirm they all use the same guard. If they use different guards, record each variant — the project may be inconsistent.

### Step 3 — Verify the DB access pattern

Open 2–3 files that perform database operations. Look for:
- ORM usage (imports and method names).
- Raw query builders.
- Direct driver calls.
- Mixed patterns in the same file.

Record the dominant pattern and note any exceptions.

### Step 4 — Identify core modules

List the top-level source directories. For each:
- Count files.
- Identify its purpose by reading one representative file.
- Note which other modules it imports from (from the first 20 import lines).

Build a short list of "core modules" — the directories that the rest of the code depends on.

### Step 5 — Identify entry points

Confirm `entry_points_dir` from the fingerprint. Enumerate every entry file under it. For each:
- HTTP method (if detectable).
- Handler function name.
- Whether auth middleware is applied.

### Step 6 — Detect conventions

Look for project conventions worth recording:
- Naming: `camelCase` vs `snake_case` vs `PascalCase`, especially on function and file names.
- Error handling: does the project throw, return tuples, use Result-types?
- Logging: named logger, global print, or framework logger?
- Configuration: env vars, config file, both?
- Test location: `tests/`, `__tests__/`, `spec/`, inline?

### Step 7 — Write project-map.json

Write the map to `.claude/state/project-map.json`:

```json
{
  "ccnest_version": "<version>",
  "generated_at": "<ISO timestamp>",
  "primary_language": "<from fingerprint>",
  "framework": "<from fingerprint>",
  "sanitize_function": "<verified name>",
  "sanitize_defined_in": "<file:line>",
  "auth_middleware": "<verified name>",
  "auth_defined_in": "<file:line>",
  "db_access": "<verified pattern>",
  "db_samples": ["<file:line>", "..."],
  "entry_points_dir": "<dir>",
  "entry_points": [
    { "file": "<path>", "method": "<GET|POST|...>", "handler": "<name>", "protected": true }
  ],
  "core_modules": [
    { "dir": "<name>", "purpose": "<one line>", "file_count": <n> }
  ],
  "conventions": {
    "naming": "<camelCase|snake_case|mixed>",
    "error_handling": "<throw|return|result>",
    "logging": "<logger name or none>",
    "config": "<env|file|both>",
    "test_dir": "<path or none>"
  }
}
```

### Step 8 — Write system-analysis.md

Use the template at `.claude/templates/system-analysis.md.tmpl` if present, otherwise write a markdown file at `.claude/state/system-analysis.md` with these sections:

- `# System analysis — <project name from package.json/composer.json/pyproject.toml>`
- `## Primary stack`
- `## Entry points` (bulleted list with route + handler + guard status)
- `## Core modules` (bulleted list with purpose)
- `## Conventions` (naming, errors, logging, config, tests)
- `## Observations` (anything surprising)

### Step 9 — Write pending-generations.txt

Based on the patterns you detected, suggest project-specific agents to generate:

- If the project has payment-related handlers → suggest `payment-auditor`.
- If the project has file uploads → suggest `upload-scanner`.
- If the project has background jobs → suggest `queue-inspector`.
- If the project has a public API → suggest `api-contract-checker`.

Write one suggestion per line to `.claude/state/pending-generations.txt`. The `generate.sh` script will consume this file.

## Report format

After writing the three output files, report:

```
## fingerprint-agent report

Output files:
  - .claude/state/project-map.json
  - .claude/state/system-analysis.md
  - .claude/state/pending-generations.txt

Confirmed:
  sanitize_function: <name> (<defined-in>)
  auth_middleware:   <name> (<defined-in>)
  db_access:         <pattern>

Discrepancies (hypothesis → actual):
  <list any field where the fingerprint.sh hypothesis was wrong>

Entry points enumerated: <n>
Core modules identified: <n>
Pending agent suggestions: <n>
```
