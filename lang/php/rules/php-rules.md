# PHP rules

Lazy-loaded. Read this when the change touches PHP files and the fingerprint's `primary_language` is `php`.

Every rule below defers to the project's own helpers when `.claude/state/project-map.json` names them. The rule language gives you the pattern; the map gives you the exact symbols.

## 1. Raw superglobals

`$_POST`, `$_GET`, `$_REQUEST`, `$_COOKIE`, `$_FILES`, and `file_get_contents('php://input')` all return untrusted data. They must not reach logic, persistence, or output without passing through the project's sanitize function.

- If `sanitize_function` is set in the project-map, every read must be wrapped in it.
- If not set, flag any direct use as MEDIUM and recommend that the user define a central cleaner.

## 2. PDO prepared statements

PDO is the preferred DB API. A safe PDO call has two distinct steps: `prepare()` with `?` or named placeholders, then `execute()` with an array of values.

- Flag any `->query(` or `->exec(` call that interpolates a variable into the SQL string.
- Flag any `->prepare(` followed by concatenation instead of placeholders.
- Bind parameters explicitly when types matter (`bindValue(..., PDO::PARAM_INT)`).

## 3. mysqli deprecation

`mysqli_*` functions are legacy. New code should use PDO.

- Flag `mysqli_query` with interpolated SQL as HIGH.
- Flag any `mysqli_*` in new files as `INFO: consider PDO`.
- Never flag `mysqli_*` that was already in the project before the current edit — that is refactor territory, not a security finding.

## 4. include / require path safety

- Every `include` or `require` must use `__DIR__` or an absolute path. Relative paths break when the entry script changes location.
- Never pass user input to `include` or `require` — this is remote/local file inclusion.
- Flag any `include $_GET['...']`, `include $_POST['...']`, or similar as CRITICAL.

## 5. File upload safety

- Verify the extension against a hard-coded whitelist (`in_array(..., ['jpg','png','pdf'])`).
- Verify the content type using `finfo_file` or `mime_content_type`, not the client-supplied `$_FILES['...']['type']`.
- Never use the client-supplied `$_FILES['...']['name']` in a filesystem path. Generate a safe name (hash, UUID, slug).
- Store uploads outside the public webroot whenever possible.

## 6. Session handling

- `session_start()` must be called before any output.
- Call `session_regenerate_id(true)` after login to prevent session fixation.
- Session cookie options should set `HttpOnly` and `Secure` (and `SameSite` where supported).

## 7. Error display in production

- `display_errors = Off` in php.ini / .htaccess for production deploys.
- Never `echo $e->getMessage()` in a response — error messages often include SQL fragments or internal paths.
- Log errors via `error_log` or a framework logger; return a generic message to the client.

## 8. Deserialization

`unserialize()` with user-controlled input is a remote code execution vector in older PHP. Prefer `json_decode`. If `unserialize` is needed, pass `['allowed_classes' => [...]]` explicitly.

## 9. Type juggling and loose comparisons

`==` compares across types in PHP. `"1abc" == 1` is `true`. Tokens, IDs, and hashes must be compared with `===`.

- `hash_equals()` for comparing tokens in constant time.
- `password_verify()` for password comparisons — never `$submitted == $stored_hash`.

## 10. htmlspecialchars at the output boundary

Any string rendered into HTML must go through `htmlspecialchars($value, ENT_QUOTES, 'UTF-8')` unless the framework's templating engine auto-escapes.

- Blade, Twig, and Smarty have auto-escape on by default — confirm it is not disabled per-file.
- Raw `echo $var;` inside an HTML context is a finding.
