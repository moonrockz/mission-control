## ADDED Requirements

### Requirement: Local process activity contract

WHEN an authenticated view invokes `list_process_activity`, the server SHALL return a typed, bounded snapshot of the current server's supervised activity with role, runtime, state, available PID, timing and workload data. The server SHALL exclude paths, raw workspace identifiers, arguments, environment, requests, output, failure text and credentials from the snapshot.

#### Scenario: Elastic observation round trip

- **WHEN** the server encodes an elastic pool with a revision, admission counters and unavailable CPU and RSS data
- **THEN** the decoded snapshot preserves the counters and distinguishes missing values from zero

#### Scenario: Sensitive input

- **WHEN** an operation contains sensitive paths or request fields
- **THEN** the snapshot identifies work by operation, priority and opaque workspace reference only
