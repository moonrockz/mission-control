# app/server Specification

## Purpose
Keep the state and the work of one Mission Control instance in one background server, so that the window, the browser tab and the terminal are only views of it and the user can close them.

## Requirements

### Requirement: Find or start the server
WHEN a command or the desktop app needs the server of an instance, the system SHALL use the server that runs, and SHALL start one in the background if no server runs.

#### Scenario: No server runs
- **WHEN** a user opens an instance and no server of that instance runs
- **THEN** the system starts a server in the background and waits until the server answers

#### Scenario: A server runs
- **WHEN** a user opens an instance and its server runs
- **THEN** the system uses that server and starts no other server

### Requirement: Server continues
WHILE an instance server runs in the background, the server SHALL continue when the process that started it ends, when all views close, and when the terminal closes.

#### Scenario: Starter ends
- **WHEN** the command that started the server ends
- **THEN** the server answers a status request

#### Scenario: Terminal closes
- **WHEN** the terminal in which the user ran the command closes
- **THEN** the server answers a status request

### Requirement: One server for each instance
The system SHALL run at most one server for each instance. WHEN two commands start the server of one instance at the same time, the system SHALL keep one server and SHALL connect both commands to it.

#### Scenario: Two starts at the same time
- **WHEN** two commands open the instance `stable` at the same time and no server runs
- **THEN** both commands succeed with the same address, and one server process runs

### Requirement: Start after a crash
IF the server of an instance ended without a stop, THEN the next command SHALL start a new server with the same projects.

#### Scenario: Server was killed
- **WHEN** the operating system kills the server of an instance with one project, and a user opens the instance again
- **THEN** the command succeeds, and the new server lists that project

### Requirement: Failed start
IF a server does not answer in 10 seconds after its start, THEN the system SHALL report a failure with the last lines of the server log and the path of the log.

#### Scenario: Server cannot start
- **WHEN** the server of an instance ends during its start
- **THEN** the command prints the last lines of the log and its path, and exits with 1

### Requirement: Local address
The server SHALL listen on `127.0.0.1` only.

#### Scenario: Request from another machine
- **WHEN** another machine sends a request to the port of the server
- **THEN** the server does not receive the request

### Requirement: Port in use
IF a user command starts a server and another program uses its port, THEN the system SHALL report a failure that names the port and the option `--port`. WHERE the desktop app starts the server, the system SHALL use a free port in that case.

#### Scenario: Command finds the port in use
- **WHEN** another program listens on port 3090 and a user runs `mission-control web`
- **THEN** the command prints a message that names port 3090 and `--port`, and exits with 1

#### Scenario: Desktop app finds the port in use
- **WHEN** another program listens on port 3090 and the desktop app starts the instance `stable`
- **THEN** the server listens on a free port

### Requirement: Server of another version
WHEN the server that runs has another version than the command, the system SHALL use that server and SHALL tell the user both versions and the commands that change the version. The system SHALL NOT stop that server.

#### Scenario: Older server
- **WHEN** a 0.5.0 server runs and a 0.6.0 `web` command opens the instance
- **THEN** the command opens the 0.5.0 server and prints `0.5.0 is running. To use 0.6.0: mission-control stop, then mission-control web.`

### Requirement: Stop
WHEN a user stops an instance, the server SHALL accept no new call, SHALL let open calls finish for a maximum of 5 seconds, SHALL terminate all supervised analysis worker processes within that stop window before exit, and SHALL then end.

#### Scenario: Stop without open calls
- **WHEN** a user stops an instance that has no open call
- **THEN** the server ends and releases its port and its lock

#### Scenario: Stop with an active analysis worker
- **WHEN** a user stops an instance while an analysis worker process is idle or running a call
- **THEN** the server shuts down the worker within its stop grace period and leaves zero running analysis worker processes after exit

### Requirement: Working folder of the server
The background server SHALL use the folder of its instance as its working directory.

#### Scenario: Project folder is free
- **WHEN** a user runs `mission-control web` in a folder on Windows
- **THEN** the user can delete that folder while the server runs

### Requirement: Hub responsiveness during workspace analysis
WHERE a worker starter is available, WHILE the server executes workspace analysis commands for a large workspace, the server hub SHALL continue to answer light commands (`app_info`, `list_workspace_sources`) and send SignalR keep-alive frames without dropping connected views.

#### Scenario: Light ping during heavy workspace load
- **WHEN** a server with a worker starter receives concurrent workspace analysis on a large workspace with multi-megabyte documents while another client polls `app_info`
- **THEN** the SignalR connection stays alive and `app_info` replies without waiting for the analysis to finish
