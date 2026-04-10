#!/usr/bin/env bash
#
# python-guard.sh
#
# Fires on: PostToolUse (Edit|Write|MultiEdit) for .py files
# Purpose:  non-blocking warning for bare `print()` calls and hardcoded
#           secret-looking literals in the just-edited file.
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
    *.py) : ;;
    *) exit 0 ;;
esac

[ -f "${FILE_PATH}" ] || exit 0

# Skip test files, migrations, and scripts directories.
# Match only pytest-style names (test_*.py, *_test.py) — not arbitrary paths
# containing the substring "test".
BASE=$(basename "${FILE_PATH}")
case "${BASE}" in
    test_*.py|*_test.py) exit 0 ;;
esac
case "${FILE_PATH}" in
    */tests/*|*/migrations/*|*/scripts/*) exit 0 ;;
esac

PRINT_HITS=$(grep -cnE '^\s*print\s*\(' "${FILE_PATH}" 2>/dev/null || echo 0)

SECRET_HITS=$(grep -cnEi "(password|secret|token|api[_-]?key|private[_-]?key)\s*=\s*['\"][^'\"]{8,}['\"]" "${FILE_PATH}" 2>/dev/null || echo 0)

# Nothing to report
if [ "${PRINT_HITS}" = "0" ] && [ "${SECRET_HITS}" = "0" ]; then
    exit 0
fi

echo "[ccnest python-guard] info for ${FILE_PATH}"
[ "${PRINT_HITS}"  != "0" ] && echo "  print() calls: ${PRINT_HITS} (use logging.getLogger(__name__) in production code)"
[ "${SECRET_HITS}" != "0" ] && echo "  possible hardcoded credential patterns: ${SECRET_HITS} (review — move to environment variables)"

exit 0
