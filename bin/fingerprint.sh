#!/usr/bin/env bash
#
# fingerprint.sh — detect language, framework, and key patterns
#
# Writes:
#   .claude/state/fingerprint.json — machine-readable project signature
#
# Zero dependencies. Pure bash + POSIX tools (find, grep, wc, sort, head).
# Exits 0 always; fingerprint.json will contain best-effort data.

set -u

ROOT="${1:-$(pwd)}"
STATE_DIR="${ROOT}/.claude/state"
OUT="${STATE_DIR}/fingerprint.json"

mkdir -p "${STATE_DIR}"

# ----------------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------------

count_files() {
    local ext="$1"
    find "${ROOT}" \
        -type d \( -name node_modules -o -name vendor -o -name .git -o -name .claude -o -name dist -o -name build -o -name __pycache__ -o -name .venv -o -name venv \) -prune -o \
        -type f -name "*.${ext}" -print 2>/dev/null | wc -l | tr -d ' '
}

has_file() {
    local f="$1"
    [ -f "${ROOT}/${f}" ]
}

grep_any() {
    local pattern="$1"
    shift
    find "${ROOT}" \
        -type d \( -name node_modules -o -name vendor -o -name .git -o -name .claude -o -name dist -o -name build -o -name __pycache__ -o -name .venv -o -name venv \) -prune -o \
        -type f \( "$@" \) -print0 2>/dev/null \
        | xargs -0 grep -l -E "${pattern}" 2>/dev/null | head -1
}

json_escape() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/\\t/g' | tr -d '\n\r'
}

# ----------------------------------------------------------------------------
# Language detection — count files per extension
# ----------------------------------------------------------------------------

PHP_COUNT=$(count_files php)
JS_COUNT=$(count_files js)
TS_COUNT=$(count_files ts)
JSX_COUNT=$(count_files jsx)
TSX_COUNT=$(count_files tsx)
PY_COUNT=$(count_files py)

JS_TOTAL=$((JS_COUNT + TS_COUNT + JSX_COUNT + TSX_COUNT))

PRIMARY_LANG="unknown"
PRIMARY_COUNT=0
PRIMARY_EXT=""

if [ "${PHP_COUNT}" -gt "${PRIMARY_COUNT}" ]; then
    PRIMARY_LANG="php"; PRIMARY_COUNT="${PHP_COUNT}"; PRIMARY_EXT="php"
fi
if [ "${JS_TOTAL}" -gt "${PRIMARY_COUNT}" ]; then
    PRIMARY_LANG="js"; PRIMARY_COUNT="${JS_TOTAL}"; PRIMARY_EXT="js"
    if [ "${TS_COUNT}" -gt "${JS_COUNT}" ]; then PRIMARY_EXT="ts"; fi
fi
if [ "${PY_COUNT}" -gt "${PRIMARY_COUNT}" ]; then
    PRIMARY_LANG="python"; PRIMARY_COUNT="${PY_COUNT}"; PRIMARY_EXT="py"
fi

# Secondary language (second highest count above zero)
SECONDARY_LANG="none"
SECONDARY_COUNT=0
for pair in "php:${PHP_COUNT}" "js:${JS_TOTAL}" "python:${PY_COUNT}"; do
    name="${pair%%:*}"
    count="${pair##*:}"
    if [ "${name}" != "${PRIMARY_LANG}" ] && [ "${count}" -gt "${SECONDARY_COUNT}" ]; then
        SECONDARY_LANG="${name}"
        SECONDARY_COUNT="${count}"
    fi
done

# ----------------------------------------------------------------------------
# Framework detection
# ----------------------------------------------------------------------------

FRAMEWORK="unknown"

case "${PRIMARY_LANG}" in
    php)
        if has_file "artisan"; then FRAMEWORK="laravel"
        elif has_file "bin/console" && has_file "symfony.lock"; then FRAMEWORK="symfony"
        elif has_file "wp-config.php"; then FRAMEWORK="wordpress"
        elif has_file "composer.json"; then FRAMEWORK="composer"
        else FRAMEWORK="php-vanilla"
        fi
        ;;
    js)
        if has_file "next.config.js" || has_file "next.config.mjs" || has_file "next.config.ts"; then FRAMEWORK="nextjs"
        elif has_file "nuxt.config.js" || has_file "nuxt.config.ts"; then FRAMEWORK="nuxt"
        elif has_file "remix.config.js"; then FRAMEWORK="remix"
        elif has_file "angular.json"; then FRAMEWORK="angular"
        elif has_file "svelte.config.js"; then FRAMEWORK="svelte"
        elif has_file "package.json"; then
            if grep -q '"express"' "${ROOT}/package.json" 2>/dev/null; then FRAMEWORK="express"
            elif grep -q '"fastify"' "${ROOT}/package.json" 2>/dev/null; then FRAMEWORK="fastify"
            elif grep -q '"react"' "${ROOT}/package.json" 2>/dev/null; then FRAMEWORK="react"
            elif grep -q '"vue"' "${ROOT}/package.json" 2>/dev/null; then FRAMEWORK="vue"
            else FRAMEWORK="node"
            fi
        fi
        ;;
    python)
        if has_file "manage.py"; then FRAMEWORK="django"
        elif grep_any "from fastapi" -name "*.py" >/dev/null 2>&1; then FRAMEWORK="fastapi"
        elif grep_any "from flask" -name "*.py" >/dev/null 2>&1; then FRAMEWORK="flask"
        elif has_file "pyproject.toml"; then FRAMEWORK="python-project"
        else FRAMEWORK="python-vanilla"
        fi
        ;;
esac

# ----------------------------------------------------------------------------
# Auth middleware guess
# ----------------------------------------------------------------------------

AUTH_MIDDLEWARE="unknown"
case "${PRIMARY_LANG}" in
    php)
        if grep_any "function[[:space:]]+requireLogin" -name "*.php" >/dev/null 2>&1; then AUTH_MIDDLEWARE="requireLogin"
        elif grep_any "function[[:space:]]+auth_check" -name "*.php" >/dev/null 2>&1; then AUTH_MIDDLEWARE="auth_check"
        elif grep_any "Auth::check" -name "*.php" >/dev/null 2>&1; then AUTH_MIDDLEWARE="Auth::check"
        elif grep_any "\\\$_SESSION\\[" -name "*.php" >/dev/null 2>&1; then AUTH_MIDDLEWARE="session-based"
        fi
        ;;
    js)
        if grep_any "authMiddleware" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then AUTH_MIDDLEWARE="authMiddleware"
        elif grep_any "requireAuth" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then AUTH_MIDDLEWARE="requireAuth"
        elif grep_any "getServerSession" -name "*.ts" -o -name "*.js" >/dev/null 2>&1; then AUTH_MIDDLEWARE="getServerSession"
        fi
        ;;
    python)
        if grep_any "@login_required" -name "*.py" >/dev/null 2>&1; then AUTH_MIDDLEWARE="login_required"
        elif grep_any "Depends\\(.*auth" -name "*.py" >/dev/null 2>&1; then AUTH_MIDDLEWARE="Depends-auth"
        elif grep_any "@jwt_required" -name "*.py" >/dev/null 2>&1; then AUTH_MIDDLEWARE="jwt_required"
        fi
        ;;
esac

# ----------------------------------------------------------------------------
# Input sanitization guess
# ----------------------------------------------------------------------------

SANITIZE_FN="unknown"
case "${PRIMARY_LANG}" in
    php)
        for fn in sanitize cleanInput clean_input escape filter_input htmlspecialchars; do
            if grep_any "function[[:space:]]+${fn}" -name "*.php" >/dev/null 2>&1; then
                SANITIZE_FN="${fn}"; break
            fi
        done
        ;;
    js)
        for fn in sanitize escapeHtml DOMPurify validator xss; do
            if grep_any "${fn}" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then
                SANITIZE_FN="${fn}"; break
            fi
        done
        ;;
    python)
        for fn in bleach html.escape escape sanitize; do
            if grep_any "${fn}" -name "*.py" >/dev/null 2>&1; then
                SANITIZE_FN="${fn}"; break
            fi
        done
        ;;
esac

# ----------------------------------------------------------------------------
# DB access pattern
# ----------------------------------------------------------------------------

DB_ACCESS="unknown"
case "${PRIMARY_LANG}" in
    php)
        if grep_any "->prepare\\(" -name "*.php" >/dev/null 2>&1; then DB_ACCESS="pdo-prepared"
        elif grep_any "mysqli_query" -name "*.php" >/dev/null 2>&1; then DB_ACCESS="mysqli-raw"
        elif grep_any "Eloquent" -name "*.php" >/dev/null 2>&1; then DB_ACCESS="eloquent-orm"
        elif grep_any "mysql_query" -name "*.php" >/dev/null 2>&1; then DB_ACCESS="raw-deprecated"
        fi
        ;;
    js)
        if grep_any "prisma" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then DB_ACCESS="prisma-orm"
        elif grep_any "sequelize" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then DB_ACCESS="sequelize-orm"
        elif grep_any "knex" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then DB_ACCESS="knex-query-builder"
        elif grep_any "typeorm" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then DB_ACCESS="typeorm"
        elif grep_any "pg\\.query" -name "*.js" -o -name "*.ts" >/dev/null 2>&1; then DB_ACCESS="pg-raw"
        fi
        ;;
    python)
        if grep_any "models\\.Model" -name "*.py" >/dev/null 2>&1; then DB_ACCESS="django-orm"
        elif grep_any "sqlalchemy" -name "*.py" >/dev/null 2>&1; then DB_ACCESS="sqlalchemy"
        elif grep_any "psycopg2" -name "*.py" >/dev/null 2>&1; then DB_ACCESS="psycopg2-raw"
        fi
        ;;
esac

# ----------------------------------------------------------------------------
# Entry-points guess
# ----------------------------------------------------------------------------

ENTRY_POINTS_DIR="unknown"
case "${PRIMARY_LANG}" in
    php)
        for d in public routes api handlers controllers; do
            if [ -d "${ROOT}/${d}" ]; then ENTRY_POINTS_DIR="${d}"; break; fi
        done
        ;;
    js)
        for d in "pages/api" "app/api" routes src/routes api controllers; do
            if [ -d "${ROOT}/${d}" ]; then ENTRY_POINTS_DIR="${d}"; break; fi
        done
        ;;
    python)
        for d in views api routes handlers; do
            if [ -d "${ROOT}/${d}" ]; then ENTRY_POINTS_DIR="${d}"; break; fi
        done
        ;;
esac

# ----------------------------------------------------------------------------
# Total files (rough size signal)
# ----------------------------------------------------------------------------

TOTAL_FILES=$(find "${ROOT}" \
    -type d \( -name node_modules -o -name vendor -o -name .git -o -name .claude -o -name dist -o -name build -o -name __pycache__ -o -name .venv -o -name venv \) -prune -o \
    -type f -print 2>/dev/null | wc -l | tr -d ' ')

# ----------------------------------------------------------------------------
# Version pull
# ----------------------------------------------------------------------------

CCNEST_VERSION="0.1.0"
if [ -f "${ROOT}/.claude/VERSION" ]; then
    CCNEST_VERSION=$(head -1 "${ROOT}/.claude/VERSION" | tr -d '[:space:]')
fi

# ----------------------------------------------------------------------------
# Write fingerprint.json
# ----------------------------------------------------------------------------

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

cat > "${OUT}" <<JSON
{
  "ccnest_version": "${CCNEST_VERSION}",
  "generated_at": "${TIMESTAMP}",
  "root": "$(json_escape "${ROOT}")",
  "primary_language": "${PRIMARY_LANG}",
  "primary_extension": "${PRIMARY_EXT}",
  "secondary_language": "${SECONDARY_LANG}",
  "framework": "${FRAMEWORK}",
  "auth_middleware": "${AUTH_MIDDLEWARE}",
  "sanitize_function": "${SANITIZE_FN}",
  "db_access": "${DB_ACCESS}",
  "entry_points_dir": "${ENTRY_POINTS_DIR}",
  "file_counts": {
    "php": ${PHP_COUNT},
    "js": ${JS_COUNT},
    "ts": ${TS_COUNT},
    "jsx": ${JSX_COUNT},
    "tsx": ${TSX_COUNT},
    "py": ${PY_COUNT},
    "total": ${TOTAL_FILES}
  },
  "polyglot": $( [ "${SECONDARY_COUNT}" -gt 0 ] && echo "true" || echo "false" )
}
JSON

echo "[ccnest] fingerprint written to ${OUT}"
echo "[ccnest] primary=${PRIMARY_LANG} framework=${FRAMEWORK} auth=${AUTH_MIDDLEWARE} db=${DB_ACCESS}"

exit 0
