# Spec Delta

## Purpose

Let only the user of the machine open and control Mission Control, because each program and each web page on the machine can reach a local port.

The CLI or the desktop app reads the secret of the server from a private file and asks the server for a link. The first request with that link makes a session, and each later request of the view uses the session.

## ADDED Requirements

### Requirement: Server secret
WHEN the server starts, the server SHALL make a random secret with a minimum of 32 bytes and SHALL write it to a file in the instance folder. The server SHALL accept a control request only with that secret.

#### Scenario: Control request without the secret
- **WHEN** a program sends a stop request without the secret
- **THEN** the server refuses the request with the status 403 and continues

### Requirement: Link
WHEN the CLI or the desktop app asks for a link with the secret, the server SHALL give an address with a random token. The server SHALL accept the token for 10 minutes.

#### Scenario: Second browser in the time limit
- **WHEN** a user opens the same link in two browsers in 10 minutes
- **THEN** both browsers show the UI

#### Scenario: Old link
- **WHEN** a user opens a link 11 minutes after the server made it
- **THEN** the server gives no session and shows the page that says how to get a new link

### Requirement: Session
WHEN a view opens a valid link, the server SHALL give a session cookie with the attributes `HttpOnly` and `SameSite=Strict`, and SHALL redirect to an address without the token. The name of the cookie SHALL contain the instance name and the port. The session SHALL be valid until the server ends.

#### Scenario: Token leaves the address bar
- **WHEN** a browser opens a valid link
- **THEN** the address of the page that it shows has no token

#### Scenario: Two instances in one browser
- **WHEN** one browser opens links of the instances `stable` and `nightly`
- **THEN** both sessions stay valid

### Requirement: Requests without a session
IF a request for the UI or the hub has no valid session, THEN the server SHALL refuse it with the status 403. WHERE the request is for a page, the server SHALL tell the user to run `mission-control web`.

#### Scenario: Address without a link
- **WHEN** a user opens `http://127.0.0.1:3090/` in a browser without a session
- **THEN** the page has the status 403 and tells the user to run `mission-control web`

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
