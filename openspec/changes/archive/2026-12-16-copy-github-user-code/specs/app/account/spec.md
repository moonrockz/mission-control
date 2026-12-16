# Spec Delta

## ADDED Requirements

### Requirement: Copy a GitHub user code

WHILE GitHub device approval is pending, the system SHALL offer explicit copy and copy-and-open actions for the displayed user code in Account and interactive native setup. The system SHALL keep manual entry, cancellation and review available. The system SHALL report success only after the clipboard accepts the write. The system SHALL NOT copy automatically, read or clear the clipboard or put codes in URLs or command arguments.

#### Scenario: Copy only

- **WHEN** the User selects Copy code or presses C in the terminal
- **THEN** the client requests one clipboard write of the displayed user code and stays on the prompt without opening a page

#### Scenario: Copy and open

- **WHEN** the User selects Copy code and open GitHub or presses O in the terminal and copying succeeds
- **THEN** the client requests https://github.com/login/device in a separate browser tab or the system browser and keeps the initiating view available

#### Scenario: Clipboard unavailable

- **WHEN** the clipboard is unavailable or refuses a write
- **THEN** the client gives manual entry guidance without claiming success or opening GitHub automatically

#### Scenario: Approval ends during copying

- **WHEN** a pending web clipboard request finishes after the prompt is retired
- **THEN** the response does not open GitHub or change a later prompt
