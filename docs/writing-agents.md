# Writing agents

This guide explains how to write a new ccnest agent — either a core agent that ships with the kit, or a project-specific agent generated from the template.

Read `architecture.md` and `how-it-works.md` first. They cover the layer the agent sits in and the lifecycle around it.

## When to write an agent

Write a new agent when:

- You have a check that is specific to one codebase and does not belong in `core/` (use `generate.sh` with the template).
- You have a check that is specific to a language and belongs in `lang/<lang>/agents/`.
- You are extending the core kit with a new universal check.

Do NOT write an agent when:

- The behavior you want is already in an existing agent — extend the existing agent's body instead.
- The check can be expressed as a rule file the main session reads, without any isolation. Rules are cheaper.
- The work requires cross-file data-flow analysis with large context. Use the main session directly; subagents do not have enough context for this.

## File layout

Every agent is a single markdown file with YAML frontmatter:

```markdown
---
name: <short-name>
description: <≤200 chars, what the agent does, one sentence>
tools: <comma-separated list: Read, Grep, Glob, Bash, Write, Edit>
---

# <short-name>

<body>
```

Location:

- Core agents → `core/agents/<name>.md`
- Language-specific agents → `lang/<lang>/agents/<name>.md`
- Generated project-specific agents → `.claude/agents/generated/<name>.md` (created by `generate.sh`)

## The three hard rules

Every ccnest agent follows these three rules, without exception.

### 1. Read-only by default

Most agents should request only `Read, Grep, Glob`. They report findings; the main session decides what to edit.

The exceptions are:
- `fingerprint-agent` — may Write to `.claude/state/` only.
- `smoke-runner` — may Write to `.claude/fixtures/` only.
- `batch-editor` — may Edit files under the caller-provided glob only, after a mandatory dry-run.

If you need an exception, fence it explicitly in the agent body: "You may Write only to `<specific directory>`. You may NOT edit any other path."

### 2. No nested subagents

Agents never spawn other agents. Only the main session (acting on a command definition) dispatches. This keeps blast radius bounded and context traceable.

If an agent's body says "now spawn X", that is a design smell. Rewrite the agent to either (a) include X's logic inline, or (b) return its report so the main session can decide whether to run X next.

### 3. Fixed report format

Every agent ends with a `## Report format` section showing exactly the output shape. Commands depend on this consistency when aggregating reports from multiple parallel agents.

A good report format has:
- A title line: `## <agent-name> report`
- A scope line: what was audited.
- A findings section: one block per finding with `file:line`, severity, reason, fix.
- A summary block: counts by severity.
- An explicit "no findings" case.

## Agent body structure

Use this skeleton for any new agent:

```markdown
---
name: <name>
description: <≤200 chars>
tools: Read, Grep, Glob
---

# <name>

<one-paragraph purpose>

## Operating rules

1. Read `.claude/state/project-map.json` or `.claude/state/fingerprint.json` before scanning.
2. Do NOT modify files. You have Read, Grep, Glob.
3. Do not spawn subagents.

## Scope

- Default scope: `.claude/state/changed-files.log` filtered to <relevant extensions>.
- Full sweep: all matching files excluding `node_modules`, `vendor`, `.git`, `.claude`, `dist`, `build`, `__pycache__`, `.venv`, `venv`.

## Step-by-step procedure

### Step 0 — Load context

<what you read and why>

### Step 1 — <first check>

<exact grep commands with {EXT} placeholder>

### Step 2 — <next check>

...

## Report format

\`\`\`
## <name> report

Scope: ...

### Findings
[SEVERITY] <title>
  file: <path>:<line>
  why:  <one-line>
  fix:  <concrete suggestion>

### Summary
  ...
\`\`\`

## Safety rules

- Never modify files.
- <any agent-specific safety rule>
```

## The `{EXT}` placeholder

Grep commands in agent bodies use `{EXT}` as a placeholder for the project's primary extension. The agent substitutes it at runtime by reading `fingerprint.json`:

```bash
grep -rn --include="*.{EXT}" "<pattern>" .
```

When the agent actually runs, it reads `primary_extension` from the fingerprint and substitutes. This lets a single agent body work across PHP, JS, Python, etc.

## Project-specific agents via `generate.sh`

When `fingerprint-agent` runs, it may suggest project-specific agents and list them in `.claude/state/pending-generations.txt`. The user (or `generate.sh`) renders them from `core/templates/agent.md.tmpl`.

The template has six placeholders, all substituted by `generate.sh`:

- `{{AGENT_NAME}}` — from `pending-generations.txt` or the script argument.
- `{{PRIMARY_LANG}}` — from `fingerprint.json.primary_language`.
- `{{FRAMEWORK}}` — from `fingerprint.json.framework`.
- `{{DB_ACCESS}}` — from `project-map.json.db_access` or `fingerprint.json.db_access`.
- `{{AUTH_MIDDLEWARE}}` — from `project-map.json.auth_middleware` or `fingerprint.json.auth_middleware`.
- `{{ENTRY_POINTS}}` — from the entry-points directory.

After generation, the new agent lives at `.claude/agents/generated/<name>.md`. It is included in the standard `.claude/agents/` lookup, so commands and the main session can dispatch it like any other agent.

Generated agents are protected from `update.sh`: the update script backs up `agents/generated/`, `rules/custom/`, `state/`, and `fixtures/` before overwriting the core tree, then restores them. Your custom agents survive every update.

## Tool selection

Pick the narrowest toolset that lets the agent do its job.

| Need | Tools |
|---|---|
| Pattern search in files | `Read, Grep, Glob` |
| Deep analysis of code structure | `Read, Grep, Glob` |
| Writing state files only | add `Write` (and fence it in the body) |
| Running a command | add `Bash` (and list the exact commands in the body) |
| Editing source files | add `Edit` (only `batch-editor` does this) |

Resist adding tools "just in case". Every tool you grant expands the blast radius.

## Writing a good description

The description is the field Claude Code's router uses to decide whether to pick this agent. It must be under 200 characters.

Good:

> "PHP-specific security auditor. Adds PHP-only checks (deserialization, type juggling, superglobals, mysqli) on top of the core security-scanner. Read-only."

Bad:

> "This agent does security things for PHP" (too vague — router cannot distinguish it from generic security-scanner)
> "Comprehensive PHP security audit including all OWASP top 10 categories with detailed reporting and remediation suggestions for every finding category" (way over 200 characters)

Mention:
- The language or framework it targets.
- The checks or capabilities that distinguish it from core.
- Whether it is read-only.

## Checklist before merging a new core agent

- [ ] File lives at `core/agents/<name>.md` (or `lang/<lang>/agents/<name>.md`).
- [ ] Frontmatter has `name`, `description` (≤200 chars), `tools`.
- [ ] Body has "Operating rules", "Scope", "Step-by-step procedure", "Report format", "Safety rules".
- [ ] Agent exits early if the project's primary language does not match.
- [ ] Agent reads `project-map.json` before scanning.
- [ ] Agent does NOT edit source files (or it explicitly fences its write directory).
- [ ] Agent does NOT spawn subagents.
- [ ] Description is specific enough for the router to pick it.
- [ ] A sample invocation on a mock project produces a well-formed report.
- [ ] `doctor.sh` passes with the new agent in place.
- [ ] No project-specific strings (no client names, no internal domain terms).
- [ ] No Turkish or other non-English content.
