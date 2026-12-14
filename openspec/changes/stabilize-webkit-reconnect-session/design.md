# Design

## Context

In `apps/web/connection/connection.mbt`, when the SignalR hub connection closes after less than 5 seconds (`OpenTime::Short`) or a connect attempt fails, `Connection::over` calls `session()` (`check_session("\{origin}/session", key)`), which performs `@http.get` (`fetch(url, { headers: { Authorization: "Bearer ..." }, signal })`). Commit `f868f5c4` (#202) added `on_page_discard(connection.dispose)` listening to `pagehide` (`!event.persisted`).

However, two facts shape the fix:
1. `redeem_token_js` (`apps/web/browser/dom.mbt:221-248`) calls `location.reload()` immediately on `POST /session/redeem` success without disposing the active `Connection` first.
2. Even when `connection.dispose()` is called today, it only signals `end.signal()` and wakes the async runtime—deferred coroutine cancellation means an in-flight `GET /session` `AbortController` is **not** yet aborted when `dispose()` returns (verified via in-memory probe against `pkgs/server/ui/bundle.mbt`: `aborted=false` at the reload boundary and on the next microtask).
3. The original CI failure log from run `49350527336` (job `151871751421`) collects `pageerror` across the whole `clicking Reconnecting` scenario (`tests/launch-browser/launch.spec.cjs:193-199, 2051-2101`), so Task 1.1 must first reproduce and isolate which exact phase (server stop, redemption reload, or browser `page.reload()`) emits `"Fetch API cannot load http://127.0.0.1:<port>/session due to access control checks."` in WebKit.

## Goals / Non-Goals

**Goals:**
- Synchronously abort any in-flight `GET /session` request and terminate the reconnect loop when `dispose()` runs, and invoke `dispose()` before `location.reload()` on successful token redemption.
- Isolate and eliminate the exact WebKit `GET /session` `pageerror` trigger across server stop/restart, redemption reload, and browser reload without relaxing `expect(errors).toEqual([])`.
- Preserve `204`/`403`/error session-check semantics (server restart detection at `launch.spec.cjs:642`) and back/forward cache eligibility (no `beforeunload` or other bfcache-inhibiting lifecycle listeners).

**Non-Goals:**
- Silencing or filtering `pageerror` in tests or adding Playwright retries.
- Passing a relative URL to `@http.get` (its URL parser requires `://` and silently returns `NoAnswer`, breaking restart detection).
- Changing server `/session` or `/session/redeem` authentication rules.

## Decisions

### WEB-1. Synchronous session-request abort on `dispose()` before programmatic reload

- Give `Connection` / `check_session` explicit synchronous abort ownership (an explicit `AbortController` or synchronous cancellation hook tracked while a `/session` check is in flight) so calling `connection.dispose()` **synchronously** sets `signal.aborted === true` on any active `/session` fetch before `dispose()` returns, while remaining silent (no `Stopped` state reported) and idempotent.
- Pass `connection.dispose` into the token-redemption command (`apps/web/app.mbt` -> `apps/web/browser/dom.mbt`) so that once `POST /session/redeem` returns a valid view key and saves it to `localStorage`, the UI invokes `dispose()` synchronously before calling `location.reload()`.

### WEB-2. Isolate and fix the verified WebKit `GET /session` `pageerror` trigger

- **Blocking reproduction first (Task 1.1):** Instrument a temporary local probe on Playwright WebKit to distinguish whether the WebKit `"due to access control checks"` `pageerror` fires during:
  1. Server stop (`ECONNREFUSED` on `GET /session`),
  2. Redemption `location.reload()` while `GET /session` is in flight, or
  3. Browser `page.reload()` (`launch.spec.cjs:2094`, where WebKit closes the WebSocket and `open_time < 5s` launches `GET /session` during teardown).
- **Transport invariants:** Always keep the full origin URL (`"\{origin}/session"`), `Authorization: Bearer <key>`, same-origin cookie transmission, `session_check_limit` timeout, and `204` (`Valid`) / `403` (`Invalid`) / other (`NoAnswer`) classification. Never pass a relative URL to `@http.get`. If WebKit reproduction proves a browser-specific `fetch` behavior (such as how `fetch` vs abort handling behaves in WebKit), preserve every one of those transport invariants and add transport-level tests for `204`, `403`, and unavailable-server outcomes.
- **Back/forward cache preservation:** Do **not** register `beforeunload` or other bfcache-inhibiting listeners. Keep the existing synthetic lifecycle test at `tests/launch-browser/launch.spec.cjs:5438-5464`, and if any lifecycle listener is changed, add a real navigate-away-and-back check verifying `pageshow.persisted === true` on an engine where baseline bfcache succeeds.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Calling `dispose()` without synchronous fetch abort still races with `location.reload()` | Track the active session-check `AbortController` directly so `dispose()` aborts it synchronously; prove it with a blocking unit test holding a pending fetch signal. |
| Changing session-check transport could break `403` server-restart detection | Retain `launch.spec.cjs:642` (restart detection) and add unit tests asserting `204` -> `Valid`, `403` -> `Invalid`, and network failure -> `NoAnswer`. |
| Windows WebKit vs Linux WebKit behavioral differences | Reproduce and stress-run (20+ runs) on local WebKit first, and verify on Linux Ubuntu WebKit in CI `test-browser` on the final PR. |
| Changing `apps/web/` invalidates `pkgs/server/ui/bundle.mbt` | Regenerate via `mise run web:bundle` and verify with `mise run validate:web-bundle`. |
