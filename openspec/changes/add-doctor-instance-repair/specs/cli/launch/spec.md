# Spec Delta

## ADDED Requirements

### Requirement: Error for an unknown server request or reply
IF a running server does not know the request of a command, or the command cannot read the reply, THEN the command SHALL name the request, the versions of the server and of the command and the next step for the selected instance, and SHALL exit with 1.

#### Scenario: Older server without the request
- **WHEN** a `0.20.0` server replies that it does not have `list_agent_sessions`, and its status has no active work
- **THEN** the error names `list_agent_sessions` and both versions, recommends `mission-control stop`, says that a stop ends running agent work, and the command exits with 1

### Requirement: Next step for a server of another version
WHEN a command names the next step for a server whose request or reply is unknown, the command SHALL recommend `mission-control doctor --fix` for an older server that reports no running turn, `mission-control stop` with a warning about running agent work for each other older server, an upgrade of the command for a newer server, and `mission-control doctor` in each other case.

#### Scenario: Older server of the default instance
- **WHEN** a `0.21.0` server that reports its active work runs on the default instance, and a `0.22.0` command gets a reply to `add_project` that it cannot read
- **THEN** the error names `add_project`, `0.21.0` and `0.22.0`, recommends `mission-control doctor --fix`, and the command exits with 1

#### Scenario: Older server of a different instance
- **WHEN** a `0.21.0` server that reports its active work runs on the instance `dev`, and a `0.22.0` command with `--instance dev` gets a reply that it cannot read
- **THEN** the error recommends `mission-control doctor --fix --instance dev` and the command exits with 1

#### Scenario: Older server that does not report its active work
- **WHEN** a `0.20.0` server runs, its status has no active work, and a `0.22.0` command gets a reply that it cannot read
- **THEN** the error recommends `mission-control stop` and says that a stop ends running agent work

#### Scenario: Older server with a running turn
- **WHEN** a `0.21.0` server reports 1 running turn, and a `0.22.0` command gets a reply that it cannot read
- **THEN** the error recommends `mission-control stop` and says that a stop ends the running turn

#### Scenario: Newer server
- **WHEN** a `0.23.0` server runs and a `0.22.0` command gets a reply that it cannot read
- **THEN** the error names both versions, recommends an upgrade of the command, does not recommend `--fix`, and the command exits with 1

#### Scenario: Same version
- **WHEN** the server and the command have the same version, and the command gets a reply that it cannot read
- **THEN** the error recommends `mission-control doctor` and the command exits with 1
