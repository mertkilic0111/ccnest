# Python rules

Lazy-loaded. Read this when the change touches `.py` files and `primary_language` is `python`.

Defer to `.claude/state/project-map.json` for project-specific helper names whenever possible.

## 1. SQL injection

Python's string formatting APIs are the most common path to SQL injection:

- `cursor.execute("SELECT ... WHERE id = %s" % user_id)` — flag.
- `cursor.execute(f"SELECT ... WHERE id = {user_id}")` — flag.
- `cursor.execute("SELECT ... WHERE id = " + user_id)` — flag.

Safe form: `cursor.execute("SELECT ... WHERE id = %s", (user_id,))` — two arguments, the second is a tuple.

Django ORM: `.raw()` and `.extra()` with interpolated arguments are the usual culprits. SQLAlchemy: `text()` wrapping an f-string drops out of the ORM's parameter safety net.

## 2. pickle on untrusted input

`pickle.loads()`, `pickle.load()`, `marshal.loads()`, and `shelve` can execute arbitrary code when fed data from outside the trust boundary. Use `json`, `msgpack`, or a schema validator (pydantic) instead.

Django `django.core.signing` uses pickle internally for some use cases — check the documentation before sharing signed data across a trust boundary.

## 3. eval and exec

`eval`, `exec`, `compile` with user-controlled strings execute arbitrary Python. The same applies to `ast.literal_eval` when the user provides arbitrary expressions — `literal_eval` is safer for parsing data literals but still not a code sandbox.

## 4. Path traversal

`os.path.join(base, user_input)` does not prevent `../` traversal. Use `pathlib.Path` with `.resolve()` and explicit prefix verification, or reject paths containing `..`, null bytes, or absolute prefixes before joining.

Affected APIs:
- `open()`, `os.open()`, `Path.read_text()`, `Path.write_text()`
- `shutil.copy`, `shutil.rmtree`
- Flask: `send_from_directory` with a user-provided filename
- Django: `FileResponse` built from a query parameter

## 5. SSRF (Server-Side Request Forgery)

`requests.get(user_url)`, `urllib.request.urlopen(user_url)`, and `httpx.get(user_url)` will happily fetch `http://169.254.169.254/` (AWS metadata), `http://localhost/`, or `file:///etc/passwd`.

Validate the URL scheme, resolve the hostname, and reject private IP ranges before making the request. Better: maintain an allowlist of hosts the application may contact.

## 6. Command injection

`subprocess.run(cmd, shell=True)` with a command built from user input is command injection. Use `shell=False` (the default) and pass arguments as a list: `subprocess.run(["ls", "-la", user_dir])`.

`os.system`, `os.popen`, `commands.*` — all deprecated; flag if a new file introduces them.

## 7. Django specifics

- `ALLOWED_HOSTS` must be set explicitly in production. `['*']` is a finding.
- `DEBUG = True` in production is a CRITICAL finding — it exposes SQL, settings, and tracebacks.
- `CsrfViewMiddleware` must be in `MIDDLEWARE`. Removing it is a HIGH finding.
- `@csrf_exempt` on state-changing views is a HIGH finding unless there is an explicit justification comment.
- `SECRET_KEY` must not be committed. Check for it in settings files.
- `@login_required` must wrap every view that performs writes unless the view is explicitly public.

## 8. Flask specifics

- `app.config['SECRET_KEY']` must not be a hardcoded literal.
- `app.run(debug=True)` in production is CRITICAL.
- `flask-wtf`'s CSRF protection must be enabled on forms.
- `send_from_directory` with a user-supplied filename — see rule 4.

## 9. FastAPI specifics

- Use `Depends(...)` for auth injection. A handler without any auth `Depends` and without a global dependency is a finding if it is state-changing.
- Pydantic models validate input shape automatically — use them. A handler that reads from `Request` directly and skips a pydantic model forfeits the built-in safety.

## 10. Jinja2 autoescape

Jinja2 autoescape is OFF by default outside Flask. If the project uses Jinja2 standalone (for email templates or reports), confirm `autoescape=True` (or `select_autoescape(['html', 'xml'])`) on the Environment.

## 11. Hardcoded secrets

- `password = "..."`, `API_KEY = "..."`, `SECRET = "..."` — any literal longer than 8 characters outside a test file is a CRITICAL finding.
- Use `os.environ.get("FOO")` or a settings library.

## 12. print() in production code

INFO level: `print()` statements in non-test code leak data to stdout. Use a named logger (`logging.getLogger(__name__)`).
