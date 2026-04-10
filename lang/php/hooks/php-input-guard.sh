#!/usr/bin/env bash
#
# php-input-guard.sh
#
# Fires on: PostToolUse (Edit|Write|MultiEdit) for .php files
# Purpose:  non-blocking warning when the just-edited file reads a PHP
#           superglobal without the project's sanitize function nearby.
#
# Emits warnings as additionalContext (stdout). Never blocks.
#
# Registered via lang/php hook injection during install — merged into the
# PostToolUse hook chain alongside track-changes.sh.

set -u

INPUT=""
[ ! -t 0 ] && INPUT=$(cat)

FILE_PATH=$(printf '%s' "${INPUT}" \
    | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -1 \
    | sed -E 's/.*"file_path"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')

# Only care about .php files
case "${FILE_PATH}" in
    *.php) : ;;
    *) exit 0 ;;
esac

# File must still exist (a delete via Edit is rare, but handle it)
[ -f "${FILE_PATH}" ] || exit 0

# Pull the project's sanitize function from the fingerprint
SANITIZE_FN=""
if [ -f ".claude/state/fingerprint.json" ]; then
    SANITIZE_FN=$(grep '"sanitize_function"' .claude/state/fingerprint.json | head -1 | cut -d'"' -f4)
fi
# The project-map may name a better one
if [ -f ".claude/state/project-map.json" ]; then
    PMAP_FN=$(grep '"sanitize_function"' .claude/state/project-map.json | head -1 | cut -d'"' -f4)
    [ -n "${PMAP_FN}" ] && [ "${PMAP_FN}" != "unknown" ] && SANITIZE_FN="${PMAP_FN}"
fi

# Find superglobal reads in the file
HITS=$(grep -nE '\$_(POST|GET|REQUEST|COOKIE)\[' "${FILE_PATH}" 2>/dev/null || true)

# No hits → nothing to warn about
[ -z "${HITS}" ] && exit 0

# If the sanitize function is present somewhere in the file, assume the user
# did the right thing and stay silent. This is a lint, not a scanner.
if [ -n "${SANITIZE_FN}" ] && [ "${SANITIZE_FN}" != "unknown" ]; then
    if grep -qF "${SANITIZE_FN}" "${FILE_PATH}" 2>/dev/null; then
        exit 0
    fi
fi

# Emit a compact warning — shown to the agent as context, not to the user
cat <<EOF
[ccnest php-input-guard] heads-up
file: ${FILE_PATH}
The file reads PHP superglobals but does not reference the project's sanitize
helper ($( [ -n "${SANITIZE_FN}" ] && echo "${SANITIZE_FN}" || echo "unknown — run /update-ecosystem" )).

Consider running security-scanner on this file, or wrap each raw input read
through the project's cleaner before it reaches logic, SQL, or output.
EOF

exit 0
