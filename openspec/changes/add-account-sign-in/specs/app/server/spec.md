# Spec Delta

## MODIFIED Requirements

### Requirement: Find or start the server

WHEN an operator command or the desktop app opens a local instance, the system SHALL reuse a compatible running server or start one in the background if absent. WHEN a visitor requests shared access, the client SHALL attach only to a registered compatible service and SHALL NOT start a replacement or read private operator files.

#### Scenario: No server runs
- **WHEN** an operator opens an instance and no server of that instance runs
- **THEN** the system starts a server in the background and waits until the server answers

#### Scenario: A server runs
- **WHEN** an operator opens an instance and its server runs
- **THEN** the system uses that server and starts no other server

#### Scenario: Shared service unavailable

- **WHEN** Lee tries to open a shared service that stopped
- **THEN** the client reports it unavailable without creating a personal instance or reading operator logs

### Requirement: Start after a crash

IF a server ended without a stop, THEN the next authorized operator launch SHALL start a new server with the same projects. The system SHALL keep the configured access policy and discard old sessions.

#### Scenario: Server was killed
- **WHEN** the operating system kills the server of an instance with one project, and an operator opens the instance again
- **THEN** the command succeeds, and the new server lists that project

### Requirement: Server of another version

WHEN a compatible server runs a different version, the operator command SHALL use it and give both versions and the commands to change versions. IF either end cannot enforce the required access protocol, THEN the system SHALL refuse attachment without sending credentials or changing instance data. The system SHALL NOT stop the running server.

#### Scenario: Older server
- **WHEN** a compatible 0.5.0 server runs and a 0.6.0 `web` command opens the instance
- **THEN** the command opens the 0.5.0 server and prints `0.5.0 is running. To use 0.6.0: mission-control stop, then mission-control web.`

#### Scenario: Legacy endpoint

- **WHEN** an instance requires sign-in and a running server lacks the required protocol
- **THEN** the client refuses attachment before sending a launch secret, user proof or folder argument

## ADDED Requirements

### Requirement: Protected instance startup

WHERE an instance requires sign-in, the system SHALL keep protected state outside legacy discovery and allow only a compatible service to open that state. It SHALL refuse startup when the registered identity or required state is missing, damaged or inconsistent. It SHALL preserve the original owner and mode on failure.

#### Scenario: Older binary

- **WHEN** a legacy executable starts under a visitor login using the same instance name or an explicit path to the protected root
- **THEN** it cannot open the shared server state or publish the protected projects

#### Scenario: Interrupted upgrade

- **WHEN** required state disappears after protected initialization begins
- **THEN** startup refuses automatic access and cannot recreate an owner
