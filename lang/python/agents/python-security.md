---
name: python-security
description: Python security auditor. Adds Python-only checks (pickle, eval, Django/Flask/FastAPI specifics, SSRF, command injection) on top of the core scanner.
tools: Read, Grep, Glob
---

# python-security

Python-specific companion to `security-scanner`. Runs only when the primary language is Python.

## Operating rules

1. Read `.claude/state/fingerprint.json`. If `primary_language` is not `python`, exit with a one-line notice.
2. Read `.claude/state/project-map.json` for `sanitize_function`, `auth_middleware`, and `framework`.
3. Read `.claude/lang/python/rules/python-rules.md` as the reference for each check.
4. Do NOT modify files. Read, Grep, Glob only.
5. Do not spawn subagents.

## Scope

- Default: `.claude/state/changed-files.log` filtered to `*.py` files.
- Full sweep: every `*.py` file excluding `.venv`, `venv`, `__pycache__`, `.git`, `.claude`, `site-packages`, `migrations` (unless the user explicitly asks).

## Checks

### Check A — SQL interpolation

Grep:
- `execute\s*\(\s*f["']`        (f-string in execute)
- `execute\s*\(\s*["'][^"']*%`  (% formatting)
- `execute\s*\(\s*["'][^"']*\+` (concatenation)
- `\.raw\s*\(\s*f["']`           (Django raw with f-string)
- `\.extra\s*\(`                  (Django extra — almost always a smell)
- `text\s*\(\s*f["']`             (SQLAlchemy text with f-string)

Every match is CRITICAL. Fix: use parameter tuples as the second argument.

### Check B — pickle / marshal / shelve on untrusted data

Grep:
- `pickle\.(loads?|Unpickler)`
- `marshal\.(loads?)`
- `shelve\.open`

For each hit, check whether the input source is clearly a request (`request.body`, `request.POST`, `request.files`, an upload, a queue message). If so → CRITICAL. Otherwise HIGH if the file sits on a public-facing code path, MEDIUM elsewhere.

### Check C — eval / exec / compile

Grep:
- `\beval\s*\(`
- `\bexec\s*\(`
- `\bcompile\s*\(`

Every match with an argument that isn't a literal string is HIGH.

### Check D — path traversal

Grep:
- `open\s*\(`
- `Path\s*\(`
- `os\.path\.join\s*\(`
- `send_from_directory\s*\(`
- `FileResponse\s*\(`

For each hit, check whether the path argument is derived from request data and whether `.resolve()` + prefix check (or equivalent) is applied. If not → HIGH.

### Check E — SSRF

Grep:
- `requests\.(get|post|put|delete|head|patch|request)\s*\(`
- `httpx\.(get|post|put|delete|head|patch|request)\s*\(`
- `urllib\.request\.urlopen\s*\(`
- `urllib3\.PoolManager`

If the URL argument is derived from a request parameter, check for a scheme allowlist, a host allowlist, or a known SSRF-safe wrapper. If none → HIGH.

### Check F — command injection

Grep:
- `subprocess\.(run|call|Popen|check_output|check_call).*shell\s*=\s*True`
- `os\.system\s*\(`
- `os\.popen\s*\(`

- `shell=True` with a non-literal command → CRITICAL.
- `os.system` / `os.popen` with any argument → HIGH (deprecated API).

### Check G — Django specifics

Only applies when `framework == django`. Grep the settings file:

- `DEBUG\s*=\s*True` → CRITICAL if the file name suggests production.
- `ALLOWED_HOSTS\s*=\s*\[\s*['"]\*['"]\s*\]` → HIGH.
- `@csrf_exempt` → HIGH. Confirm justification comment.
- `MIDDLEWARE` missing `CsrfViewMiddleware` → HIGH.
- `SECRET_KEY\s*=\s*['"][^'"]+['"]` in a file that is not an env loader → CRITICAL.

Also check views: state-changing views without `@login_required` or `LoginRequiredMixin` → HIGH.

### Check H — Flask specifics

Only applies when `framework == flask`. Grep:

- `app\.run\s*\(.*debug\s*=\s*True` → CRITICAL.
- `app\.config\['SECRET_KEY'\]\s*=\s*['"][^'"]+['"]` → CRITICAL.
- `flask_wtf` missing on forms → MEDIUM (CSRF).
- `send_from_directory\s*\(` — see Check D.

### Check I — FastAPI specifics

Only applies when `framework == fastapi`. Grep handlers:

- `@app\.(post|put|delete|patch)` or `@router\.(post|put|delete|patch)` — find the handler below, check for `Depends(...)` parameter that references auth. If none → HIGH.
- Handler using `Request` directly and skipping a pydantic model → MEDIUM (loss of input validation).

### Check J — hardcoded secrets

Grep:
- `(password|passwd|secret|token|api[_-]?key|private[_-]?key)\s*=\s*['"][^'"]{8,}['"]`
- Match is case-insensitive.
- Exclude test files and `.env.example`.

Every match is CRITICAL.

### Check K — print in production (INFO)

Grep: `^\s*print\s*\(` (top-level or function-body).

INFO level. Suggest `logging.getLogger(__name__)`.

## Report format

```
## python-security report

Scope: <n .py files>
Framework: <framework>
Sanitize fn: <name or "none">
Auth mw:     <name or "none">

### Findings
[CHECK <letter>] [SEVERITY] <title>
  file: <path>:<line>
  why:  <one-line>
  fix:  <concrete suggestion>

### Summary
  critical: <n>
  high:     <n>
  medium:   <n>
  info:     <n>
```

If zero findings, say so.
