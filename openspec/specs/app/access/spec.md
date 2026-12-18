# app/access Specification

## Purpose
Let only the user of the machine open and control Mission Control, because each program and each web page on the machine can reach a local port.

The CLI or the desktop app reads the secret of the server from a private file and asks the server for a link. The first request with that link makes a session, and each later request of the view uses the session.

A session has a cookie and a view key. A browser sends a cookie of `127.0.0.1` to each port of the machine, so another local server can read it. The browser keeps the view key for one origin, and an origin includes the port.

## Requirements

### Requirement: Server secret
WHEN the server starts, the server SHALL make a random secret with a minimum of 32 bytes and SHALL write it to a file in the instance folder. The server SHALL accept a control request only with that secret.

#### Scenario: Control request without the secret
- **WHEN** a program sends a stop request without the secret
- **THEN** the server refuses the request with the status 403 and continues

### Requirement: Link
WHEN the CLI or the desktop app asks for a link with the secret, the server SHALL give an address with a random token. The server SHALL accept the token for 10 minutes or until a browser of the instance signs out, whichever is first.

#### Scenario: Second browser in the time limit
- **WHEN** a user opens the same link in two browsers in 10 minutes
- **THEN** both browsers show the UI

#### Scenario: Old link
- **WHEN** a user opens a link 11 minutes after the server made it
- **THEN** the server gives no session and shows the page that says how to get a new link

#### Scenario: Link after a sign-out
- **WHEN** a user signs out of one browser and a person opens a link that the server made before the sign-out
- **THEN** the server gives no session and shows the page that says how to get a new link

### Requirement: Session
WHEN a view opens a valid link, the server SHALL give a session cookie with the attributes `HttpOnly` and `SameSite=Strict`, and SHALL send the view to an address without the token. The name of the cookie SHALL contain the instance name and the port. The session SHALL be valid until its browser signs out or the server ends.

#### Scenario: Token leaves the address bar
- **WHEN** a browser opens a valid link
- **THEN** the address of the page that it shows has no token

#### Scenario: Two instances in one browser
- **WHEN** one browser opens links of the instances `stable` and `nightly`
- **THEN** both sessions stay valid

### Requirement: View key
WHEN a view opens a valid link, the server SHALL also give the view a random key of its session, and the view SHALL keep the key in the storage of its origin. The server SHALL NOT put the key in a cookie or in an address that the browser shows.

#### Scenario: Reload
- **WHEN** a user reloads a page with a session
- **THEN** the view connects to the hub with the key that it kept

### Requirement: Hub access
IF a request for the hub or for the state of the session does not have the cookie and the view key of one session, THEN the server SHALL refuse it with the status 403.

#### Scenario: Another local server reads the cookie
- **WHEN** a program on another port of the machine gets the session cookie from the browser and sends it to the hub
- **THEN** the server refuses the request with the status 403

#### Scenario: Keys of two sessions
- **WHEN** a request for the hub has the cookie of one session and the view key of another session
- **THEN** the server refuses the request with the status 403

### Requirement: Requests without a session
IF a request for the UI has no valid session cookie, THEN the server SHALL refuse it with the status 403. WHERE the request is for a page, the server SHALL tell the user to run `mission-control web` and `mission-control token`, and SHALL include an inline form that submits an 8-digit access code or token to `POST /session/redeem`. WHERE the instance is not `stable`, the commands SHALL have `--instance` and the name.

#### Scenario: Address without a link
- **WHEN** a user opens `http://127.0.0.1:3090/` in a browser without a session
- **THEN** the page has the status 403, tells the user to run `mission-control web` and `mission-control token`, and shows an inline access-code recovery form

### Requirement: Requests from other sites
IF the `Host` of a request is not the address of the server, or the request has an `Origin` that is not the origin of the server, THEN the server SHALL refuse the request with the status 403.

#### Scenario: Web page of another site
- **WHEN** a page of `https://example.com` connects to the hub in a browser that has a session
- **THEN** the server refuses the connection with the status 403

#### Scenario: Name that points to the machine
- **WHEN** a request for `/` has the `Host` `attacker.example:3090`
- **THEN** the server refuses the request with the status 403

### Requirement: No project content from the server address
The server SHALL NOT give the content of a project file from its own origin, because a desktop window gives native rights to that origin.

#### Scenario: Path of a project file
- **WHEN** a view with a session requests the path of a file in a listed project
- **THEN** the server gives the status 404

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

### Requirement: Authorization at use

WHEN a user or a program starts a protected operation, the server SHALL resolve the Account and the Principal of the caller from the current session, classify the operation from the tool registry, and require an explicit Moon-Lander Allow decision before it executes the operation or delivers private results.

#### Scenario: Reply after a sign-out

- **WHEN** a user signs out while a private request of that browser waits for its reply
- **THEN** the server does not deliver the reply to that browser

#### Scenario: Unclassified or unreadable state fails closed

- **WHEN** the server cannot read the setup records at its start or after a failed save, or an operation has no registered classification
- **THEN** the server refuses the protected operation without disclosing private data while still allowing operator status and stop

### Requirement: Authority of a hosted agent

WHEN a hosted agent starts a tool call, the server SHALL require the explicit grant of that agent and SHALL NOT use the session of a user.

#### Scenario: Delegated agent keeps its own scope

- **WHEN** a hosted agent executes a tool call
- **THEN** the server evaluates the agent's explicit grant rather than borrowing the interactive user's session

### Requirement: Browser and desktop sign-out

WHEN a user confirms Sign out in a browser or desktop window, the server SHALL require both that window's session cookie and view key at `POST /session/end`, SHALL end that browser's session group, hub subscriptions, pending link reviews, and outstanding launch links, and SHALL leave other browsers, the CLI, and running agent sessions active.

#### Scenario: Sign out one browser while keeping other clients

- **WHEN** a user signs out of one browser window while a separate browser or CLI command is active
- **THEN** the signed-out browser clears its view key and drafts, shows the signed-out state, and cannot reconnect with its old cookie or earlier launch links, while the other browser and CLI continue working

#### Scenario: Cookie alone cannot sign out a browser

- **WHEN** a request to `POST /session/end` carries a browser session cookie without the matching view key
- **THEN** the server refuses the request with status 403 and keeps the session active

#### Scenario: Dialog dismisses with Escape in all browsers

- **WHEN** a keyboard user opens the Sign out confirmation dialog from the Account menu and presses Escape once
- **THEN** the dialog closes and focus returns to the Account item
