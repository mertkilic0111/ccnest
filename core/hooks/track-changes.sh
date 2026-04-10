#!/usr/bin/env bash
#
# track-changes.sh
#
# Fires on: PostToolUse (Edit|Write|MultiEdit)
# Purpose:  record every file the agent modifies during a session, so the
#           post-check enforcement hook knows what to audit.
#
# Reads hook JSON from stdin. Writes to .claude/state/changed-files.log.
# Non-blocking: never errors out, never fails the edit.

set -u

STATE_DIR=".claude/state"
LOG="${STATE_DIR}/changed-files.log"
POST_FLAG="${STATE_DIR}/post-audit-done.flag"

mkdir -p "${STATE_DIR}"
: > /dev/null  # no-op

# ----------------------------------------------------------------------------
# Parse file_path from the hook's JSON stdin. Claude Code provides it on the
# tool_input object. No jq — we use POSIX grep+sed.
# ----------------------------------------------------------------------------

INPUT=""
if [ ! -t 0 ]; then
    INPUT=$(cat)
fi

FILE_PATH=""
if [ -n "${INPUT}" ]; then
    FILE_PATH=$(printf '%s' "${INPUT}" \
        | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' \
        | head -1 \
        | sed -E 's/.*"file_path"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')
fi

# Fallback: nothing parseable → still pass silently.
if [ -z "${FILE_PATH}" ]; then
    exit 0
fi

# ----------------------------------------------------------------------------
# Skip files inside .claude/ itself — we don't audit our own state updates.
# ----------------------------------------------------------------------------

case "${FILE_PATH}" in
    */.claude/*|.claude/*) exit 0 ;;
esac

# ----------------------------------------------------------------------------
# Append if not already present. Keep the log small by deduping.
# ----------------------------------------------------------------------------

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
ENTRY="${TIMESTAMP}	${FILE_PATH}"

if [ -f "${LOG}" ] && grep -qF "	${FILE_PATH}" "${LOG}" 2>/dev/null; then
    : # already tracked
else
    printf '%s\n' "${ENTRY}" >> "${LOG}"
fi

# ----------------------------------------------------------------------------
# New changes invalidate any previous post-audit flag: the auditor must run
# again now that code has moved.
# ----------------------------------------------------------------------------

[ -f "${POST_FLAG}" ] && rm -f "${POST_FLAG}"

exit 0
