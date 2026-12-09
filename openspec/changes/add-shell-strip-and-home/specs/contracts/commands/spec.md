# Spec Delta

## ADDED Requirements

### Requirement: Runs command
The contracts SHALL give one typed definition of the command `list_runs`, which takes a project ID and returns the runs of that project or the reason that they are unavailable.

#### Scenario: Runs reply round-trip
- **WHEN** the server encodes a `list_runs` reply, available or unavailable, as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One definition for the UI and the CLI
- **WHEN** the UI and the CLI ask for the runs of the same project at the same time
- **THEN** both get the same runs from the same server operation
