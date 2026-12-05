# cli/doctor Specification

## Purpose
Provide a single `mission-control doctor` command that verifies host environment, configuration layers, workspace mount trust rules, and local workspace readiness in human-readable text or versioned JSONL output.

## ADDED Requirements

### Requirement: Doctor diagnostic checks and exit codes
WHEN a user runs `mission-control doctor`, the command SHALL check the host environment, merged configuration layers, workspace mount policy, and local workspace layout, SHALL print each check's status (`pass`, `warn`, or `fail`) and summary, and SHALL exit with `0` when zero checks fail or `1` when any check fails.

#### Scenario: Clean environment and valid configuration pass
- **WHEN** a user runs `mission-control doctor` in a workspace with valid configuration
- **THEN** all checks pass and the command exits with 0

#### Scenario: Invalid configuration causes doctor failure
- **WHEN** a user runs `mission-control doctor` with a syntactically invalid configuration file
- **THEN** the configuration check reports `fail` with a remediation message and the command exits with 1

#### Scenario: Unknown mount option reports diagnostic problem
- **WHEN** a user runs `mission-control doctor` with an invalid `[workspace.mounts.*]` configuration
- **THEN** the workspace mounts check surfaces the configuration problem

### Requirement: Doctor JSONL output records
WHEN a user runs `mission-control doctor --format jsonl`, the command SHALL write one `doctor.check` record per diagnostic check followed by a final `doctor.summary` record with `v` set to `0.1.0`.

#### Scenario: Doctor JSONL stream ends with doctor.summary
- **WHEN** a user runs `mission-control doctor --format jsonl`
- **THEN** standard output contains `doctor.check` lines followed by one `doctor.summary` line matching the pass, warn, and fail counts
