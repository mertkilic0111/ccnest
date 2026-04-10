---
name: Bug report
about: Report a defect in ccnest itself (installer, hook, agent, rule, command)
title: "[bug] "
labels: bug
---

## What happened

A clear description of the defect.

## What you expected

What should have happened instead.

## Steps to reproduce

1.
2.
3.

## Environment

- ccnest version: `cat .claude/VERSION`
- OS: (macOS 14 / Ubuntu 22.04 / Windows + git-bash / ...)
- Shell: (`bash --version`)
- Primary language detected by fingerprint:
- Framework detected by fingerprint:

## Doctor output

Run and paste the output of:

```bash
bash .claude/scripts/doctor.sh
```

## Relevant files

If the defect involves a specific hook, agent, or command, paste the first ~20 lines of that file and note which ccnest version you installed.

## Additional context

Anything else you think is relevant — logs, screenshots, error messages.

## Confirmed not a project-specific issue

- [ ] I confirmed this is a bug in ccnest, not in my project's own code.
- [ ] I have not included proprietary code or secrets in this report.
