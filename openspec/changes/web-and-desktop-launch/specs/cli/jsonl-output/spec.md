# Spec Delta

## ADDED Requirements

### Requirement: Launch records
WHEN a launch command succeeds and the format is `jsonl`, the command SHALL write these records: `web.ready` for `web` and `serve`, `desktop.started` for `desktop`, one `server.status` for each instance that runs for `status`, and `server.stopped` for `stop`. Each record SHALL have the instance name.

#### Scenario: Web is ready
- **WHEN** a user runs `mission-control web --no-open --format jsonl`
- **THEN** the last line of standard output is a `web.ready` record with the instance, the version, the address and the link

#### Scenario: Nothing to stop
- **WHEN** no server runs and a user runs `mission-control stop --format jsonl`
- **THEN** the last line of standard output is a `server.stopped` record whose field `was_running` is `false`

### Requirement: Project records
WHEN a `project` command succeeds and the format is `jsonl`, the command SHALL write one `project` record for each project that it adds, shows or lists, and one `project.removed` record for a project that it removes. Each record SHALL have the ID, the name and the path of the project.

#### Scenario: List for a script
- **WHEN** the list has two projects and a user runs `mission-control project list --format jsonl`
- **THEN** standard output has two lines, and each is a `project` record

#### Scenario: Empty list for a script
- **WHEN** the list is empty and a user runs `mission-control project list --format jsonl`
- **THEN** standard output is empty and the command exits with 0

## MODIFIED Requirements

### Requirement: Record types
The command SHALL write these record types: `finding` for a validation result, `summary` for the counts and the result of a run, `rule` for an active rule, `profile` for a profile, `test` for the result of a rule pack test case, `setting` for a configuration setting, `web.ready` for a link to the UI, `desktop.started` for a desktop window, `server.status` for an instance that runs, `server.stopped` for a stopped instance, `project` for a project, `project.removed` for a project that the command removed, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record
