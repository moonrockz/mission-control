# app/instances Specification

## Purpose
Let separate copies of Mission Control run at the same time on one machine, so that the stable, insiders and nightly channels, a development build and a test do not change each other.

An instance is one copy. A channel is how a build is published. A build uses the instance with the name of its channel, if the user gives no other name.

## Requirements

### Requirement: Instance name
The system SHALL accept an instance name that has 1 to 32 lower-case letters, digits and hyphens and that starts with a letter. IF a name breaks this rule, THEN the system SHALL raise a typed error that names the text and the rule.

#### Scenario: Valid name
- **WHEN** a user gives the instance name `review-42`
- **THEN** the system accepts the name

#### Scenario: Name with 33 characters
- **WHEN** a user gives an instance name with 33 characters
- **THEN** the system refuses the name and gives the rule

#### Scenario: Path characters
- **WHEN** a user gives the instance name `../stable`
- **THEN** the system refuses the name and makes no folder

### Requirement: Instance selection
The system SHALL use the first instance name that it finds in this order: the option `--instance`, the environment variable `MISSION_CONTROL_INSTANCE`, the instance that an installed desktop app was built for, and the channel of the build.

#### Scenario: Option before environment
- **WHEN** `MISSION_CONTROL_INSTANCE` is `nightly` and the user gives `--instance insiders`
- **THEN** the system uses the instance `insiders`

#### Scenario: No name
- **WHEN** a stable build runs and the user gives no instance name
- **THEN** the system uses the instance `stable`

### Requirement: Instance folder
The system SHALL keep all files of an instance in the folder `instances/<name>` below the base folder. The base folder SHALL be `%LOCALAPPDATA%\moonrockz\mission-control` on Windows, `~/Library/Application Support/moonrockz/mission-control` on macOS, and `moonrockz/mission-control` below `$XDG_DATA_HOME` or `~/.local/share` on Linux.

#### Scenario: Linux without the XDG variable
- **WHEN** the instance `stable` starts on Linux, `HOME` is `/home/ana` and `XDG_DATA_HOME` is not set
- **THEN** the instance folder is `/home/ana/.local/share/moonrockz/mission-control/instances/stable`

### Requirement: Other base folder
WHERE the environment variable `MISSION_CONTROL_HOME` has a value, the system SHALL use that value as the base folder.

#### Scenario: Test with its own home
- **WHEN** `MISSION_CONTROL_HOME` is `/tmp/case-1` and the instance `stable` starts
- **THEN** the instance folder is `/tmp/case-1/instances/stable`

### Requirement: Private files
The system SHALL give read and write access to the files of an instance to the current user only.

#### Scenario: File rights on Linux
- **WHEN** an instance starts on Linux
- **THEN** the mode of its folder is `0700` and the mode of its file with the server secret is `0600`

### Requirement: Instance ports
The system SHALL use port 3090 for the instance `stable`, 3091 for `insiders`, 3092 for `nightly` and 3093 for `dev`, and SHALL use a free port for each other instance.

#### Scenario: Two channels at the same time
- **WHEN** the instances `stable` and `nightly` run
- **THEN** `stable` listens on port 3090 and `nightly` listens on port 3092

### Requirement: Separate instances
The system SHALL keep the server, the login, the projects, the log and the window data of each instance separate from each other instance.

#### Scenario: Projects are separate
- **WHEN** a user adds a project to the instance `nightly`
- **THEN** the instance `stable` does not list that project

#### Scenario: Login is separate
- **WHEN** a browser with a session of the instance `nightly` opens the address of the instance `stable`
- **THEN** the server of `stable` refuses the request with the status 403

#### Scenario: Stop is separate
- **WHEN** a user stops the instance `nightly`
- **THEN** the server of the instance `stable` continues
