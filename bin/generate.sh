#!/usr/bin/env bash
#
# generate.sh — materialize a project-specific agent from the template
#
# Usage:
#   bash bin/generate.sh <agent-name>
#   bash bin/generate.sh            # read from pending-generations.txt
#
# Replaces placeholders from fingerprint.json + project-map.json
# and writes to .claude/agents/generated/<agent-name>.md.

set -eu

ROOT="$(pwd)"
CLAUDE_DIR="${ROOT}/.claude"
STATE="${CLAUDE_DIR}/state"
TMPL="${CLAUDE_DIR}/templates/agent.md.tmpl"
OUT_DIR="${CLAUDE_DIR}/agents/generated"
PENDING="${STATE}/pending-generations.txt"

log()  { printf '[ccnest generate] %s\n' "$*"; }
warn() { printf '[ccnest generate] WARNING: %s\n' "$*" >&2; }
fail() { printf '[ccnest generate] ERROR: %s\n' "$*" >&2; exit 1; }

[ -f "${TMPL}" ] || fail "template not found: ${TMPL}"

mkdir -p "${OUT_DIR}"

# ----------------------------------------------------------------------------
# Read a JSON string field with grep+cut (no jq dependency)
# ----------------------------------------------------------------------------

jget() {
    local file="$1" key="$2" default="$3"
    [ -f "${file}" ] || { echo "${default}"; return; }
    local v
    v=$(grep "\"${key}\"" "${file}" | head -1 | sed -E 's/.*"'"${key}"'"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/')
    [ -z "${v}" ] && v="${default}"
    echo "${v}"
}

FP="${STATE}/fingerprint.json"
PMAP="${STATE}/project-map.json"

PRIMARY_LANG=$(jget "${FP}"  "primary_language" "unknown")
FRAMEWORK=$(jget   "${FP}"  "framework"        "unknown")
DB_ACCESS=$(jget   "${FP}"  "db_access"        "unknown")
AUTH_MW=$(jget     "${FP}"  "auth_middleware"  "unknown")
ENTRY_DIR=$(jget   "${FP}"  "entry_points_dir" "unknown")

# project-map may override with richer data
[ -f "${PMAP}" ] && {
    tmp=$(jget "${PMAP}" "auth_middleware" ""); [ -n "${tmp}" ] && AUTH_MW="${tmp}"
    tmp=$(jget "${PMAP}" "db_access" "");       [ -n "${tmp}" ] && DB_ACCESS="${tmp}"
}

# ----------------------------------------------------------------------------
# Determine target agents
# ----------------------------------------------------------------------------

AGENTS=""
if [ $# -ge 1 ]; then
    AGENTS="$1"
elif [ -f "${PENDING}" ]; then
    AGENTS=$(grep -v '^[[:space:]]*$' "${PENDING}" | grep -v '^#' || true)
fi

[ -z "${AGENTS}" ] && { log "nothing to generate"; exit 0; }

# ----------------------------------------------------------------------------
# Render template
# ----------------------------------------------------------------------------

render_one() {
    local name="$1"
    local out="${OUT_DIR}/${name}.md"

    log "generating ${name} → ${out}"

    sed \
        -e "s|{{AGENT_NAME}}|${name}|g" \
        -e "s|{{PRIMARY_LANG}}|${PRIMARY_LANG}|g" \
        -e "s|{{FRAMEWORK}}|${FRAMEWORK}|g" \
        -e "s|{{DB_ACCESS}}|${DB_ACCESS}|g" \
        -e "s|{{AUTH_MIDDLEWARE}}|${AUTH_MW}|g" \
        -e "s|{{ENTRY_POINTS}}|${ENTRY_DIR}|g" \
        "${TMPL}" > "${out}"
}

TMP_PENDING=""
[ -f "${PENDING}" ] && TMP_PENDING=$(mktemp) && cp "${PENDING}" "${TMP_PENDING}"

while IFS= read -r name; do
    name=$(echo "${name}" | tr -d '[:space:]')
    [ -z "${name}" ] && continue
    render_one "${name}"
    # Remove from pending list
    if [ -n "${TMP_PENDING}" ]; then
        grep -v "^${name}\$" "${TMP_PENDING}" > "${TMP_PENDING}.new" || true
        mv "${TMP_PENDING}.new" "${TMP_PENDING}"
    fi
done <<EOF
${AGENTS}
EOF

if [ -n "${TMP_PENDING}" ]; then
    mv "${TMP_PENDING}" "${PENDING}"
fi

log "done"
