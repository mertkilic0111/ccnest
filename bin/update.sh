#!/usr/bin/env bash
#
# update.sh — pull the latest ccnest, preserve user files
#
# Overwrites core + detected lang module.
# PROTECTS: agents/generated, rules/custom, state, fixtures.
# Re-merges settings.json.

set -eu

CCNEST_REPO="${CCNEST_REPO:-mertkilic0111/ccnest}"

log()  { printf '[ccnest update] %s\n' "$*"; }
warn() { printf '[ccnest update] WARNING: %s\n' "$*" >&2; }
fail() { printf '[ccnest update] ERROR: %s\n' "$*" >&2; exit 1; }

# Resolve a working Python 3 interpreter. Windows git-bash ships a
# non-functional python3 stub, so we must actually invoke --version.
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

TARGET_ROOT="$(pwd)"
CLAUDE_DIR="${TARGET_ROOT}/.claude"

[ -d "${CLAUDE_DIR}" ] || fail "no .claude/ directory — run install.sh first"

CURRENT_VERSION="unknown"
if [ -f "${CLAUDE_DIR}/VERSION" ]; then
    CURRENT_VERSION=$(head -1 "${CLAUDE_DIR}/VERSION" | tr -d '[:space:]')
fi

log "current version: ${CURRENT_VERSION}"

LATEST=$(curl -fsSL "https://api.github.com/repos/${CCNEST_REPO}/releases/latest" 2>/dev/null \
    | grep '"tag_name"' | head -1 | cut -d'"' -f4 | sed 's/^v//') || true

if [ -z "${LATEST:-}" ]; then
    warn "could not resolve latest version from GitHub API — aborting"
    exit 1
fi

log "latest version: ${LATEST}"

if [ "${CURRENT_VERSION}" = "${LATEST}" ]; then
    log "already up to date"
    exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "${TMP}"' EXIT

URL="https://github.com/${CCNEST_REPO}/releases/download/v${LATEST}/ccnest-${LATEST}.tar.gz"
log "downloading ${URL}"
curl -fsSL "${URL}" -o "${TMP}/ccnest.tar.gz" || fail "download failed"
tar -xzf "${TMP}/ccnest.tar.gz" -C "${TMP}"

SRC=$(find "${TMP}" -maxdepth 2 -type d -name "ccnest*" | head -1)
[ -z "${SRC}" ] && SRC="${TMP}"
[ ! -d "${SRC}/core" ] && fail "invalid tarball layout"

# ----------------------------------------------------------------------------
# Backup protected dirs before overwrite
# ----------------------------------------------------------------------------

BACKUP="${TMP}/backup"
mkdir -p "${BACKUP}"

protect() {
    local rel="$1"
    if [ -e "${CLAUDE_DIR}/${rel}" ]; then
        mkdir -p "$(dirname "${BACKUP}/${rel}")"
        cp -R "${CLAUDE_DIR}/${rel}" "${BACKUP}/${rel}"
        log "protected: ${rel}"
    fi
}

protect "agents/generated"
protect "rules/custom"
protect "state"
protect "fixtures"

# ----------------------------------------------------------------------------
# Detect installed language (from fingerprint)
# ----------------------------------------------------------------------------

FP="${CLAUDE_DIR}/state/fingerprint.json"
PRIMARY="unknown"
if [ -f "${FP}" ]; then
    PRIMARY=$(grep '"primary_language"' "${FP}" | head -1 | cut -d'"' -f4)
fi

log "overwriting core/ and lang/${PRIMARY}/"

# Core overwrite
for sub in agents hooks commands rules scripts templates; do
    if [ -d "${SRC}/core/${sub}" ]; then
        mkdir -p "${CLAUDE_DIR}/${sub}"
        cp -R "${SRC}/core/${sub}/." "${CLAUDE_DIR}/${sub}/"
    fi
done

# Lang overwrite
if [ "${PRIMARY}" != "unknown" ] && [ -d "${SRC}/lang/${PRIMARY}" ]; then
    for sub in agents hooks rules; do
        [ -d "${SRC}/lang/${PRIMARY}/${sub}" ] && cp -R "${SRC}/lang/${PRIMARY}/${sub}/." "${CLAUDE_DIR}/${sub}/"
    done
fi

# Ship updated bin scripts into .claude/scripts/
for f in fingerprint.sh doctor.sh generate.sh update.sh; do
    [ -f "${SRC}/bin/${f}" ] && cp "${SRC}/bin/${f}" "${CLAUDE_DIR}/scripts/${f}"
done

# ----------------------------------------------------------------------------
# Restore protected dirs
# ----------------------------------------------------------------------------

for rel in agents/generated rules/custom state fixtures; do
    if [ -d "${BACKUP}/${rel}" ]; then
        mkdir -p "${CLAUDE_DIR}/${rel}"
        cp -R "${BACKUP}/${rel}/." "${CLAUDE_DIR}/${rel}/"
        log "restored: ${rel}"
    fi
done

# ----------------------------------------------------------------------------
# Update VERSION, re-merge settings.json
# ----------------------------------------------------------------------------

cp "${SRC}/VERSION" "${CLAUDE_DIR}/VERSION"

SJ="${TARGET_ROOT}/.claude/settings.json"
TMPL="${SRC}/core/templates/settings.json.tmpl"
PY_BIN=$(find_python || true)
if [ -f "${SJ}" ] && [ -f "${TMPL}" ] && [ -n "${PY_BIN}" ]; then
    log "re-merging settings.json (via ${PY_BIN})"
    "${PY_BIN}" - "${SJ}" "${TMPL}" <<'PY' || warn "settings.json merge failed — manual review needed"
import json, sys
sj_path, tmpl_path = sys.argv[1], sys.argv[2]
with open(sj_path) as f: existing = json.load(f)
with open(tmpl_path) as f: new = json.load(f)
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
    json.dump(existing, f, indent=2); f.write("\n")
PY
fi

# ----------------------------------------------------------------------------
# Register any language-specific hook copied into .claude/hooks/ that is not
# one of the 4 core hooks. Identical logic to install.sh::register_lang_hooks.
# ----------------------------------------------------------------------------

if [ -f "${SJ}" ] && [ -n "${PY_BIN}" ]; then
    log "registering language-specific hooks in settings.json (via ${PY_BIN})"
    "${PY_BIN}" - "${SJ}" "${CLAUDE_DIR}/hooks" <<'PY' || warn "lang-hook registration failed; check settings.json manually"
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

existing_commands = set()
for entries in data["hooks"].values():
    for entry in entries:
        for h in entry.get("hooks", []):
            cmd = h.get("command", "")
            if cmd:
                existing_commands.add(cmd)

if not os.path.isdir(hooks_dir):
    sys.exit(0)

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
    print(f"[ccnest update]   + registered {name}")

with open(sj_path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")

print(f"[ccnest update]   lang hooks registered: {added}")
PY
fi

chmod +x "${CLAUDE_DIR}/hooks/"*.sh 2>/dev/null || true
chmod +x "${CLAUDE_DIR}/scripts/"*.sh 2>/dev/null || true

log "updated ${CURRENT_VERSION} → ${LATEST}"
log "protected user files under agents/generated, rules/custom, state, fixtures"
log "restart Claude Code to reload hooks"
