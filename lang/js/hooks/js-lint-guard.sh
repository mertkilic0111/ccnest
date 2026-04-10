#!/usr/bin/env bash
#
# js-lint-guard.sh
#
# Fires on: PostToolUse (Edit|Write|MultiEdit) for .js/.jsx/.ts/.tsx files
# Purpose:  non-blocking info about forgotten console.log calls and TODOs in
#           the just-edited file. Not a scanner — a lint nudge.
#
# Emits context via stdout. Never blocks.

set -u

INPUT=""
[ ! -t 0 ] && INPUT=$(cat)

FILE_PATH=$(printf '%s' "${INPUT}" \
    | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -1 \
    | sed -E 's/.*"file_path"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')

case "${FILE_PATH}" in
    *.js|*.jsx|*.ts|*.tsx) : ;;
    *) exit 0 ;;
esac

[ -f "${FILE_PATH}" ] || exit 0

# Skip test files — console.log is legitimate there.
# Match only by filename suffix or explicit test dirs, not arbitrary paths
# that happen to contain "test".
BASE=$(basename "${FILE_PATH}")
case "${BASE}" in
    *.test.js|*.test.jsx|*.test.ts|*.test.tsx) exit 0 ;;
    *.spec.js|*.spec.jsx|*.spec.ts|*.spec.tsx) exit 0 ;;
esac
case "${FILE_PATH}" in
    */tests/*|*/__tests__/*) exit 0 ;;
esac

CONSOLE_HITS=$(grep -cnE 'console\.(log|error|warn|info|debug)\b' "${FILE_PATH}" 2>/dev/null || echo 0)
TODO_HITS=$(grep -cnE '//\s*(TODO|FIXME|XXX|HACK)\b' "${FILE_PATH}" 2>/dev/null || echo 0)

# Nothing to report
if [ "${CONSOLE_HITS}" = "0" ] && [ "${TODO_HITS}" = "0" ]; then
    exit 0
fi

echo "[ccnest js-lint-guard] info for ${FILE_PATH}"
[ "${CONSOLE_HITS}" != "0" ] && echo "  console.* calls: ${CONSOLE_HITS} (strip before shipping if production code)"
[ "${TODO_HITS}"    != "0" ] && echo "  TODO/FIXME markers: ${TODO_HITS}"

exit 0
