# Proposal

## Why

When a Mission Control server restarts or a browser session ends, the open browser tab loses its session and shows a disconnected state. Previously, reconnecting required running `mission-control web` to open a new browser tab, which discarded the user's current route and scroll position, or copying a long launch link. Users need a short-lived, single-use 8-digit access code that they can generate from the CLI and enter directly in the existing browser tab to restore a session in place.

## What Changes

- Add single-use 8-digit access codes (`XXXX-XXXX`, 5-minute lifetime, 5-failure lockout) to the server authentication core (`pkgs/server/core`).
- Add `POST /control/code` (authenticated with the server secret) to issue an access code and its remaining lifetime in seconds.
- Add `POST /session/redeem` (accepting `X-Mission-Control-Token` with no request body) to exchange either an 8-digit access code or a link `access_token` for a fresh session cookie and view key.
- Update the 403 no-session page to include an inline 8-digit access-code and token recovery form alongside the CLI command hint.
- Add `mission-control token [--instance <name>] [--no-copy] [--format text|json]` to the CLI to generate an 8-digit access code and copy it to the system clipboard by default.
- Add an in-app Reconnect dialog in the web UI (opened from the disconnected status bar or offline banner) with 8-digit code boxes, paste support, and a token/local-link mode that rejects non-loopback or userinfo-spoofed URLs.

### Out of Scope

- Changing the existing 10-minute link token flow (`POST /control/link` and `GET /?access_token=...`).
- Remote or cross-origin browser authentication (all access remains strictly loopback-only).
- Persisting sessions across server restarts.

## Capabilities

### New Capabilities

<!-- No new capability directories; this change extends existing access and launch contracts. -->

### Modified Capabilities

- `app/access`: Add requirements for 8-digit access code issuance (`POST /control/code`), session redemption (`POST /session/redeem`), single-use expiry and lockout rules, and inline code recovery on the no-session page.
- `cli/launch`: Add requirements for the `mission-control token` command, its `--no-copy` and `--format` behavior, and stdout/stderr separation.

## Tracking

Tracked on pull request #69 (`fix/live-workspace-views`).

## Impact

- Published modules affected:
  - `moonrockz/mission-control-server` (`pkgs/server/core`, `pkgs/server`)
  - `moonrockz/mission-control-cli` (`apps/cli/request`, `apps/cli/output`, `apps/cli/command`, `apps/cli`)
  - `moonrockz/mission-control-web` (`apps/web`)
- Test suites updated: `tests/cli-laws`, `tests/launch-laws`, `tests/launch-browser`.
