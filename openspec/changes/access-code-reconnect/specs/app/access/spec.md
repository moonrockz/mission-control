## ADDED Requirements

### Requirement: Access code
WHEN the CLI asks `POST /control/code` with the server secret, the server SHALL make a random 8-digit access code formatted as `XXXX-XXXX` and SHALL return the code and its 300-second lifetime. The server SHALL accept the code one time within 5 minutes and SHALL NOT reveal the code in debug output or JSON error messages.

#### Scenario: Issue an access code
- **WHEN** a program sends `POST /control/code` with the server secret
- **THEN** the server returns status 200 with an 8-digit `XXXX-XXXX` code and `expires_in_seconds` equal to 300

#### Scenario: Control code request without the secret
- **WHEN** a program sends `POST /control/code` without the server secret
- **THEN** the server refuses the request with status 403 and issues no code

#### Scenario: Single-use redemption
- **WHEN** a client redeems a valid 8-digit access code and then submits the same code a second time
- **THEN** the first redemption creates a session and the second redemption fails with status 403

#### Scenario: Expired access code
- **WHEN** a client submits an 8-digit access code more than 5 minutes after the server made it
- **THEN** the server refuses the request with status 403 and creates no session

### Requirement: Access code lockout
IF five consecutive failed access-code redemptions occur, THEN the server SHALL invalidate all active access codes and SHALL refuse the fifth attempt with status 403 and a lockout message that names `mission-control token`.

#### Scenario: Five wrong codes invalidate pending codes
- **WHEN** a client submits five wrong 8-digit access codes in a row while a valid code is pending
- **THEN** the server refuses the fifth attempt with status 403, invalidates the pending valid code, and refuses a subsequent attempt with that code

### Requirement: Session redemption endpoint
WHEN a browser sends `POST /session/redeem` with no request body and a valid access code or link token in the `X-Mission-Control-Token` header from the server origin, the server SHALL create a session, SHALL set the `HttpOnly` and `SameSite=Strict` session cookie, and SHALL return the view key in JSON. IF the request includes a body, THEN the server SHALL refuse it with status 413. IF the header is missing or empty, THEN the server SHALL refuse it with status 400.

#### Scenario: Redeem an 8-digit code in place
- **WHEN** a browser sends `POST /session/redeem` with `X-Mission-Control-Token` set to a valid `XXXX-XXXX` code or compact 8-digit code
- **THEN** the server returns status 200 with a fresh `Set-Cookie` header and JSON containing the view key

#### Scenario: Redeem a link token in place
- **WHEN** a browser sends `POST /session/redeem` with `X-Mission-Control-Token` set to an active link token
- **THEN** the server returns status 200 with a fresh `Set-Cookie` header and JSON containing the view key

#### Scenario: Reject a redemption request with a body
- **WHEN** a client sends `POST /session/redeem` with a non-empty request body
- **THEN** the server refuses the request with status 413 and creates no session

### Requirement: Browser reconnect dialog
WHEN the web UI loses its session or shows a disconnected state, the web UI SHALL let the user open a reconnect dialog to submit an 8-digit access code, a raw token, or a local loopback launch URL without losing the current route. IF the user submits a URL whose host is not `127.0.0.1` or `localhost`, whose scheme is not `http`, that has userinfo, or that omits a valid port, THEN the web UI SHALL NOT navigate to that URL.

#### Scenario: Reconnect in place with an 8-digit code
- **WHEN** a disconnected browser tab opens the reconnect dialog and submits a valid 8-digit access code
- **THEN** the web UI redeems the code via `POST /session/redeem`, stores the returned view key, and reconnects on the current route

#### Scenario: Reject userinfo phishing launch URL
- **WHEN** a user enters `http://127.0.0.1:3090@evil.example/?access_token=abc` in the reconnect dialog
- **THEN** the web UI rejects the URL as a local navigation target and stays on the current origin

## MODIFIED Requirements

### Requirement: Requests without a session
IF a request for the UI has no valid session cookie, THEN the server SHALL refuse it with the status 403. WHERE the request is for a page, the server SHALL tell the user to run `mission-control web` and `mission-control token`, and SHALL include an inline form that submits an 8-digit access code or token to `POST /session/redeem`. WHERE the instance is not `stable`, the commands SHALL have `--instance` and the name.

#### Scenario: Address without a link
- **WHEN** a user opens `http://127.0.0.1:3090/` in a browser without a session
- **THEN** the page has the status 403, tells the user to run `mission-control web` and `mission-control token`, and shows an inline access-code recovery form
