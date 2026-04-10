#!/usr/bin/env bash
#
# enforce-postcheck.sh
#
# Fires on: Stop
# Purpose:  if edits were made this session and /check has not yet run,
#           block the stop and instruct the agent to run the auditor.
#
# Output contract:
#   exit 0 → allow stop
#   exit 2 → block stop, print reason to stderr (Claude Code surfaces it)
#
# Guards:
#   - stop_hook_active in JSON payload → do not re-block (prevents infinite loop)
#   - counter at .claude/state/stop-loop-counter: give up after 3 attempts

set -u

STATE_DIR=".claude/state"
LOG="${STATE_DIR}/changed-files.log"
POST_FLAG="${STATE_DIR}/post-audit-done.flag"
COUNTER="${STATE_DIR}/stop-loop-counter"

mkdir -p "${STATE_DIR}"

# ----------------------------------------------------------------------------
# Read hook payload
# ----------------------------------------------------------------------------

INPUT=""
[ ! -t 0 ] && INPUT=$(cat)

STOP_ACTIVE=$(printf '%s' "${INPUT}" | grep -o '"stop_hook_active"[[:space:]]*:[[:space:]]*true' || true)
if [ -n "${STOP_ACTIVE}" ]; then
    echo "0" > "${COUNTER}"
    exit 0
fi

# ----------------------------------------------------------------------------
# No log or empty log → nothing changed → allow
# ----------------------------------------------------------------------------

if [ ! -s "${LOG}" ]; then
    echo "0" > "${COUNTER}"
    exit 0
fi

# ----------------------------------------------------------------------------
# Post-audit already done → allow
# ----------------------------------------------------------------------------

if [ -f "${POST_FLAG}" ]; then
    echo "0" > "${COUNTER}"
    exit 0
fi

# ----------------------------------------------------------------------------
# Loop counter: give up after 3 tries so the user is never stuck
# ----------------------------------------------------------------------------

CURRENT=0
[ -f "${COUNTER}" ] && CURRENT=$(cat "${COUNTER}" 2>/dev/null || echo 0)
CURRENT=$((CURRENT + 1))
echo "${CURRENT}" > "${COUNTER}"

if [ "${CURRENT}" -gt 3 ]; then
    # User has dismissed this too many times. Stop blocking but warn loudly.
    echo "[ccnest] WARNING: post-check skipped ${CURRENT} times this session." >&2
    echo "[ccnest] Outstanding files were never audited. Run /check manually." >&2
    echo "0" > "${COUNTER}"
    exit 0
fi

# ----------------------------------------------------------------------------
# Block — print the full instruction to stderr
# ----------------------------------------------------------------------------

CHANGED_COUNT=$(wc -l < "${LOG}" | tr -d ' ')

cat >&2 <<EOF
[ccnest] BLOCK: post-change audit required before session end.

${CHANGED_COUNT} file(s) were modified this session. Before you stop, you MUST
run the auditor to confirm nothing was broken.

What to do right now:
  1. Run the /check command.
  2. The command will launch security-scanner, auth-checker, and impact-analysis
     in parallel against the files in .claude/state/changed-files.log.
  3. Fix any CRITICAL or HIGH findings it returns.
  4. When the audit passes, /check will create .claude/state/post-audit-done.flag
     and this hook will stop blocking.

This is attempt ${CURRENT} of 3. After 3 dismissals the hook will give up,
but your changes will remain unaudited.
EOF

exit 2
