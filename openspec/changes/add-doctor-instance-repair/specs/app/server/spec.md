# Spec Delta

## ADDED Requirements

### Requirement: Server identity and active work in the status
WHEN a program of the user requests `/control/status`, the server SHALL report the name of its implementation, its version, its fast-track build tag and commit when it has them, and the quantity of its active work. The server SHALL count each agent turn that runs as active work, including a turn for the setup or for an issue.

#### Scenario: Idle stable server
- **WHEN** a stable server without a running agent turn gets a status request
- **THEN** the reply has the implementation `moonbit`, the version, no build and the active work 0

#### Scenario: Fast-track server with a running turn
- **WHEN** the server of the build `insiders-4` runs one turn for an issue and gets a status request
- **THEN** the reply has the build tag `insiders-4`, its commit and the active work 1

#### Scenario: Earlier command reads the new reply
- **WHEN** a command of an earlier release requests the status of a server with the new fields
- **THEN** the command shows the instance as before

### Requirement: Stop of an idle server
WHEN a program of the user requests `/control/stop-if-idle`, the server SHALL examine its active work and accept the stop in one step. IF the server has active work, THEN the server SHALL refuse the request, SHALL report the quantity of the active work and SHALL continue.

#### Scenario: Idle server stops
- **WHEN** a server without active work gets the request
- **THEN** the server accepts the request, starts no new agent turn and ends as it does for `/control/stop`

#### Scenario: Busy server continues
- **WHEN** a server with one running agent turn gets the request
- **THEN** the server refuses the request, reports the active work 1, and the turn continues

#### Scenario: Turn that starts after the accepted stop
- **WHEN** an open call tries to start an agent turn after the server accepted the request
- **THEN** the server does not start the turn
