# Spec Delta

## MODIFIED Requirements

### Requirement: Server of another version
WHEN the server that runs has another version than the command, the system SHALL use that server and SHALL tell the user both versions and the commands that change the version. The system SHALL NOT stop that server, except when the user runs `mission-control stop` or `mission-control doctor --fix`.

#### Scenario: Older server
- **WHEN** a 0.5.0 server runs and a 0.6.0 `web` command opens the instance
- **THEN** the command opens the 0.5.0 server and prints `0.5.0 is running. To use 0.6.0: mission-control stop, then mission-control web.`

## ADDED Requirements

### Requirement: Server identity and active work in the status
WHEN a program of the user requests `/control/status`, the server SHALL report the name of its implementation, its version, its build, and the quantities of agent turns and of calls that run. The build SHALL be `stable`, or the tag and the commit of a fast-track build. The server SHALL count a turn for the setup and a turn for an issue as agent turns, and SHALL NOT count an open view or an open stream as a call.

#### Scenario: Idle stable server
- **WHEN** a stable server with one open view and no running turn or call gets a status request
- **THEN** the reply has the implementation `moonbit`, the version, the build `stable`, 0 turns and 0 calls

#### Scenario: Fast-track server with a running turn
- **WHEN** the server of the build `insiders-4` runs one turn for an issue and gets a status request
- **THEN** the reply has the build tag `insiders-4`, its commit and 1 turn

#### Scenario: Earlier command reads the new reply
- **WHEN** a command of an earlier release requests the status of a server with the new fields
- **THEN** the command shows the instance as before

### Requirement: Stop of an idle server
WHEN a program of the user requests `/control/stop-if-idle`, the server SHALL examine its turns and calls and accept the stop in one step. IF a turn or a call runs, THEN the server SHALL refuse the request, SHALL report the two quantities and SHALL continue.

#### Scenario: Idle server stops
- **WHEN** a server without a running turn or call gets the request
- **THEN** the server accepts the request, accepts no new call and ends as it does for `/control/stop`

#### Scenario: Running turn
- **WHEN** a server with one running agent turn gets the request
- **THEN** the server refuses the request, reports 1 turn, and the turn continues

#### Scenario: Turn that is starting
- **WHEN** a call to start an agent session waits for the probe of the provider, and the server gets the request
- **THEN** the server refuses the request, reports 1 call, and the session starts and completes its turn

#### Scenario: Running call without an agent
- **WHEN** a call that writes a milestone to GitHub runs, and the server gets the request
- **THEN** the server refuses the request and the call completes
