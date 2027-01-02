# Spec Delta

## ADDED Requirements

### Requirement: Next step for an unknown server reply
IF a command cannot read the reply of a running server, THEN the command SHALL name the request and the versions of the server and of the command, SHALL name the next step for the selected instance, and SHALL exit with 1. The next step SHALL be `mission-control doctor --fix` for an older server, an upgrade of the command for a newer server, and `mission-control doctor` in each other case.

#### Scenario: Older server of the default instance
- **WHEN** a `0.20.0` server runs on the default instance and a `0.21.0` command gets a reply to `add_project` that it cannot read
- **THEN** the error names `add_project`, `0.20.0` and `0.21.0`, recommends `mission-control doctor --fix`, and the command exits with 1

#### Scenario: Older server of a different instance
- **WHEN** a `0.20.0` server runs on the instance `dev` and a `0.21.0` command with `--instance dev` gets a reply that it cannot read
- **THEN** the error recommends `mission-control doctor --fix --instance dev` and the command exits with 1

#### Scenario: Newer server
- **WHEN** a `0.22.0` server runs and a `0.21.0` command gets a reply that it cannot read
- **THEN** the error names both versions, recommends an upgrade of the command, does not recommend `--fix`, and the command exits with 1

#### Scenario: Same version
- **WHEN** a `0.21.0` server runs and a `0.21.0` command gets a reply that it cannot read
- **THEN** the error recommends `mission-control doctor` and the command exits with 1
