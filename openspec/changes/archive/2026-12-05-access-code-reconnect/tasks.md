# Tasks

## 1. Access-code domain core and server endpoints

- [x] 1.1 Add immutable `AccessCode` and `AccessCodes` types (32-byte unbiased generation, `XXXX-XXXX` parsing, debug redaction, single-use redemption, 5-minute TTL, and 5-failure lockout) in `pkgs/server/core` and verify with unit tests and QuickCheck laws in `tests/launch-laws/access_codes_wbtest.mbt`.
- [x] 1.2 Add `POST /control/code`, `POST /session/redeem` (header-only `X-Mission-Control-Token`, no request body), and the inline 403 no-session recovery form in `pkgs/server` and verify with server unit tests (`moon test pkgs/server`).

## 2. CLI token command

- [x] 2.1 Add `mission-control token [--instance <name>] [--no-copy] [--format text|json]` in `apps/cli/request`, `apps/cli/output`, and `apps/cli/command` with clipboard copy and typed `AccessCode` output records, and verify with CLI unit tests and `tests/cli-laws`.

## 3. Web UI reconnect dialog and E2E verification

- [x] 3.1 Add the pure `ReconnectDraft` state machine, strict loopback `LocalLaunchUrl::parse`, clickable disconnected status-bar trigger, floating 8-digit Reconnect dialog, and overlay dismissal on terminal connection transitions in `apps/web`, rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify with `apps/web/reconnect_wbtest.mbt`.
- [x] 3.2 Verify the end-to-end 8-digit access-code reconnect flow across Chromium, WebKit, and Firefox in `tests/launch-browser/launch.spec.cjs` (`mise run test:browser`).

## Workflow follow-up

- Archive the change with `openspec-archive-change` after PR #69 merges and main specs are synced.
