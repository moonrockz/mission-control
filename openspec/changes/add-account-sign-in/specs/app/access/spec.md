# Spec Delta

## ADDED Requirements

### Requirement: Authorization at use

WHEN a protected operation starts, the server SHALL resolve the caller's Account and Principal from the current session, classify the operation from the tool registry, and require an explicit Moon-Lander Allow decision before executing the operation or delivering private results. The server SHALL fail closed on unclassified operations or unreadable setup records.

#### Scenario: Unclassified or unreadable state fails closed

- **WHEN** setup records cannot be read or an operation has no registered classification
- **THEN** the server refuses the protected operation without disclosing private data while still allowing operator status and stop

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
