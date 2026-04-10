# Rule: smoke test rules

Lazy-loaded. Read this file when you are about to add a handler, change an existing handler, or verify a fix.

## The rule

A smoke test exercises the shape of the handler, not its integration. It runs in the project's own runtime with no database connection and no network. Its job is to confirm that:

1. The handler accepts a happy-path payload and returns the expected shape.
2. The handler rejects an edge-case payload gracefully.
3. The handler rejects a malicious payload without crashing or leaking.
4. The handler rejects a missing-field payload with the correct error code.
5. The response shape matches what the documented consumer expects.

If all five pass, the handler is not proven correct, but it is proven not obviously broken.

## Where fixtures live

- Template: `.claude/templates/fixture.sh.tmpl`
- Generated per endpoint: `.claude/fixtures/<endpoint-name>.sh`
- Runner: `.claude/scripts/smoke.sh`

A fixture is a single shell script that uses the project's own runtime to load the handler and call it. Examples:

- PHP: `php -r '...'`
- JavaScript: `node -e '...'`
- Python: `python3 -c '...'`

No framework bootstrap. No DB. No HTTP server. Just the handler function, called directly with a constructed payload.

## The five required tests

Each fixture contains exactly these five tests, in this order.

### 1. Happy path

A payload that represents the most common, completely valid input. The handler must return a success shape.

### 2. Edge case

A payload that is syntactically valid but at the boundary: empty arrays, zero amounts, minimum-length strings, timezone boundaries, leap-day dates. The handler must return a sane result or a documented error, not a crash.

### 3. Malicious input

A payload that carries known attack patterns: SQL fragments, HTML tags, shell metacharacters, path traversal, long strings. The handler must either sanitize the value using the project's own cleaner, or reject the request with a 400-style error. It must not crash and it must not echo the raw value back.

### 4. Missing fields

A payload missing one required field at a time. The handler must return a clear error pointing at the missing field. No 500-class errors for missing input.

### 5. Response shape

A payload that should succeed, with a consumer assertion. After the handler returns, confirm that every key the consumer expects is present and of the correct type. This catches refactors that accidentally drop a field.

## What a fixture is not

- Not an integration test against the real database.
- Not an HTTP end-to-end test.
- Not a unit test for every private helper.
- Not a performance test.
- Not a replacement for a real test suite if the project already has one.

Fixtures are a fast floor. They tell the auditor that the handler still loads, still handles the five cases, and still returns its documented shape.

## When to add a fixture

- A handler is new and there is no existing test for it.
- A handler was changed and there is no existing test covering the change.
- A handler was reported as broken in production and the bug class is not yet covered.

## When NOT to add a fixture

- The project already has a real test suite that covers the same handler. Do not duplicate.
- The handler has no user input and no response shape worth checking.
- The handler is generated code.

## Running fixtures

The `smoke-runner` agent executes `.claude/scripts/smoke.sh`, which iterates over every file in `.claude/fixtures/*.sh`, runs it, and reports pass/fail counts. The runner is called automatically by `/check` when the audited change touches a handler.

If the runner reports that a fixture failed, the main session must read the fixture, read the handler, and reason about whether the handler is wrong or the fixture is out of date. Do not blindly "fix" the fixture to make it pass.
