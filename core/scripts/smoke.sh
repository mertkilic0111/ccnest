#!/usr/bin/env bash
#
# smoke.sh — iterate over .claude/fixtures/*.sh and report pass/fail counts
#
# Called by the smoke-runner agent (via Bash tool) during /check.
# Safe to run manually from the project root.
#
# Zero dependencies beyond bash.

set -u

ROOT="${1:-$(pwd)}"
FIXTURE_DIR="${ROOT}/.claude/fixtures"

PASS=0
FAIL=0
ERROR=0
TOTAL=0

RESULTS=""

if [ ! -d "${FIXTURE_DIR}" ]; then
    echo "## smoke report"
    echo "no fixture directory (${FIXTURE_DIR})"
    echo "status: NO-RUNNER"
    exit 0
fi

# Enable nullglob-like behavior so the loop is a no-op when no fixtures exist
shopt -s nullglob 2>/dev/null || true

FIXTURES=("${FIXTURE_DIR}"/*.sh)

if [ "${#FIXTURES[@]}" -eq 0 ]; then
    echo "## smoke report"
    echo "no fixtures under ${FIXTURE_DIR}"
    echo "status: NO-FIXTURES"
    exit 0
fi

for f in "${FIXTURES[@]}"; do
    [ -f "${f}" ] || continue
    TOTAL=$((TOTAL + 1))

    NAME=$(basename "${f}" .sh)

    # Capture output + exit code; fixtures print their own status and exit 0/1.
    OUTPUT=$(bash "${f}" 2>&1)
    RC=$?

    if [ "${RC}" -eq 0 ] && ! printf '%s' "${OUTPUT}" | grep -q "FAIL"; then
        RESULTS="${RESULTS}  PASS  ${NAME}\n"
        PASS=$((PASS + 1))
    elif [ "${RC}" -eq 1 ]; then
        # Fixture completed, reported failure — preserve last 20 lines.
        LAST=$(printf '%s\n' "${OUTPUT}" | tail -20)
        RESULTS="${RESULTS}  FAIL  ${NAME}\n${LAST}\n"
        FAIL=$((FAIL + 1))
    else
        # Any other exit code = the fixture crashed (syntax error, missing runtime).
        LAST=$(printf '%s\n' "${OUTPUT}" | tail -20)
        RESULTS="${RESULTS}  ERR   ${NAME}  (exit=${RC})\n${LAST}\n"
        ERROR=$((ERROR + 1))
    fi
done

echo "## smoke report"
echo "fixture dir: ${FIXTURE_DIR}"
echo "total:  ${TOTAL}"
echo "passed: ${PASS}"
echo "failed: ${FAIL}"
echo "errors: ${ERROR}"
echo
printf "%b" "${RESULTS}"

if [ "${FAIL}" -gt 0 ] || [ "${ERROR}" -gt 0 ]; then
    exit 1
fi
exit 0
