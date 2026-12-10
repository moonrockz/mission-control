# cli/run Specification

## Purpose

Let a user, a script or an agent list the runs of a project from the command line, with the same values that Home shows.

```console
$ mission-control run list
HEALTH    KIND      RUN                           BRANCH                      TASKS  SIZE AFTER DELIVERY   IDLE  PULL REQUEST  PARKED
Off plan  Campaign  extensions-wave-a             campaign/extensions-wave-a  7/128  237 lines, 6 commits  6m    #121 draft    -
Stuck     Change    add-factory-situation-ledger  -                           13/13  -                     1d    -             -
-         -         feat/old                      feat/old                    -      -                     12d   -             merged #96
```

## Requirements

### Requirement: Run list command
WHEN a user runs `mission-control run list [<project>]`, the command SHALL find or start the server of the instance, SHALL print each run of the project with its health, kind, name, branch, tasks, size after the last delivery commit, idle time, pull request and `-` in the column `PARKED`, and SHALL open no view. WHERE the user omits `<project>`, the command SHALL use the project that contains the current folder.

#### Scenario: Runs of the current project
- **WHEN** a user runs `mission-control run list` inside the folder of a project with two runs
- **THEN** the command prints two rows in the order of runs of the contracts and exits with 0

#### Scenario: Unknown project
- **WHEN** a user runs `mission-control run list payments` and no project has that name
- **THEN** the command prints that the project is not in the list and exits with 1

### Requirement: Parked runs in the run list
WHEN `mission-control run list` prints the runs as text, the command SHALL print each parked run after the runs, with its name, branch, idle time and reason in the column `PARKED` (`merged #N` or `idle`), and `-` in each other column.

#### Scenario: Parked run
- **WHEN** a user runs `mission-control run list` for a project with one run and the parked branch `feat/old` of the merged pull request #96
- **THEN** the command prints the row of the run first, and then a row for `feat/old` with `merged #96` in the column `PARKED`

### Requirement: Run list in JSONL
WHEN a user runs `mission-control run list --format jsonl`, the command SHALL write one `delivery.run` record for each run, in the order of runs of the contracts, and then one `delivery.parked_run` record for each parked run, in the order of parked runs of the contracts.

#### Scenario: JSONL record
- **WHEN** a user runs `mission-control run list --format jsonl` for a project with one run
- **THEN** standard output has one `delivery.run` record with the project ID, the run name, kind, health, branch, tasks, size, time of the last commit and pull request state

#### Scenario: JSONL parked record
- **WHEN** a user runs `mission-control run list --format jsonl` for a project with one run and one parked run
- **THEN** standard output has one `delivery.run` record and then one `delivery.parked_run` record with the project ID, the name, the branch, the time of the last commit and the reason

### Requirement: Unavailable runs
IF the server gives an unavailable reply for the runs, THEN the command SHALL print the reason and SHALL exit with 1.

#### Scenario: Not a repository
- **WHEN** the folder of the project is not a Git repository
- **THEN** the command prints the reason and exits with 1

### Requirement: Unknown pull requests
WHERE the reply has the pull request state `Unknown`, the command SHALL print the runs, SHALL write the reason to standard error, and SHALL exit with 0.

#### Scenario: No gh
- **WHEN** `gh` is not installed and a user runs `mission-control run list`
- **THEN** the command prints the runs, writes that `gh` is missing to standard error, and exits with 0
