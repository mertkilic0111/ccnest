#!/usr/bin/env bash
#
# intent-router.sh
#
# Fires on: UserPromptSubmit
# Purpose:  classify the user's prompt. If it looks like a CHANGE request,
#           inject workflow context (read-before-write reminder, link to
#           project-map). If it looks like a QUERY, stay silent.
#
# Output contract:
#   stdout → added to the agent context as additional system note
#   exit 0 → always
#
# Guards:
#   - prompts ≤ 20 chars skip
#   - prompts ending with '?' skip
#   - MEDIUM aggression default (only inject on strong signals)

set -u

STATE_DIR=".claude/state"
FP="${STATE_DIR}/fingerprint.json"

INPUT=""
[ ! -t 0 ] && INPUT=$(cat)

PROMPT=$(printf '%s' "${INPUT}" \
    | grep -o '"prompt"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -1 \
    | sed -E 's/.*"prompt"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')

# Fallback: some Claude Code payloads carry the text under "content"
# instead of "prompt". Try it before giving up.
if [ -z "${PROMPT}" ]; then
    PROMPT=$(printf '%s' "${INPUT}" \
        | grep -o '"content"[[:space:]]*:[[:space:]]*"[^"]*"' \
        | head -1 \
        | sed -E 's/.*"content"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')
fi

# Empty or too short → silent
if [ -z "${PROMPT}" ]; then exit 0; fi

LEN=${#PROMPT}
[ "${LEN}" -le 20 ] && exit 0

# Ends with '?' → treat as query, silent
LAST_CHAR="${PROMPT: -1}"
[ "${LAST_CHAR}" = "?" ] && exit 0

# ----------------------------------------------------------------------------
# Classify: strong CHANGE signals
# ----------------------------------------------------------------------------

LOW=$(printf '%s' "${PROMPT}" | tr '[:upper:]' '[:lower:]')

CHANGE_HIT=0
for kw in "add " "implement " "create " "write " "fix " "update " "change " "refactor " "rename " "delete " "remove " "modify " "integrate " "build " "migrate " "extend "; do
    case " ${LOW} " in
        *" ${kw}"*) CHANGE_HIT=1; break ;;
    esac
done

[ "${CHANGE_HIT}" -eq 0 ] && exit 0

# ----------------------------------------------------------------------------
# Inject context
# ----------------------------------------------------------------------------

FRAMEWORK="unknown"
PRIMARY="unknown"
if [ -f "${FP}" ]; then
    PRIMARY=$(grep '"primary_language"' "${FP}" | head -1 | cut -d'"' -f4)
    FRAMEWORK=$(grep '"framework"' "${FP}" | head -1 | cut -d'"' -f4)
fi

cat <<EOF
[ccnest intent: CHANGE detected]
Before editing any file:
  1. Read .claude/state/project-map.json and .claude/rules/read-before-write.md.
  2. For non-trivial paths, run /baseline first to capture patterns + risks.
  3. Grep for references before renaming or deleting symbols.
  4. Never invent function signatures — open the file and read it.

Project: primary=${PRIMARY}, framework=${FRAMEWORK}
Post-change: /check will be enforced by the Stop hook.
EOF

exit 0
