# Rule: input security

Lazy-loaded. Read this file when code touches user input, external payloads, or any boundary between untrusted and trusted data.

## The rule

Every piece of data that enters the system from outside is untrusted. It must be validated for shape, sanitized for its next destination, and escaped at the output boundary. The correct function names for your project are in `.claude/state/project-map.json` — use those names verbatim. If the map does not exist yet, fall back to the universal checks below.

## Sources of untrusted input

- HTTP request body, query string, headers, cookies, URL parameters.
- Uploaded files: filename, extension, content type, content bytes.
- Message queue payloads.
- External API responses (yes, they are untrusted).
- Database rows written by an earlier untrusted source.
- Environment variables read from outside the deployment.

Anything the user, another service, or yesterday-you could have influenced.

## The three layers

Every untrusted value must pass through three distinct layers before it reaches sensitive sinks.

### 1. Validate (shape check)

Before any logic touches the value, confirm that it is the expected shape. Reject early with a 400-style error.

- Required fields present.
- Types match (string, integer, email, UUID, enum member).
- Lengths within bounds.
- Arrays within expected size.
- No unexpected keys on objects, unless explicitly allowed.

### 2. Sanitize (content clean)

Strip or escape content that is dangerous for the specific storage or processing step that follows.

- Trim whitespace.
- Remove or encode HTML tags for text that will be rendered.
- Reject or encode shell metacharacters if the value reaches a subprocess.
- Reject or encode path separators if the value reaches a filesystem operation.
- Normalize Unicode to a single form.

Use the project's named sanitize function from the fingerprint/project-map. Do not invent a new one.

### 3. Escape (output encode)

At the output boundary, encode the value for its destination format.

- SQL → parameterized queries, never string interpolation.
- HTML → HTML entity escape, or a templating engine with auto-escape on.
- Shell → a library that quotes for shell, or avoid shell entirely and pass argv.
- JSON → a JSON serializer, not string concatenation.
- Log lines → escape newlines and control characters to prevent log injection.

## The eight universal checks

When `project-map.json` is missing, apply these rules regardless of stack.

1. **Raw input.** Any direct read of a request parameter that reaches logic, persistence, or output without sanitization is a finding.
2. **SQL injection.** String concatenation or interpolation in any query is a finding, even if the variable "looks safe".
3. **Auth bypass.** Any handler that mutates data without first confirming an authenticated caller is a finding.
4. **XSS.** Any value reaching an HTML context without escape is a finding. This includes `innerHTML`, `v-html`, `dangerouslySetInnerHTML`, and template interpolation without an escape filter.
5. **File upload.** Missing extension whitelist, missing content-type check, or use of the client-supplied filename in a filesystem path is a finding.
6. **Hardcoded credentials.** Any secret literal in source is a finding. Move to environment variables and document the key.
7. **Error information leak.** Any response that returns the exception class, stack trace, SQL text, or internal file path is a finding.
8. **CSRF.** Any state-changing endpoint reachable via a cookie-authenticated browser session without a CSRF token is a finding.

## What to do when you find a violation

1. Report the finding with severity (CRITICAL, HIGH, MEDIUM) and the exact file and line.
2. Do not modify the file. The auditor agents never edit — the main session does.
3. Suggest the concrete fix using the project's own helpers. If the project map names `cleanInput()`, say `cleanInput()`, not a generic term.
4. If three or more files share the same violation, recommend a batch fix via `batch-editor`.
