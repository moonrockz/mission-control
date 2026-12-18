# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
