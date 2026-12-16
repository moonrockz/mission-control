# Spec Delta

## MODIFIED Requirements

### Requirement: Session
WHEN a view opens a valid link, the server SHALL give a session cookie with the attributes `HttpOnly` and `SameSite=Strict`, and SHALL send the view to an address without the token. The name of the cookie SHALL contain the instance name and the port. The connection session SHALL end on restart or earlier invalidation. Where explicit sign-in is required, the session alone SHALL admit only the sign-in and enrollment surface.

#### Scenario: Token leaves the address bar
- **WHEN** a browser opens a valid link
- **THEN** the address of the page that it shows has no token

#### Scenario: Two instances in one browser
- **WHEN** one browser opens links of the instances `stable` and `nightly`
- **THEN** both sessions stay valid

#### Scenario: Access code on a shared instance

- **WHEN** a visitor redeems a valid code or opens a valid link on a shared instance
- **THEN** the visitor can start authentication but receives no project, profile, greeting data or Account authority

### Requirement: Requests without a session
IF the UI lacks a valid session cookie, THEN the server SHALL return 403. WHERE automatic personal access applies, the page SHALL name `mission-control web` and `mission-control token`, and include a form to submit an 8-digit access code or token to `POST /session/redeem`. WHERE the instance is not `stable`, the commands SHALL have `--instance` and the name. WHERE sign-in is required, the server SHALL give only launcher instructions.

#### Scenario: Address without a link
- **WHEN** a personal user opens `http://127.0.0.1:3090/` in a browser without a session
- **THEN** the page has the status 403, tells the user to run `mission-control web` and `mission-control token`, and shows an inline access-code recovery form

### Requirement: Browser reconnect dialog

WHEN automatic personal access disconnects, the UI SHALL offer reconnect by 8-digit code, raw token or loopback launch URL while keeping the route. It SHALL reject URLs outside HTTP on `127.0.0.1` or `localhost` with a valid port and no userinfo. WHERE sign-in is required, the UI SHALL require a verified channel and current authentication before restoring any authorized route.

#### Scenario: Reconnect in place with an 8-digit code
- **WHEN** a disconnected automatic personal tab opens the reconnect dialog and submits a valid 8-digit access code
- **THEN** the web UI redeems the code via `POST /session/redeem`, stores the returned view key, and reconnects on the current route

#### Scenario: Reject userinfo phishing launch URL
- **WHEN** a user enters `http://127.0.0.1:3090@evil.example/?access_token=abc` in the reconnect dialog
- **THEN** the web UI rejects the URL as a local navigation target and stays on the current origin

#### Scenario: Lost shared relay

- **WHEN** a shared view loses its verified launcher and the user offers a personal access code or loopback URL
- **THEN** the view clears private state and requires verified relaunch without navigating to the supplied address

## ADDED Requirements

### Requirement: Verified local connection

WHEN a client joins a shared instance or uses explicit personal sign-in, the client SHALL require a verified local channel bound to the selected instance and server generation before requesting credentials or starting provider approval. It SHALL refuse redirects or substitution of the service during use.

#### Scenario: Direct visit

- **WHEN** a visitor opens the shared address without a connection
- **THEN** the server returns 403 with launcher instructions and no credential form or protected content

#### Scenario: Listener replaced

- **WHEN** the service disappears and another process claims its port during sign-in
- **THEN** the client abandons the attempt and sends no proof to the replacement

### Requirement: Personal access policy

WHILE a personal instance uses its default policy, the system SHALL admit the owner through the existing trusted local launch without an extra prompt. WHEN the owner enables explicit sign-in, the system SHALL require a verified alternative first and require sign-in on every new client.

#### Scenario: Offline use

- **WHEN** the owner starts a personal instance without an external provider
- **THEN** the usual CLI, browser and desktop launch paths work offline

#### Scenario: Require sign-in

- **WHEN** the owner confirms explicit sign-in after establishing a password
- **THEN** the former automatic session loses access and the owner can sign in offline with that password

### Requirement: Shared access policy

WHILE an instance is shared, the system SHALL require a verified user session for all human access to protected data and operations. It SHALL accept an operating system identity only when explicitly enabled and independently verified for that client. A local address, launch token, server secret, host login or client assertion alone SHALL NOT identify a shared user.

#### Scenario: Operator and user

- **WHEN** a program with the server secret and no signed-in user asks for a project list or submits a tool call as the administrator
- **THEN** it receives neither project data nor an administrative result

#### Scenario: Trusted session unavailable

- **WHEN** the instance enables operating system sign-in but cannot verify the requesting user's operating system identity
- **THEN** the system requires another permitted method and does not use the server process identity

### Requirement: Local password sign-in

WHERE local sign-in is enabled, the system SHALL support an instance login and protected password entry without GitHub. It SHALL bound attempts and verification work, reject known weak passwords at enrollment and store only a salted password verifier. The server SHALL conceal whether the login exists on failure.

#### Scenario: Wrong credentials

- **WHEN** a visitor repeatedly submits an unknown login or an incorrect password
- **THEN** the server gives the same refusal and applies bounded retry delays without changing another user's session

#### Scenario: Protected input unavailable

- **WHEN** a CLI client cannot read hidden input
- **THEN** the client refuses password entry and offers permitted alternatives without reading an ordinary line

### Requirement: Provider sign-in

WHERE GitHub sign-in is enabled, the system SHALL offer interactive device approval from the browser and CLI without requiring an installed GitHub CLI. The system SHALL use fresh proof of the stable GitHub subject and current policy to resolve a unique Account in the selected instance. It SHALL keep verification for linking separate from sign-in.

#### Scenario: Switched identity

- **WHEN** the subject changes between identification and confirmation
- **THEN** the server discards the review and issues no user session

#### Scenario: Link credentials

- **WHEN** a client offers a personal access token, saved credential, GitHub CLI login or previous linking handle to the sign-in operation
- **THEN** the server refuses to issue a user session

#### Scenario: Late device reply

- **WHEN** the initiating client cancels, signs out or loses its session before a successful device reply
- **THEN** no user is signed in and no Account is created

### Requirement: Authorization at use

WHEN a protected operation starts, the server SHALL resolve the current Principal, permitted action and instance resource. It SHALL require an explicit allowance and recheck authority before committing delayed work or delivering private results. The server SHALL require separate verified authority for machine and delegated actions.

#### Scenario: Denied or unavailable decision

- **WHEN** authorization refuses or cannot decide a request through a hub, control command, HTTP endpoint, stream or tool
- **THEN** the request discloses no protected data and performs no requested change

#### Scenario: Hosted agent

- **WHEN** an agent uses a tool grant while an administrator is signed in
- **THEN** the request can use only its current delegated permissions and cannot enroll a person or borrow the administrator session

### Requirement: Initial access grants

WHEN a shared Account is created, the system SHALL grant access to its own Account operations. It SHALL require separate administrator grants for invitations and registration policy. It SHALL refuse project data unless a current grant names the Principal, operation and project in this instance.

#### Scenario: Same operation on different resources

- **WHEN** Lee requests Lee's own Account and then Sam's using the same client and the initial member grants
- **THEN** the first request returns Lee's data and the second is refused without disclosing Sam's profile or links

### Requirement: Session isolation and sign-out

WHEN sign-in succeeds, the server SHALL issue a fresh user session bound to the initiating client and instance. It SHALL reject replay across clients or instances. WHEN a client signs out, a session expires, the server restarts or authority lapses, the server SHALL invalidate affected access, stop private delivery and cancel outstanding sign-in and link reviews.

#### Scenario: Leave one device

- **WHEN** Sam signs out of a browser while a separate CLI session remains valid
- **THEN** the old browser cannot reconnect, continue a private stream or submit pending changes and the CLI keeps its own session

#### Scenario: Switch users

- **WHEN** Lee signs in after Sam on the same browser
- **THEN** the client clears Sam's private state, cached views and pending actions before showing Lee's permitted data

#### Scenario: Session expires

- **WHEN** a client reconnects after the idle or maximum lifetime expires
- **THEN** it must authenticate again before returning to an authorized location and no mutation is automatically replayed

### Requirement: Sign-in surfaces and privacy

WHEN sign-in is necessary, the browser, desktop and CLI SHALL show the instance and permitted methods before private data. They SHALL support cancellation, retry and sign-out. The system SHALL keep passwords, invitation values, device secrets and reusable user proofs out of URLs, arguments, general output, persistent browser storage, tools, logs, diagnostics and audit.

#### Scenario: Start from protected work

- **WHEN** a keyboard user opens a protected route, cancels and then signs in
- **THEN** focus follows the current step and the client returns to that route only if the signed-in Account can open it

#### Scenario: Unattended command

- **WHEN** a command needs sign-in without a usable session or an interactive terminal
- **THEN** it exits with a sign-in instruction and no private result, prompt loop or credential in output
