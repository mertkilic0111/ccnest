#!/usr/bin/env bash
#
# test/run-tests.sh — ccnest self-test harness
#
# Runs fingerprint → install → doctor against each mock project in a temp
# copy so the real test/ directory is not polluted with .claude state.
#
# Exit codes:
#   0 — all mocks passed
#   1 — at least one mock failed

set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP_ROOT="$(mktemp -d)"

# Counters live in files so they survive subshells (the per-mock block runs
# in a subshell to isolate `cd`, so variable assignments inside would not
# propagate to the parent).
COUNT_DIR="${TMP_ROOT}/counters"
mkdir -p "${COUNT_DIR}"
echo 0 > "${COUNT_DIR}/pass"
echo 0 > "${COUNT_DIR}/fail"

log()  { printf '[run-tests] %s\n' "$*"; }
ok()   {
    printf '[run-tests] PASS: %s\n' "$*"
    local n
    n=$(cat "${COUNT_DIR}/pass")
    echo $((n + 1)) > "${COUNT_DIR}/pass"
}
fail() {
    printf '[run-tests] FAIL: %s\n' "$*" >&2
    local n
    n=$(cat "${COUNT_DIR}/fail")
    echo $((n + 1)) > "${COUNT_DIR}/fail"
}

cleanup() { rm -rf "${TMP_ROOT}"; }
trap cleanup EXIT

run_one() {
    local mock="$1"       # directory name under test/
    local expected="$2"   # expected primary_language in fingerprint

    log "---- ${mock} ----"

    local target="${TMP_ROOT}/${mock}"
    cp -R "${REPO_ROOT}/test/${mock}" "${target}"

    # Provide a self-contained ccnest source under the target so install.sh's
    # local-repo detection picks it up. install.sh copies core+lang+bin into
    # .claude/ from whatever is at the current directory that looks like ccnest.
    cp -R "${REPO_ROOT}/bin"   "${target}/bin"
    cp -R "${REPO_ROOT}/core"  "${target}/core"
    cp -R "${REPO_ROOT}/lang"  "${target}/lang"
    cp    "${REPO_ROOT}/VERSION" "${target}/VERSION"

    (
        cd "${target}" || exit 1

        # Step 1: fingerprint
        bash bin/fingerprint.sh . > /tmp/fp.log 2>&1 || {
            fail "${mock}: fingerprint.sh crashed"
            cat /tmp/fp.log
            return 1
        }
        if ! grep -q "\"primary_language\": \"${expected}\"" .claude/state/fingerprint.json; then
            fail "${mock}: expected primary_language=${expected}"
            cat .claude/state/fingerprint.json
            return 1
        fi
        ok "${mock}: fingerprint → ${expected}"

        # Step 2: install
        bash bin/install.sh > /tmp/install.log 2>&1 || {
            fail "${mock}: install.sh crashed"
            cat /tmp/install.log
            return 1
        }

        for path in \
            .claude/agents/security-scanner.md \
            .claude/agents/auth-checker.md \
            .claude/agents/impact-analysis.md \
            .claude/agents/link-checker.md \
            .claude/hooks/track-changes.sh \
            .claude/hooks/enforce-postcheck.sh \
            .claude/hooks/intent-router.sh \
            .claude/hooks/session-report.sh \
            .claude/rules/read-before-write.md \
            .claude/commands/check.md \
            .claude/settings.json \
            .claude/VERSION \
            CLAUDE.md
        do
            if [ ! -e "${path}" ]; then
                fail "${mock}: install missing ${path}"
                return 1
            fi
        done

        if ! grep -q "<!-- ccnest:start -->" CLAUDE.md; then
            fail "${mock}: CLAUDE.md missing ccnest markers"
            return 1
        fi

        ok "${mock}: install → all required files present"

        # Step 3: doctor
        # project-map.json is only created by fingerprint-agent, which requires
        # a Claude Code session. Doctor will report that as FAIL (check 10).
        # Every other check should pass.
        bash bin/doctor.sh . > /tmp/doctor.log 2>&1
        local rc=$?

        # We accept rc=0 (fully clean) OR rc=1 with only the project-map check
        # failing. Anything else is an unexpected failure.
        if [ "${rc}" -eq 0 ]; then
            ok "${mock}: doctor → all 13 checks passed"
        else
            # How many FAILs did doctor emit?
            local fail_count
            fail_count=$(grep -c "FAIL" /tmp/doctor.log || true)
            if [ "${fail_count}" -le 1 ] && grep -q "project-map.json" /tmp/doctor.log; then
                ok "${mock}: doctor → 12/13 (only project-map missing, expected)"
            else
                fail "${mock}: doctor reported unexpected failures"
                cat /tmp/doctor.log
                return 1
            fi
        fi
    ) || true
}

log "ccnest self-test harness starting"
log "repo:    ${REPO_ROOT}"
log "scratch: ${TMP_ROOT}"
echo

run_one "mock-php-project"    "php"
run_one "mock-js-project"     "js"
run_one "mock-python-project" "python"

PASS=$(cat "${COUNT_DIR}/pass")
FAIL=$(cat "${COUNT_DIR}/fail")

echo
log "==== summary ===="
log "passed: ${PASS}"
log "failed: ${FAIL}"

if [ "${FAIL}" -gt 0 ]; then
    exit 1
fi
exit 0
