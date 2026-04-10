#!/usr/bin/env bash
#
# install.sh — ccnest installer
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/mertkilic0111/ccnest/main/bin/install.sh | bash
#
# Or locally (from a clone):
#   bash bin/install.sh
#
# Zero runtime deps beyond bash, curl, tar, grep, sed.
# Wrapped in main() for partial-download safety.

set -eu

CCNEST_REPO="${CCNEST_REPO:-mertkilic0111/ccnest}"
CCNEST_VERSION_FALLBACK="0.1.0"
CCNEST_MARKER_START="<!-- ccnest:start -->"
CCNEST_MARKER_END="<!-- ccnest:end -->"

# ----------------------------------------------------------------------------
# Logging
# ----------------------------------------------------------------------------

log()  { printf '[ccnest] %s\n' "$*"; }
warn() { printf '[ccnest] WARNING: %s\n' "$*" >&2; }
fail() { printf '[ccnest] ERROR: %s\n' "$*" >&2; exit 1; }

# ----------------------------------------------------------------------------
# OS detection (Mac sed vs Linux sed)
# ----------------------------------------------------------------------------

detect_os() {
    case "$(uname -s 2>/dev/null || echo unknown)" in
        Darwin*) echo "mac" ;;
        Linux*)  echo "linux" ;;
        MINGW*|MSYS*|CYGWIN*) echo "windows-posix" ;;
        *)       echo "unknown" ;;
    esac
}

# ----------------------------------------------------------------------------
# find_python — print the name of a working Python 3 interpreter, or empty.
# `command -v python3` is not enough on Windows, where the Microsoft Store
# stub is present on PATH but crashes on invocation. We actually run
# `<bin> --version` and accept the first one that exits 0.
# ----------------------------------------------------------------------------

find_python() {
    for bin in python3 python py; do
        if command -v "${bin}" >/dev/null 2>&1; then
            if "${bin}" --version >/dev/null 2>&1; then
                echo "${bin}"
                return 0
            fi
        fi
    done
    return 1
}

sed_in_place() {
    # $1 = sed expression, $2 = file
    if [ "${OS}" = "mac" ]; then
        sed -i '' "$1" "$2"
    else
        sed -i "$1" "$2"
    fi
}

# ----------------------------------------------------------------------------
# Download: tarball from GitHub Release, fallback to git clone
# ----------------------------------------------------------------------------

resolve_version() {
    local api_url="https://api.github.com/repos/${CCNEST_REPO}/releases/latest"
    local v
    v=$(curl -fsSL "${api_url}" 2>/dev/null | grep '"tag_name"' | head -1 | cut -d'"' -f4 | sed 's/^v//') || true
    if [ -z "${v:-}" ]; then
        echo "${CCNEST_VERSION_FALLBACK}"
    else
        echo "${v}"
    fi
}

download_tarball() {
    local version="$1"
    local dest="$2"
    local url="https://github.com/${CCNEST_REPO}/releases/download/v${version}/ccnest-${version}.tar.gz"

    log "downloading ccnest v${version}..."
    if curl -fsSL "${url}" -o "${dest}"; then
        return 0
    fi
    warn "tarball download failed"
    return 1
}

clone_fallback() {
    local dest="$1"
    log "attempting git clone fallback..."
    if command -v git >/dev/null 2>&1; then
        git clone --depth=1 "https://github.com/${CCNEST_REPO}.git" "${dest}" || return 1
        return 0
    fi
    return 1
}

# ----------------------------------------------------------------------------
# Local mode detection: if run from inside the ccnest repo itself
# ----------------------------------------------------------------------------

is_local_repo() {
    [ -d "./core" ] && [ -d "./bin" ] && [ -f "./VERSION" ] && [ -d "./lang" ]
}

# ----------------------------------------------------------------------------
# Fingerprint
# ----------------------------------------------------------------------------

run_fingerprint() {
    local src="$1"
    local target_root="$2"
    log "running fingerprint on ${target_root}..."
    bash "${src}/bin/fingerprint.sh" "${target_root}"
}

read_primary_lang() {
    local fp="$1"
    grep '"primary_language"' "${fp}" | head -1 | cut -d'"' -f4
}

read_secondary_lang() {
    local fp="$1"
    grep '"secondary_language"' "${fp}" | head -1 | cut -d'"' -f4
}

# ----------------------------------------------------------------------------
# Copy layout per Fix E
# ----------------------------------------------------------------------------

copy_core() {
    local src="$1"
    local dst="$2"

    mkdir -p "${dst}/agents" "${dst}/hooks" "${dst}/commands" "${dst}/rules" \
             "${dst}/scripts" "${dst}/templates" "${dst}/state" "${dst}/fixtures" \
             "${dst}/agents/generated" "${dst}/rules/custom"

    cp -R "${src}/core/agents/." "${dst}/agents/" 2>/dev/null || true
    cp -R "${src}/core/hooks/."  "${dst}/hooks/"  2>/dev/null || true
    cp -R "${src}/core/commands/." "${dst}/commands/" 2>/dev/null || true
    cp -R "${src}/core/rules/."  "${dst}/rules/"  2>/dev/null || true
    cp -R "${src}/core/scripts/." "${dst}/scripts/" 2>/dev/null || true
    cp -R "${src}/core/templates/." "${dst}/templates/" 2>/dev/null || true

    # fingerprint script ships with the install for future re-runs
    cp "${src}/bin/fingerprint.sh" "${dst}/scripts/fingerprint.sh" 2>/dev/null || true
    cp "${src}/bin/doctor.sh"      "${dst}/scripts/doctor.sh"      2>/dev/null || true
    cp "${src}/bin/generate.sh"    "${dst}/scripts/generate.sh"    2>/dev/null || true
    cp "${src}/bin/update.sh"      "${dst}/scripts/update.sh"      2>/dev/null || true

    # version stamp
    cp "${src}/VERSION" "${dst}/VERSION"

    # executable bits
    chmod +x "${dst}/hooks/"*.sh 2>/dev/null || true
    chmod +x "${dst}/scripts/"*.sh 2>/dev/null || true
}

copy_lang() {
    local src="$1"
    local dst="$2"
    local lang="$3"

    local lang_dir="${src}/lang/${lang}"
    if [ ! -d "${lang_dir}" ]; then
        warn "no language module for '${lang}', skipping"
        return 0
    fi

    log "installing language module: ${lang}"
    [ -d "${lang_dir}/agents" ] && cp -R "${lang_dir}/agents/." "${dst}/agents/" 2>/dev/null || true
    [ -d "${lang_dir}/rules"  ] && cp -R "${lang_dir}/rules/."  "${dst}/rules/"  2>/dev/null || true
    [ -d "${lang_dir}/hooks"  ] && cp -R "${lang_dir}/hooks/."  "${dst}/hooks/"  2>/dev/null || true

    chmod +x "${dst}/hooks/"*.sh 2>/dev/null || true
}

# ----------------------------------------------------------------------------
# CLAUDE.md create/append/replace per Fix D
# ----------------------------------------------------------------------------

render_claude_md_content() {
    local src="$1"
    local target="$2"
    local tmpl="${src}/core/templates/CLAUDE.md.tmpl"
    if [ -f "${tmpl}" ]; then
        cat "${tmpl}"
    else
        cat <<'CCNEST'
## ccnest active
- Read `.claude/state/project-map.json` before any non-trivial change.
- Follow `.claude/rules/read-before-write.md` — never invent symbols.
- Run `/baseline` before changing critical paths; `/check` after edits.
- Agents report, main session edits. Do not spawn nested subagents.
CCNEST
    fi
}

install_claude_md() {
    local src="$1"
    local target_root="$2"
    local cm="${target_root}/CLAUDE.md"

    local content
    content=$(render_claude_md_content "${src}" "${target_root}")

    if [ ! -f "${cm}" ]; then
        log "creating CLAUDE.md"
        {
            echo "${CCNEST_MARKER_START}"
            echo "${content}"
            echo "${CCNEST_MARKER_END}"
        } > "${cm}"
        return 0
    fi

    if grep -q "${CCNEST_MARKER_START}" "${cm}"; then
        log "updating existing CLAUDE.md ccnest block"
        # Delete old block, then append new. This is safer than in-place sed
        # across Mac/Linux differences with multi-line replacements.
        local tmp
        tmp=$(mktemp)
        awk -v start="${CCNEST_MARKER_START}" -v end="${CCNEST_MARKER_END}" '
            $0 == start {skip=1; next}
            $0 == end   {skip=0; next}
            !skip {print}
        ' "${cm}" > "${tmp}"
        {
            cat "${tmp}"
            echo ""
            echo "${CCNEST_MARKER_START}"
            echo "${content}"
            echo "${CCNEST_MARKER_END}"
        } > "${cm}"
        rm -f "${tmp}"
    else
        log "appending ccnest block to CLAUDE.md"
        {
            echo ""
            echo "${CCNEST_MARKER_START}"
            echo "${content}"
            echo "${CCNEST_MARKER_END}"
        } >> "${cm}"
    fi
}

# ----------------------------------------------------------------------------
# settings.json create or merge per Fix C
# ----------------------------------------------------------------------------

# ----------------------------------------------------------------------------
# register_lang_hooks — add any .claude/hooks/*.sh that is not one of the core
# hooks as a PostToolUse entry in settings.json. Lang-specific hooks
# (*-guard.sh, *-input-guard.sh) are copied by copy_lang() but the settings
# template only registers the 4 core hooks, so without this step the lang
# hooks would be dead code. Idempotent: skips any command already present.
# Requires python3; if unavailable, warns and skips — same graceful policy as
# the settings merge step.
# ----------------------------------------------------------------------------

register_lang_hooks() {
    local target_root="$1"
    local sj="${target_root}/.claude/settings.json"
    local hooks_dir="${target_root}/.claude/hooks"
    local py_bin

    [ -f "${sj}" ] || return 0
    [ -d "${hooks_dir}" ] || return 0

    py_bin=$(find_python || true)
    if [ -z "${py_bin}" ]; then
        warn "no working Python interpreter found — cannot auto-register language hooks"
        warn "after install, add any *-guard.sh from .claude/hooks/ to settings.json manually"
        return 0
    fi

    log "registering language-specific hooks in settings.json (via ${py_bin})"
    "${py_bin}" - "${sj}" "${hooks_dir}" <<'PY' || warn "lang-hook registration failed; check settings.json manually"
import json, os, sys
sj_path, hooks_dir = sys.argv[1], sys.argv[2]

CORE_HOOKS = {
    "track-changes.sh",
    "enforce-postcheck.sh",
    "intent-router.sh",
    "session-report.sh",
}

try:
    with open(sj_path) as f:
        data = json.load(f)
except Exception:
    sys.exit(0)

data.setdefault("hooks", {})
data["hooks"].setdefault("PostToolUse", [])

# Build the set of command strings already registered anywhere in the file.
existing_commands = set()
for entries in data["hooks"].values():
    for entry in entries:
        for h in entry.get("hooks", []):
            cmd = h.get("command", "")
            if cmd:
                existing_commands.add(cmd)

added = 0
for name in sorted(os.listdir(hooks_dir)):
    if not name.endswith(".sh"):
        continue
    if name in CORE_HOOKS:
        continue
    command = f"bash .claude/hooks/{name}"
    if command in existing_commands:
        continue
    data["hooks"]["PostToolUse"].append({
        "matcher": "Edit|Write|MultiEdit",
        "hooks": [
            {"type": "command", "command": command, "timeout": 10}
        ],
    })
    existing_commands.add(command)
    added += 1
    print(f"[ccnest]   + registered {name}")

with open(sj_path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")

print(f"[ccnest]   lang hooks registered: {added}")
PY
}

install_settings_json() {
    local src="$1"
    local target_root="$2"
    local sj="${target_root}/.claude/settings.json"
    local tmpl="${src}/core/templates/settings.json.tmpl"

    mkdir -p "${target_root}/.claude"

    if [ ! -f "${sj}" ]; then
        log "creating .claude/settings.json"
        cp "${tmpl}" "${sj}"
        return 0
    fi

    log "merging ccnest hooks into existing .claude/settings.json"
    local py_bin
    py_bin=$(find_python || true)
    if [ -n "${py_bin}" ]; then
        "${py_bin}" - "${sj}" "${tmpl}" <<'PY' || {
import json, sys
sj_path, tmpl_path = sys.argv[1], sys.argv[2]
try:
    with open(sj_path) as f: existing = json.load(f)
except Exception:
    existing = {}
with open(tmpl_path) as f: new = json.load(f)
existing.setdefault("permissions", new.get("permissions", {}))
existing.setdefault("hooks", {})
for event, entries in new.get("hooks", {}).items():
    bucket = existing["hooks"].setdefault(event, [])
    for entry in entries:
        new_cmds = {h.get("command","") for h in entry.get("hooks", [])}
        seen = False
        for existing_entry in bucket:
            existing_cmds = {h.get("command","") for h in existing_entry.get("hooks", [])}
            if new_cmds & existing_cmds:
                seen = True; break
        if not seen:
            bucket.append(entry)
with open(sj_path, "w") as f:
    json.dump(existing, f, indent=2)
    f.write("\n")
PY
            warn "JSON merge failed, keeping existing settings.json — manual merge needed"
            return 0
        }
    else
        warn "no working Python interpreter — cannot safely merge settings.json; leaving untouched"
        warn "manually copy hooks from: ${tmpl}"
    fi
}

# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------

main() {
    OS=$(detect_os)
    log "ccnest installer — os=${OS}"

    TARGET_ROOT="$(pwd)"
    SRC_ROOT=""
    TMP_CLEANUP=""

    if is_local_repo; then
        SRC_ROOT="$(pwd)"
        log "local repo mode — src=${SRC_ROOT}"
        # when run from inside the ccnest repo, TARGET_ROOT is still cwd —
        # caller must be inside the project they want to install into.
        # If SRC_ROOT == TARGET_ROOT we still proceed (developer self-test).
    else
        local version
        version=$(resolve_version)
        local tmp
        tmp=$(mktemp -d)
        TMP_CLEANUP="${tmp}"
        trap 'rm -rf "${TMP_CLEANUP}"' EXIT
        local tarball="${tmp}/ccnest.tar.gz"
        if download_tarball "${version}" "${tarball}"; then
            tar -xzf "${tarball}" -C "${tmp}"
            SRC_ROOT=$(find "${tmp}" -maxdepth 2 -type d -name "ccnest*" | head -1)
            [ -z "${SRC_ROOT}" ] && SRC_ROOT="${tmp}"
        elif clone_fallback "${tmp}/ccnest"; then
            SRC_ROOT="${tmp}/ccnest"
        else
            fail "could not download ccnest — check network or install git"
        fi
    fi

    [ ! -d "${SRC_ROOT}/core" ] && fail "ccnest source layout invalid at ${SRC_ROOT}"

    CLAUDE_DIR="${TARGET_ROOT}/.claude"
    mkdir -p "${CLAUDE_DIR}/state"

    run_fingerprint "${SRC_ROOT}" "${TARGET_ROOT}"

    local fp="${CLAUDE_DIR}/state/fingerprint.json"
    local primary secondary
    primary=$(read_primary_lang "${fp}")
    secondary=$(read_secondary_lang "${fp}")

    log "detected primary language: ${primary}"
    [ "${secondary}" != "none" ] && warn "polyglot project — secondary=${secondary}. Only '${primary}' module installed. Manually copy lang/${secondary}/ for full support."

    copy_core "${SRC_ROOT}" "${CLAUDE_DIR}"
    copy_lang "${SRC_ROOT}" "${CLAUDE_DIR}" "${primary}"

    install_claude_md  "${SRC_ROOT}" "${TARGET_ROOT}"
    install_settings_json "${SRC_ROOT}" "${TARGET_ROOT}"
    register_lang_hooks "${TARGET_ROOT}"

    # Initial empty state files
    : > "${CLAUDE_DIR}/state/changed-files.log"
    echo "0" > "${CLAUDE_DIR}/state/stop-loop-counter"

    # TMP_CLEANUP removal handled by EXIT trap set above.

    log "install complete"
    log "files installed under: ${CLAUDE_DIR}"
    log "next steps:"
    log "  1. restart Claude Code so hooks load"
    log "  2. run /baseline before editing critical paths"
    log "  3. run /check after edits"
}

main "$@"
