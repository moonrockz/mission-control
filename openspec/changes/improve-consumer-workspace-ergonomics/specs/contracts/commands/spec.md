# Spec Delta: contracts/commands

## ADDED Requirements

### Requirement: Group help forms
The contracts SHALL recognize `<group> help`, `<group> --help`, `<group> -h`, and `help <group>` for every command group, and `help <command>` for every full command path, returning a typed help target so the CLI prints usage to standard output and exits with 0.

#### Scenario: Group help subcommand
- **WHEN** a user runs `mission-control kb help` or `mission-control project help`
- **THEN** the CLI prints the usage of that command group to standard output and exits with 0

#### Scenario: Group help flag
- **WHEN** a user runs `mission-control kb --help` or `mission-control kb -h`
- **THEN** the CLI prints the usage of the `kb` command group to standard output and exits with 0

#### Scenario: Nested group help
- **WHEN** a user runs `mission-control kb rules help` or `mission-control help kb rules`
- **THEN** the CLI prints the usage of `kb rules` to standard output and exits with 0

#### Scenario: Help followed by a command group or full command
- **WHEN** a user runs `mission-control help kb` or `mission-control help kb validate`
- **THEN** the CLI prints the usage of `kb` or `kb validate` to standard output and exits with 0

#### Scenario: Bare group remains a usage error
- **WHEN** a user runs `mission-control kb` with no verb and no help flag
- **THEN** the CLI prints the usage of `kb` to standard error and exits with 2

#### Scenario: Unknown help target
- **WHEN** a user runs `mission-control help nope`
- **THEN** the CLI reports an unknown command error naming `nope` on standard error and exits with 2
