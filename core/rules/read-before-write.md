# Rule: read before write

Lazy-loaded. Read this file when you are about to modify code you did not open first.

## The rule

Never edit a file, reference a function, or call an API you have not read in this session. Hallucinated function names, outdated signatures, and removed modules are the single largest source of broken AI-generated patches.

## When to apply

Apply this rule whenever you plan to:
- Call a function by name that you have not seen defined in this session.
- Modify a file that you have not opened in this session.
- Assume that a file, directory, or module exists based on convention alone.
- Rename or delete a symbol that may have callers.
- Reuse an import path from memory.

## Required steps

1. **Open the file.** Use Read. Do not guess its contents from the filename.
2. **Find the symbol.** Grep for the function, class, or constant you intend to touch. Confirm its signature in the source before writing the call site.
3. **Find the callers.** Grep for every reference before renaming or deleting. One orphaned caller is enough to break production.
4. **Verify the import path.** If you are importing from a neighbor file, confirm the relative path by listing the directory. Do not assume `./utils` exists because the file on your screen uses `./helpers`.
5. **Check the fingerprint.** Read `.claude/state/fingerprint.json` to confirm the project's framework, auth middleware, and DB access pattern match your assumptions. Conventions from a different project are not valid here.
6. **Check the project map.** If `.claude/state/project-map.json` exists, it names the exact sanitization function, auth guard, and DB pattern this project expects. Use those names verbatim — do not substitute a generic equivalent.

## Anti-patterns

- Writing `db.query(...)` when the project uses `db.prepare(...).execute(...)`.
- Calling `sanitize()` when the project's actual helper is named `cleanInput()`.
- Assuming every route is protected by `authMiddleware` when half of them use a different guard.
- Importing from `./lib/foo` because a sibling module does, without confirming `./lib/foo` exists.
- Invoking a framework method by the name you remember from a different version.

## What breaks if you skip this

- The patch compiles but throws at runtime because the function does not exist.
- The scanner flags a "new vulnerability" that was already handled by an upstream middleware you did not know about.
- A rename misses one caller, which silently fails until a QA ticket two weeks later.
- A generic fix replaces the project's custom helper and loses edge-case handling.

## Hard-stop questions

Before any edit, ask yourself:
- Did I read this file in this session, or am I writing from memory?
- Did I confirm the function signature by opening the source?
- Did I grep for callers?
- Did I check the fingerprint and project map for conventions?

If any answer is no, stop and do the reading first.
