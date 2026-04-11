#!/usr/bin/env bash
#
# doctor.sh — ccnest health check (13 checks)
#
# Prints PASS/FAIL per check. Exits 0 if all pass, 1 otherwise.

set -u

ROOT="${1:-$(pwd)}"
CLAUDE_DIR="${ROOT}/.claude"

PASS=0
FAIL=0

green() { printf '\033[32m%s\033[0m' "$1"; }
red()   { printf '\033[31m%s\033[0m' "$1"; }

check() {
    local name="$1"
    local ok="$2"
    local detail="${3:-}"
    if [ "${ok}" = "1" ]; then
        printf '  [%s] %s\n' "$(green PASS)" "${name}"
        PASS=$((PASS + 1))
    else
        printf '  [%s] %s' "$(red FAIL)" "${name}"
        [ -n "${detail}" ] && printf ' — %s' "${detail}"
        printf '\n'
        FAIL=$((FAIL + 1))
    fi
}

echo "[ccnest doctor] running health checks on ${CLAUDE_DIR}"
echo

# ----------------------------------------------------------------------------
# 1. .claude directory exists
# ----------------------------------------------------------------------------
if [ -d "${CLAUDE_DIR}" ]; then check "1/13 .claude directory exists" 1; else check "1/13 .claude directory exists" 0 "run install.sh"; fi

# ----------------------------------------------------------------------------
# 2. Required subdirectories
# ----------------------------------------------------------------------------
missing_dirs=""
for d in agents hooks commands rules scripts templates state; do
    [ -d "${CLAUDE_DIR}/${d}" ] || missing_dirs="${missing_dirs} ${d}"
done
if [ -z "${missing_dirs}" ]; then check "2/13 core subdirectories present" 1; else check "2/13 core subdirectories present" 0 "missing:${missing_dirs}"; fi

# ----------------------------------------------------------------------------
# 3. Required core agents
# ----------------------------------------------------------------------------
missing_agents=""
for a in impact-analysis security-scanner auth-checker smoke-runner duplicate-detector batch-editor fingerprint-agent link-checker; do
    [ -f "${CLAUDE_DIR}/agents/${a}.md" ] || missing_agents="${missing_agents} ${a}"
done
if [ -z "${missing_agents}" ]; then check "3/13 core agents present" 1; else check "3/13 core agents present" 0 "missing:${missing_agents}"; fi

# ----------------------------------------------------------------------------
# 4. Required hooks
# ----------------------------------------------------------------------------
missing_hooks=""
for h in track-changes enforce-postcheck intent-router session-report; do
    [ -f "${CLAUDE_DIR}/hooks/${h}.sh" ] || missing_hooks="${missing_hooks} ${h}"
done
if [ -z "${missing_hooks}" ]; then check "4/13 core hooks present" 1; else check "4/13 core hooks present" 0 "missing:${missing_hooks}"; fi

# ----------------------------------------------------------------------------
# 5. Required rules
# ----------------------------------------------------------------------------
missing_rules=""
for r in read-before-write data-flow-analysis input-security smoke-test-rules auto-trigger-rules; do
    [ -f "${CLAUDE_DIR}/rules/${r}.md" ] || missing_rules="${missing_rules} ${r}"
done
if [ -z "${missing_rules}" ]; then check "5/13 core rules present" 1; else check "5/13 core rules present" 0 "missing:${missing_rules}"; fi

# ----------------------------------------------------------------------------
# 6. Required commands
# ----------------------------------------------------------------------------
missing_cmds=""
for c in check baseline scan report update-ecosystem; do
    [ -f "${CLAUDE_DIR}/commands/${c}.md" ] || missing_cmds="${missing_cmds} ${c}"
done
if [ -z "${missing_cmds}" ]; then check "6/13 commands present" 1; else check "6/13 commands present" 0 "missing:${missing_cmds}"; fi

# ----------------------------------------------------------------------------
# 7. settings.json exists
# ----------------------------------------------------------------------------
if [ -f "${CLAUDE_DIR}/settings.json" ]; then check "7/13 settings.json exists" 1; else check "7/13 settings.json exists" 0; fi

# ----------------------------------------------------------------------------
# 8. CLAUDE.md has ccnest block
# ----------------------------------------------------------------------------
if [ -f "${ROOT}/CLAUDE.md" ] && grep -q "<!-- ccnest:start -->" "${ROOT}/CLAUDE.md" 2>/dev/null; then
    check "8/13 CLAUDE.md has ccnest block" 1
else
    check "8/13 CLAUDE.md has ccnest block" 0 "markers missing"
fi

# ----------------------------------------------------------------------------
# 9. fingerprint.json
# ----------------------------------------------------------------------------
if [ -f "${CLAUDE_DIR}/state/fingerprint.json" ]; then
    if grep -q '"primary_language"' "${CLAUDE_DIR}/state/fingerprint.json"; then
        check "9/13 fingerprint.json valid" 1
    else
        check "9/13 fingerprint.json valid" 0 "missing primary_language"
    fi
else
    check "9/13 fingerprint.json valid" 0 "not generated"
fi

# ----------------------------------------------------------------------------
# 10. project-map.json (optional info)
# ----------------------------------------------------------------------------
if [ -f "${CLAUDE_DIR}/state/project-map.json" ]; then
    check "10/13 project-map.json present" 1
else
    check "10/13 project-map.json present" 0 "run fingerprint-agent via /update-ecosystem"
fi

# ----------------------------------------------------------------------------
# 11. smoke.sh executable
# ----------------------------------------------------------------------------
if [ -f "${CLAUDE_DIR}/scripts/smoke.sh" ]; then
    if [ -x "${CLAUDE_DIR}/scripts/smoke.sh" ]; then
        check "11/13 smoke.sh executable" 1
    else
        check "11/13 smoke.sh executable" 0 "chmod +x needed"
    fi
else
    check "11/13 smoke.sh executable" 0 "not installed"
fi

# ----------------------------------------------------------------------------
# 12. Hook syntax valid (bash -n)
# ----------------------------------------------------------------------------
bad_hooks=""
if [ -d "${CLAUDE_DIR}/hooks" ]; then
    for f in "${CLAUDE_DIR}/hooks/"*.sh; do
        [ -f "${f}" ] || continue
        bash -n "${f}" 2>/dev/null || bad_hooks="${bad_hooks} $(basename "${f}")"
    done
fi
if [ -z "${bad_hooks}" ]; then check "12/13 hook syntax valid" 1; else check "12/13 hook syntax valid" 0 "bad:${bad_hooks}"; fi

# ----------------------------------------------------------------------------
# 13. Every hook file in .claude/hooks/ is registered in settings.json.
#     Catches the class of bug where copy_lang() drops a file into hooks/ but
#     settings.json never invokes it, making the hook dead code.
# ----------------------------------------------------------------------------
unreg_hooks=""
SJ="${CLAUDE_DIR}/settings.json"
if [ -d "${CLAUDE_DIR}/hooks" ] && [ -f "${SJ}" ]; then
    for f in "${CLAUDE_DIR}/hooks/"*.sh; do
        [ -f "${f}" ] || continue
        base=$(basename "${f}")
        # We register lang hooks as `bash .claude/hooks/<name>`; accept any
        # form that names the file so hand-registered entries still count.
        if ! grep -q "hooks/${base}" "${SJ}" 2>/dev/null; then
            unreg_hooks="${unreg_hooks} ${base}"
        fi
    done
fi
if [ -z "${unreg_hooks}" ]; then
    check "13/13 all hooks registered in settings.json" 1
else
    check "13/13 all hooks registered in settings.json" 0 "unregistered:${unreg_hooks}"
fi

echo
TOTAL=$((PASS + FAIL))
if [ "${FAIL}" -eq 0 ]; then
    printf '[ccnest doctor] %s: %d/%d checks passed\n' "$(green OK)" "${PASS}" "${TOTAL}"
    exit 0
else
    printf '[ccnest doctor] %s: %d/%d passed, %d failed\n' "$(red PROBLEMS)" "${PASS}" "${TOTAL}" "${FAIL}"
    exit 1
fi
