# Proposal

## Why

During PR #224 (workflow run `49350527336`, job `151871751421`), the WebKit browser test `clicking Reconnecting` (`tests/launch-browser/launch.spec.cjs:2051`) failed on the strict `pageerror` check with `"Fetch API cannot load http: /127.0.0.1:43909/session due to access control checks."` Because `test-browser` gates browser-affecting PRs and every release candidate across all three engines, an intermittent WebKit `GET /session` error during reconnect or reload causes costly CI retries and undermines trust in browser checks.

## What Changes

- Ensure programmatic reload after access-code/token redemption (`apps/web/browser/dom.mbt`, `apps/web/app.mbt`) disposes the active connection before calling `location.reload()`, so no reconnect loop or `/session` check races with navigation.
- Eliminate the WebKit `GET /session` `pageerror` during server stop/restart reconnects and page reloads in `apps/web/connection/` and `apps/web/browser/` while preserving back/forward cache (`pagehide` with `persisted: true`) behavior and keeping the strict `pageerror` assertion (`expect(errors).toEqual([])`) in `tests/launch-browser/launch.spec.cjs`.
- Regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and add regression coverage (unit tests in `apps/web/connection/` and repeated WebKit browser verification of `clicking Reconnecting`).

### Out of Scope

- Filtering, suppressing, or relaxing the `pageerror` assertion in `tests/launch-browser/launch.spec.cjs`.
- Changing the server's `/session` or `/session/redeem` HTTP authentication or cookie rules.
- Altering Playwright worker counts or introducing test-level retries in `tests/launch-browser/playwright.config.cjs`.

## Capabilities

### New Capabilities

_(None.)_

### Modified Capabilities

- `app/ui`: Require clean connection teardown before programmatic reload after token redemption and error-free session checks across reconnect and page reload in WebKit without breaking back/forward cache restoration.

## Tracking

- Campaign tracking issue: [#226](https://github.com/moonrockz/mission-control/issues/226)
- Observed incident: workflow run `49350527336` (job `151871751421`) on PR #224

## Impact

- **Published modules affected:** `pkgs/server` (via regenerated embedded UI bundle `pkgs/server/ui/bundle.mbt`).
- **Files affected:** `apps/web/connection/connection.mbt`, `apps/web/connection/connection_wbtest.mbt`, `apps/web/browser/dom.mbt`, `apps/web/app.mbt`, `apps/web/main.mbt`, `pkgs/server/ui/bundle.mbt`, `tests/launch-browser/launch.spec.cjs`.
