# Spec Delta

## ADDED Requirements

### Requirement: Runs command
The contracts SHALL give one typed definition of the command `list_runs`, which takes a project ID and returns the runs of that project or the reason that they are unavailable.

#### Scenario: Runs reply round-trip
- **WHEN** the server encodes a `list_runs` reply, available or unavailable, as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One definition for the UI and the CLI
- **WHEN** the UI and the CLI ask for the runs of the same project at the same time
- **THEN** both get the same runs from the same server operation

### Requirement: Profiles command
The contracts SHALL give one typed definition of the command `list_profiles`, which takes no argument and returns the profiles, each with its source, and the default profile.

#### Scenario: Profiles reply round-trip
- **WHEN** the server encodes a `list_profiles` reply as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

### Requirement: Order of runs
The contracts SHALL give one order of runs: by health in the order `Off plan`, `Stuck`, `Drifting`, `On plan`, `Idle`, then by the time of the last commit, newest first, then by name.

#### Scenario: Health first
- **WHEN** a caller orders an `On plan` run with a commit of today and an `Off plan` run with a commit of last week
- **THEN** the `Off plan` run is first

#### Scenario: Same health and time
- **WHEN** two runs have the same health and the same time of the last commit
- **THEN** the run whose name is first in code-point order is first

### Requirement: Order of parked runs
The contracts SHALL give one order of parked runs: by the time of the last commit, newest first, then by name.

#### Scenario: Newest parked run first
- **WHEN** a caller orders a parked run with a commit of last month and a parked run with a commit of last week
- **THEN** the parked run of last week is first

#### Scenario: Runs reply with parked runs
- **WHEN** the server encodes a `list_runs` reply with one parked run of the reason `Merged` and one of the reason `Idle` as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace` and `run` nouns (including `workspace create`, `rename`, `reset`, and `delete`, and `run list`), the `desktop` command with `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `web`, `desktop`, `status`, `stop`, `serve`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

#### Scenario: Run command
- **WHEN** a caller parses the command path `run list`
- **THEN** the result has the CLI path `run list` and the Proton ID `mission-control.run.list`
