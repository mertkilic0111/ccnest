---
name: Feature request
about: Propose a new check, agent, rule, command, or language module
title: "[feat] "
labels: enhancement
---

## What problem does this solve

Describe the problem. Who hits it, what goes wrong, why the current kit does not help.

## Proposed solution

What would you add or change? Be specific:

- New check inside an existing agent? Which agent, what pattern, what severity?
- New agent? Read `docs/writing-agents.md` first, then describe name, tools, and report format.
- New rule? What triggers it, what does it enforce?
- New command? Describe the orchestration and which agents it calls.
- New language module? Which language, which framework, which checks does it add?

## Alternatives considered

What else did you think about? Why is this approach better?

## Scope check

- [ ] This is language-agnostic or scoped to an existing supported language (PHP / JS / Python).
- [ ] It does not require network calls at scan time.
- [ ] It does not require a new runtime dependency beyond bash + existing tools.
- [ ] It does not require nested subagent spawning.
- [ ] It respects the "read-only by default" rule for agents.

## Willing to help implement?

- [ ] Yes, I can open a PR.
- [ ] I can help review.
- [ ] I am only reporting; someone else would need to implement.
