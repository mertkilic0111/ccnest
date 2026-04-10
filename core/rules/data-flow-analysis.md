# Rule: data flow analysis

Lazy-loaded. Read this file before modifying any entry point, handler, or shared helper that moves data between layers.

## The rule

For any change that touches user input, database access, or inter-module boundaries, trace the full data flow end to end before writing the patch. The main agent performs the walkthrough — do not delegate this to a subagent, because trace context is too large for subagent isolation.

## When to apply

- Editing an HTTP/RPC handler or route file.
- Changing a function that sanitizes, validates, parses, or normalizes input.
- Touching a database query, ORM call, or persistence helper.
- Modifying a response serializer or view layer.
- Refactoring a function that sits on the path between request and response.

## The walkthrough

Perform these steps in order. Write the result as a short trace in the session, not in a file.

1. **Entry.** Where does data enter? Is it a web request, a queue message, a CLI argument, a scheduled job? Name the exact entry function.
2. **Auth boundary.** Is there an auth guard before this function runs? Name it. If there is none, the change must justify why unauthenticated access is acceptable.
3. **Validation.** What validates the shape of the input? Is it a schema, a hand-written check, or nothing? Name the validator.
4. **Sanitization.** What cleans the input before it reaches storage or output? Name the exact function the project uses (from `project-map.json` if available).
5. **Business logic.** What does the handler actually do with the data? List the steps at a high level.
6. **Persistence.** How does the data reach storage? Is it a prepared query, an ORM call, or a raw interpolation? Name the pattern.
7. **Response.** What leaves the handler? Is the response escaped for its output context (HTML, JSON, shell)?
8. **Error path.** What happens on failure? Does the error expose stack traces, SQL, or internal paths?

## Output format

Summarize the trace as a short block, one line per step. Example:

```
entry:      handlers/orders.create
auth:       requireLogin() on line 12
validate:   validateOrderPayload() — checks id, amount, currency
sanitize:   cleanInput() — strips tags + trims
logic:      compute total → insert order row → enqueue fulfilment
persist:    db.prepare("INSERT INTO orders ...").execute() — parameterized
response:   json_encode — safe for JSON consumer
error:      catch → logs + returns generic 500
```

## Red flags

- A step is missing (no sanitization, no validation, no auth).
- A step exists but uses a non-project helper (generic `escape()` instead of the project's `cleanInput()`).
- Persistence uses string interpolation.
- Error path echoes exception messages.
- Response format does not match its consumer context (HTML output with only JSON escaping, etc.).

If any red flag appears, fix the flag before writing the feature.

## What breaks if you skip this

- A fix applied only at one layer while the same bug exists two layers up or down.
- Input that is sanitized for HTML but sent to a SQL query unescaped.
- Changes that accidentally move data across the auth boundary.
- Patches that pass the scanner because the scanner only sees one file at a time.
