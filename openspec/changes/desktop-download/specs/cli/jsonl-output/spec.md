# Spec Delta

## ADDED Requirements

### Requirement: Installation record
WHEN `desktop install` or `desktop update` succeeds and the format is `jsonl`, the command SHALL write one `desktop.installed` record with the instance, the version of the app, the path of the program, and whether the command changed the app. WHERE the command replaced an app that says its version, the record SHALL have the old version also.

#### Scenario: Update in a script
- **WHEN** `mission-control desktop update --format jsonl` replaces the app 0.6.0 with 0.7.0
- **THEN** standard output is one `desktop.installed` record with the versions 0.7.0 and 0.6.0, and its field `changed` is `true`

#### Scenario: Nothing to update
- **WHEN** the newest app is installed and a script runs `mission-control desktop update --format jsonl`
- **THEN** standard output is one `desktop.installed` record, and its field `changed` is `false`

## MODIFIED Requirements

### Requirement: Record types
The command SHALL write these record types: `finding` for a validation result, `summary` for the counts and the result of a run, `rule` for an active rule, `profile` for a profile, `test` for the result of a rule pack test case, `setting` for a configuration setting, `web.ready`, `desktop.started`, `server.status` and `server.stopped` for the launch commands, `desktop.installed` for the installation of the app, `project` and `project.removed` for the `project` commands, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record
