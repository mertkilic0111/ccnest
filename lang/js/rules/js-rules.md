# JavaScript / TypeScript rules

Lazy-loaded. Read this when the change touches `.js`, `.jsx`, `.ts`, or `.tsx` files and `fingerprint.json` reports a JS-family primary language.

Defer to the project's named helpers from `.claude/state/project-map.json` wherever possible.

## 1. XSS: HTML sinks

The following APIs render raw HTML. Any user data reaching them must be escaped or passed through a known-safe library.

- `element.innerHTML = ...`
- `element.outerHTML = ...`
- `document.write(...)`
- React: `dangerouslySetInnerHTML={{ __html: ... }}`
- Vue: `v-html="..."`
- Angular: `[innerHTML]="..."` without `DomSanitizer`
- Svelte: `{@html ...}`

Escape with the project's named escape function (from project-map) or `DOMPurify.sanitize` if the project includes DOMPurify.

## 2. Prototype pollution

`Object.assign({}, userInput)` and `Object.assign(target, ...sources)` with arbitrary input can overwrite `__proto__`, `constructor`, or `prototype`. Lodash `merge` and `set` historically had the same class of bug — confirm the version is patched.

Prefer `structuredClone`, a schema validator (zod, joi, yup), or explicit field copying.

## 3. Path traversal

Any `fs` call that accepts a path computed from user input must `path.resolve()` the value against a fixed base directory and verify the result starts with that base.

- `fs.readFile`, `fs.writeFile`, `fs.createReadStream`, `fs.unlink`, `fs.rename`
- Next.js: `getServerSideProps` reading files by a query param
- Express: `res.sendFile(userProvidedPath)` without resolution

## 4. eval and dynamic Function

`eval(...)`, `new Function(...)`, and `setTimeout(stringArg, ...)` all execute arbitrary JavaScript. Never feed them user data. Never use them in production code unless there is a compelling sandboxed reason and an explicit review comment above the call.

## 5. Dependency risk

- Run `npm audit` or `pnpm audit` periodically. ccnest does not run it for you in v0.1, but the scanner should suggest it when the changed file is `package.json`.
- New top-level dependencies added in a PR should be reviewed for maintainer reputation, weekly downloads, and last-publish date.
- Pin lockfile entries — do not ship `package-lock.json` with a floating range in transitive deps.

## 6. Secrets in client bundles

Anything imported by code that runs in the browser ends up in the bundle. `process.env.FOO` is statically replaced by webpack/Next at build time.

- Next.js: only `NEXT_PUBLIC_*` env vars are safe on the client.
- Vite: only `VITE_*` prefix is exposed.
- Any other env var referenced inside `pages/`, `app/`, `src/`, or any client-side module is a leak.

## 7. CORS

- `Access-Control-Allow-Origin: *` on a credentialed endpoint is a finding. Either drop credentials or pin the origin.
- `Access-Control-Allow-Credentials: true` with a wildcard origin is silently ignored by browsers — fix the intent, not the symptom.
- Use a library (`cors` package) over hand-rolled headers whenever possible.

## 8. React / Next.js specifics

- `dangerouslySetInnerHTML` — already covered in rule 1.
- `useEffect` missing cleanup when subscribing to events or setting intervals → memory leak and in rare cases stale closure security bugs.
- Next.js API routes: auth must be explicit. There is no default middleware. The `auth_middleware` value from project-map names the project's chosen guard; use it verbatim.
- `getServerSideProps` with user-input query → still server-side, subject to all the same rules as an API route.

## 9. Express / Fastify specifics

- Register middleware in the right order: `cors`, `helmet`, `cookieParser`, `session`, auth, router.
- Rate limit on auth endpoints: `express-rate-limit` or equivalent.
- Never return `err` objects directly from `res.send`/`res.json`. Log server-side, return a generic message client-side.
- CSRF protection on state-changing endpoints that use cookie auth.

## 10. console.log in production code

Not a security issue, but a finding worth reporting at INFO level:
- `console.log` left in handlers leaks data to wherever logs are collected.
- `console.error` with full exception objects has the same risk.
- TODOs and FIXMEs are INFO-level — surface them in the scanner report so the user can prioritize.
