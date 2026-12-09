# cli/doctor Specification

## Purpose
Provide a single `mission-control doctor` command that verifies host environment, configuration layers, workspace mount trust rules, and local workspace readiness in human-readable text or versioned JSONL output.

## Requirements

### Requirement: Doctor diagnostic checks and exit codes
WHEN a user runs `mission-control doctor`, the command SHALL check the host environment, merged configuration layers, workspace mount policy, local workspace layout, `[agents]` trust-tier configuration, and agent provider availability, SHALL print each check's status (`pass`, `warn`, or `fail`) and summary, and SHALL exit with `0` when zero checks fail or `1` when any check fails.

#### Scenario: Clean environment and valid configuration pass
- **WHEN** a user runs `mission-control doctor` in a workspace with valid configuration and at least one compatible agent provider available (or all providers explicitly disabled in trusted configuration)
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

### Requirement: Agent provider and configuration doctor checks
WHEN a user runs `mission-control doctor`, the command SHALL include an `agents.config` check (`pass` when valid, `warn` when untrusted repo-local keys were refused, `fail` when trusted `[agents]` config is invalid) and an `agents.providers` check (`pass` when at least one enabled provider probes `Available` or all providers are explicitly `Disabled`, `warn` when zero providers are `Available` due to `NotFound` or `Unusable` probes).

#### Scenario: Doctor passes when a built-in CLI provider is available and config is valid
- **WHEN** a user runs `mission-control doctor --format jsonl` with valid `[agents]` configuration and an available `claude` or `codex` binary
- **THEN** the JSONL stream contains passing `doctor.check` records for `agents.config` and `agents.providers` and exits with 0

#### Scenario: Doctor warns when no CLI agent binaries are installed or usable
- **WHEN** a user runs `mission-control doctor` in an environment with neither `claude` nor `codex` available on `PATH` and valid configuration
- **THEN** `agents.providers` reports `warn` with remediation guidance and the command exits with 0

#### Scenario: Doctor warns on untrusted repo-local agent escalation
- **WHEN** a user runs `mission-control doctor` in a workspace whose repo-local config attempts to override `[agents.providers.codex] command`
- **THEN** `agents.config` reports `warn` naming the refused key and trust tier
