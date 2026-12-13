# Spec Delta

## MODIFIED Requirements

### Requirement: Runs command
The contracts SHALL give one typed definition of the command `list_runs`, which takes a project ID and returns repository-wide runs of that project or the reason that they are unavailable.

#### Scenario: Runs reply round-trip
- **WHEN** the server encodes a `list_runs` reply, available or unavailable, as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One definition for the UI and the CLI
- **WHEN** the UI and the CLI explicitly request repository activity for the same project at the same time
- **THEN** both get the same runs from the same server operation

## ADDED Requirements

### Requirement: Registered activity query
WHEN a client calls `list_tracked_runs` with a project ID, the server SHALL return the runs associated with its registrations or a reason for unavailability. WHEN there are no eligible branches, the server SHALL return an empty tracked result without requiring a base reference. The contracts SHALL keep the project ID argument and repository-wide behavior of `list_runs`.

#### Scenario: Both scopes coexist
- **WHEN** the project has registered branch A and unregistered branch B and each has an active run
- **THEN** the tracked reply contains A and the existing list_runs reply contains A and B

### Requirement: Typed registration and discovery commands
WHEN a client requests checkout choices, a pending legacy selection, launch resolution, path binding, existing-branch checkout, selection confirmation or forgetting, the server SHALL use typed contract commands with one matching internal Tool Registry entry each. The server SHALL classify discovery and resolution as reads and registration changes as mutations and SHALL NOT expose the new commands to hosted or external tools.

#### Scenario: Read-only discovery
- **WHEN** a user requests checkout choices and cancels
- **THEN** no registration, timestamp, project file or Git reference changes

#### Scenario: Existing branch has a distinct request
- **WHEN** a user selects an existing branch without a checkout
- **THEN** the client sends `bind_existing_branch` with the project, local branch, expected tip and destination and cannot fall back to `create_workspace`

#### Scenario: Contract parity
- **WHEN** the contracts encode and decode each new request and success or refusal reply including an empty tracked result
- **THEN** each value survives the round trip and every new command including list_tracked_runs has exactly one internal registry entry
