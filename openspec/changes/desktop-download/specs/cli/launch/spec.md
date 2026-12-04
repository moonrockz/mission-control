# Spec Delta

## ADDED Requirements

### Requirement: Verbs of the desktop command
WHEN the first argument of `mission-control desktop` is `install`, `update` or `upgrade`, the command SHALL run that verb and SHALL NOT open a folder with this name. The command SHALL open such a folder when the user gives a path, such as `./install`.

#### Scenario: Folder with the name of a verb
- **WHEN** the working directory has a folder `install` and a user runs `mission-control desktop ./install`
- **THEN** the window opens the project `install`

## MODIFIED Requirements

### Requirement: No desktop app
IF the `desktop` command finds no desktop app, THEN the command SHALL print that the app is not installed, SHALL name `mission-control desktop install` and `mission-control web`, SHALL download nothing, and SHALL exit with 1.

#### Scenario: Not installed
- **WHEN** a user runs `mission-control desktop` on a machine without the app
- **THEN** the command prints `the desktop app is not installed`, `mission-control desktop install` and `mission-control web`, and exits with 1
