# Spec Delta

## MODIFIED Requirements

### Requirement: Web command

WHEN a user runs `mission-control web`, the command SHALL find or start a compatible personal server, wait for it, print a link, open it in the browser and then end. WHERE explicit sign-in applies, the command SHALL first start an independent verified launcher that serves the view after the command exits.

#### Scenario: First start
- **WHEN** a user runs `mission-control web` and no server runs
- **THEN** the command prints a link, the browser opens it, the command exits with 0, and the server continues

#### Scenario: Explicit sign-in in a browser

- **WHEN** the command ends after starting the verified launcher with or without `--no-open`
- **THEN** the view can finish sign-in and loss of the launcher ends access without a direct fallback

### Requirement: Folder argument

WHERE a user gives a folder to `web` or `desktop`, the client SHALL require authentication and current add and read permissions before asking the server to add and open the folder. IF an authorized user's folder does not exist, THEN the command SHALL print a message that names it and SHALL exit with 1.

#### Scenario: Current folder
- **WHEN** an authorized personal user runs `mission-control web .` in `/code/docs`
- **THEN** the list has `/code/docs`, and the view opens it

#### Scenario: No sign-in

- **WHEN** the user cancels explicit sign-in with a folder argument pending
- **THEN** no server folder lookup, registration or automatic retry occurs

## ADDED Requirements

### Requirement: Shared client launch

WHEN a visitor selects a registered shared instance from the CLI, the client SHALL open the selected browser, desktop or terminal sign-in path through verified local launch. The client SHALL refuse operator options, host folder arguments and access to server logs. It SHALL leave operator status, start and stop commands separate from shared access.

#### Scenario: Same name

- **WHEN** a user selects shared access for a name also used by a personal instance
- **THEN** the client connects only to the verified shared instance or fails without switching to personal use
