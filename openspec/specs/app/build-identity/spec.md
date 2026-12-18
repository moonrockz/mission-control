# app/build-identity Specification

## Purpose

Identify every Mission Control binary and running server by its version, release channel, and for fast-track builds its build number and Git commit, and select the matching default instance so fast-track builds run safely alongside stable installations.

## Requirements

### Requirement: Identity of a build
The program SHALL show its version and channel, and for a fast-track build also the number and the commit. A build that has no written identity SHALL have the channel `stable` and the version of the source.

#### Scenario: Insiders build
- **WHEN** a user runs `mission-control version` with the build `insiders-42` of the commit `d0053184`
- **THEN** the output has `0.19.0`, `insiders-42` and `d0053184`

#### Scenario: Stable build
- **WHEN** a user runs `mission-control version` with the release v0.19.0
- **THEN** the output is the same as before this change

#### Scenario: Problem report
- **WHEN** a user opens the settings of the web UI in an insiders build
- **THEN** the page shows the channel, the number and the commit

### Requirement: Instance of a fast-track build
WHEN a user gives no instance, a fast-track build SHALL use the instance with the name of its channel.

#### Scenario: Both apps at the same time
- **WHEN** a user starts the stable app and the insiders app with no options
- **THEN** they use the ports 3090 and 3091, and each one has its own projects and private records
