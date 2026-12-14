# Tasks

## 1. Reproduce WebKit failure and implement synchronous teardown / root-cause fix

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 1.1 Blocking reproduction: stress-run and instrument `clicking Reconnecting` (`tests/launch-browser/launch.spec.cjs:2051`) on WebKit to identify which phase (server stop, redemption `location.reload()`, or browser `page.reload()`) triggers `"Fetch API cannot load .../session due to access control checks."` and record the reproduction evidence in issue #226 before applying the transport/lifecycle fix.
- [ ] 1.2 Add synchronous abort ownership for in-flight `GET /session` requests on `connection.dispose()` and invoke `connection.dispose()` before `location.reload()` on successful `POST /session/redeem` (`apps/web/connection/connection.mbt`, `apps/web/browser/dom.mbt`, `apps/web/app.mbt`). Apply any additional verified root-cause fix revealed by Task 1.1 without adding bfcache-inhibiting listeners or breaking absolute-URL `204`/`403`/unavailable classification.
- [ ] 1.3 Add blocking regression unit tests in `apps/web/connection/connection_wbtest.mbt` that: (a) hold a real pending session-fetch signal, trigger `dispose()` at the redemption/reload boundary, and assert `signal.aborted === true` synchronously before returning with no retries or `Stopped` notification (demonstrating failure before the fix and pass after), and (b) verify `204` -> `Valid`, `403` -> `Invalid`, and unavailable server -> `NoAnswer` with bearer header preserved. Regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and verify with `mise exec -- moon test apps/web/connection --target js` and `mise run validate:web-bundle`.

## 2. Stress-verify WebKit and cross-engine browser tests

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 2.1 Run `clicking Reconnecting` (`launch.spec.cjs:2051`), server restart detection (`launch.spec.cjs:642`), and the `discarding a page` lifecycle test (`launch.spec.cjs:5438`) repeatedly (at least 20 consecutive runs of `clicking Reconnecting`) on WebKit without relaxing `expect(errors).toEqual([])` (plus a real bfcache navigation check if any lifecycle listener changed), and run `mise run test:browser` across Chromium, WebKit, and Firefox.

## Workflow follow-up

- Follow AGENTS.md for code review, squash wave gate, Strict gate, archive wave, and final pull request.
