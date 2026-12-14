# Spec Delta

## ADDED Requirements

### Requirement: Clean teardown during reconnect and reload
WHEN the web UI reloads the page after redeeming an access code or token, or when the browser discards a page whose connection is active or reconnecting, the web UI SHALL stop reconnect retries and synchronously abort any in-flight `GET /session` check before navigation proceeds so that WebKit raises no `pageerror`, WHILE preserving server-restart detection and back/forward cache restoration.

#### Scenario: Reconnect via access code and reload in WebKit
- **WHEN** a connected tab in WebKit loses the server, opens the reconnect dialog, restarts the server on the same port, submits a valid 8-digit access code, and later clears cookies/storage and reloads the page
- **THEN** the tab reconnects on the current route, reaches the no-session recovery page after reload, and records zero `pageerror` events

#### Scenario: Programmatic reload aborts in-flight session check before navigation
- **WHEN** `POST /session/redeem` succeeds with a new view key while a `GET /session` request is in flight
- **THEN** the web UI synchronously aborts the pending `GET /session` request and stops the reconnect loop before calling `location.reload()` without emitting a `Stopped` state to the view

#### Scenario: Server restart detection remains functional
- **WHEN** an idle connected tab loses the server and the server restarts on the same port
- **THEN** the `GET /session` check sends the full origin URL with bearer key and cookie, classifies HTTP `403` as `Invalid`, and transitions the view to `Restarted`

#### Scenario: Back/forward cache lifecycle handling remains preserved
- **WHEN** the browser dispatches `pagehide` with `persisted: true` followed by `pageshow` with `persisted: true` (and no bfcache-inhibiting lifecycle listeners are added)
- **THEN** the page keeps its connection alive and continues receiving live server updates
