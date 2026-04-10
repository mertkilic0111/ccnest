# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| 0.1.x   | Yes (current) |
| < 0.1.0 | No |

Once v0.2 is released, v0.1 will be supported for 3 months, then dropped.

## Reporting a vulnerability

ccnest is a security-focused tool, so we take vulnerabilities in ccnest itself seriously.

**Do not open a public GitHub issue for security vulnerabilities.**

Instead:

1. Open a private security advisory on the repository via GitHub: **Security → Advisories → Report a vulnerability**.
2. Include:
   - A clear description of the issue and why it is a security concern.
   - Steps to reproduce (or a proof-of-concept).
   - The ccnest version affected.
   - Your disclosure timeline expectations.
3. We will acknowledge within 72 hours, investigate, and work with you on a fix and coordinated disclosure.

## What counts as a vulnerability in ccnest

- An installer path that can be tricked into writing outside the target project.
- A hook that can be coerced into executing unintended commands.
- A scanner pattern that silently allows an attack class it claims to catch, when the project-map is configured correctly.
- A template that can be rendered with malicious placeholder values to produce an unsafe output file.
- Any path where `install.sh`, `update.sh`, `generate.sh`, or `doctor.sh` can clobber files outside `.claude/` without consent.

## What does NOT count as a ccnest vulnerability

- The scanner missing a finding in a user's project because the project-map was stale. Refreshing the project-map is the user's responsibility.
- A generated agent producing a false positive. These are tuning concerns, not security issues.
- A user's project having real vulnerabilities that ccnest flagged. That is the tool working as intended.
- A prompt injection that tricks Claude Code into ignoring a rule. That is an upstream concern for Claude Code itself.

## Safe-harbor

We will not pursue legal action against researchers who:

- Report issues in good faith.
- Do not exploit, exfiltrate, or publicly disclose data during investigation.
- Do not disrupt users or infrastructure.
- Give us a reasonable window to fix before public disclosure (typically 30 days, negotiable).
