#!/usr/bin/env bash
#
# session-report.sh
#
# Fires on: SessionStart (including after context compaction)
# Purpose:  print a short status summary AND inject a compaction-resilience
#           reminder so the agent re-reads the project map after compaction.
#
# Output contract:
#   stdout → appended to the session context
#   exit 0 → always

set -u

STATE_DIR=".claude/state"
CLAUDE_DIR=".claude"
VERSION_FILE="${CLAUDE_DIR}/VERSION"
FP="${STATE_DIR}/fingerprint.json"
PMAP="${STATE_DIR}/project-map.json"
LOG="${STATE_DIR}/changed-files.log"
PENDING="${STATE_DIR}/pending-generations.txt"

# ----------------------------------------------------------------------------
# Gather
# ----------------------------------------------------------------------------

VERSION="unknown"
[ -f "${VERSION_FILE}" ] && VERSION=$(head -1 "${VERSION_FILE}" | tr -d '[:space:]')

PRIMARY="unknown"
FRAMEWORK="unknown"
AUTH="unknown"
DB="unknown"
if [ -f "${FP}" ]; then
    PRIMARY=$(grep   '"primary_language"' "${FP}" | head -1 | cut -d'"' -f4)
    FRAMEWORK=$(grep '"framework"'        "${FP}" | head -1 | cut -d'"' -f4)
    AUTH=$(grep      '"auth_middleware"'  "${FP}" | head -1 | cut -d'"' -f4)
    DB=$(grep        '"db_access"'        "${FP}" | head -1 | cut -d'"' -f4)
fi

PENDING_CHANGES=0
[ -f "${LOG}" ] && PENDING_CHANGES=$(wc -l < "${LOG}" | tr -d ' ')

PENDING_AGENTS=0
[ -f "${PENDING}" ] && PENDING_AGENTS=$(grep -cv '^[[:space:]]*$\|^#' "${PENDING}" 2>/dev/null || echo 0)

HAS_PMAP="no"
[ -f "${PMAP}" ] && HAS_PMAP="yes"

# ----------------------------------------------------------------------------
# Emit
# ----------------------------------------------------------------------------

cat <<EOF
[ccnest v${VERSION} active]
  language:       ${PRIMARY}
  framework:      ${FRAMEWORK}
  auth-mw:        ${AUTH}
  db-access:      ${DB}
  project-map:    ${HAS_PMAP}
  pending edits:  ${PENDING_CHANGES}
  agents to gen:  ${PENDING_AGENTS}

Compaction reminder: before any non-trivial change, read
.claude/state/project-map.json and .claude/rules/read-before-write.md.
Run /baseline before editing critical paths. /check is enforced at session end.
EOF

exit 0
