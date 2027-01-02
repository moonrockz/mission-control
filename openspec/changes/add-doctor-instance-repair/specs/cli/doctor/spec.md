# Spec Delta

## ADDED Requirements

### Requirement: Doctor instance selection
WHEN a user runs `mission-control doctor`, the command SHALL examine the instance that `--instance`, then `MISSION_CONTROL_INSTANCE`, and then the channel of the build selects, and SHALL NOT examine or change a different instance.

#### Scenario: Explicit instance
- **WHEN** the instance `dev` runs an older server, `stable` runs a server of the same build, and a user runs `mission-control doctor --instance dev`
- **THEN** `instance.server` reports `warn` for `dev`, and the result does not name `stable`

#### Scenario: Different version on a different channel
- **WHEN** `nightly` runs a different version, `stable` does not run, and a stable build runs `mission-control doctor`
- **THEN** `instance.server` reports `pass` for `stable`

#### Scenario: Incorrect instance name
- **WHEN** a user runs `mission-control doctor --instance ../bad`
- **THEN** the command prints a usage error that names the value and exits with 2

#### Scenario: No base folder
- **WHEN** the environment gives no base folder for the instances
- **THEN** `instance.server` and `instance.files` report `fail` with the reason, and the other checks continue

### Requirement: Doctor server check
WHEN a user runs `mission-control doctor`, the command SHALL write an `instance.server` check. The check SHALL report `pass` when no server runs or when the server has the same implementation, version and build as the command, `warn` when one of them is different or the build cannot be compared, and `fail` when the server does not answer or its record has a newer format.

#### Scenario: No server or the same build
- **WHEN** no server runs for the selected instance, or the server has the same version and build as the command
- **THEN** `instance.server` reports `pass`

#### Scenario: Older server
- **WHEN** an idle `0.20.0` server that reports its active work runs and a `0.21.0` command runs `mission-control doctor`
- **THEN** `instance.server` reports `warn`, names both versions and recommends `mission-control doctor --fix`

#### Scenario: Older build with the same version
- **WHEN** the server is `0.21.0 insiders-4` and the command is `0.21.0 insiders-5`
- **THEN** `instance.server` reports `warn`, names both builds and says that the server is older

#### Scenario: Builds without an order
- **WHEN** the server and the command have the same version, and the server reports no build or a build of a different channel
- **THEN** `instance.server` reports `warn`, says that the order is unknown and recommends `mission-control stop`

#### Scenario: Newer server
- **WHEN** a `0.22.0` server runs and a `0.21.0` command runs `mission-control doctor`
- **THEN** `instance.server` reports `warn`, names both versions and recommends an upgrade of the command

#### Scenario: Silent server
- **WHEN** a process holds `server.lock` and does not answer
- **THEN** `instance.server` reports `fail` with the path of the instance folder and the manual steps, and the command exits with 1

#### Scenario: Newer record format
- **WHEN** a process holds `server.lock` and `server.json` has a format that the command does not know
- **THEN** `instance.server` reports `fail` with the number of the format, and the command exits with 1

### Requirement: Doctor instance files check
WHEN a user runs `mission-control doctor`, the command SHALL write an `instance.files` check and SHALL change no file for it. The check SHALL report `pass` when the folder is absent or has no problem, `warn` when no process holds the lock and the folder has an abandoned runtime file, and `fail` when `projects.toml` cannot be read or has a newer format. An abandoned runtime file SHALL be `server.json`, a numbered `.new-` file of `server.json` or `projects.toml`, or an `mcp-*.json` file.

#### Scenario: Absent folder
- **WHEN** the folder of the selected instance does not exist
- **THEN** `instance.files` reports `pass`, and the folder still does not exist

#### Scenario: Files of a server that was killed
- **WHEN** no process holds the lock, and the folder has `server.json` and `server.json.new-1`
- **THEN** `instance.files` reports `warn`, recommends `mission-control doctor --fix`, and the files stay the same

#### Scenario: Files of a server that runs
- **WHEN** a process holds the lock, and the folder has `server.json` and an `mcp-*.json` file
- **THEN** `instance.files` does not report these files

#### Scenario: Damaged project list
- **WHEN** `projects.toml` cannot be read
- **THEN** `instance.files` reports `fail` with the name of the file and the reason, and the command exits with 1

### Requirement: Doctor desktop version check
WHEN a user runs `mission-control doctor`, the command SHALL write a `desktop.version` check and SHALL change no file for it. The check SHALL report `pass` when no desktop app is installed, when the version is the same, or when `MISSION_CONTROL_DESKTOP` selects an app, and SHALL report `warn` with `mission-control desktop update` when the version is different or unknown.

#### Scenario: No desktop app or the same version
- **WHEN** no desktop app is installed for the selected instance, or its record has the version of the command
- **THEN** `desktop.version` reports `pass`

#### Scenario: Different version
- **WHEN** the record of the desktop app has the version `0.20.0` and a `0.21.0` command runs `mission-control doctor`
- **THEN** `desktop.version` reports `warn` with both versions, and this check alone does not cause the exit code 1

#### Scenario: Interrupted installation
- **WHEN** an installation of the desktop app was interrupted and a user runs `mission-control doctor`
- **THEN** the command does not complete and does not undo the installation

### Requirement: Doctor instance repair
WHEN a user runs `mission-control doctor --fix`, the command SHALL request an idle stop of the selected server only when the server has the same implementation, is older and reports its active work, SHALL remove abandoned runtime files only while it holds the lock of the instance, and SHALL write the checks of the condition after the repair.

#### Scenario: Older idle server
- **WHEN** an idle `0.20.0` server that reports its active work runs and a `0.21.0` command runs `mission-control doctor --fix`
- **THEN** the server ends, `instance.server` reports `pass`, `repair/auto-fix` names the stop, and the command exits with 0 when no other check fails

#### Scenario: Older server with active work
- **WHEN** an older server runs one agent turn and a user runs `mission-control doctor --fix`
- **THEN** the turn and the server continue, `instance.server` stays `warn`, and the result says that one turn runs and names `mission-control stop`

#### Scenario: Older server that does not report its active work
- **WHEN** the server is a release without active work in its status and a user runs `mission-control doctor --fix`
- **THEN** the server continues, and the result says that active work is unknown and names `mission-control stop`

#### Scenario: Files of a server that was killed
- **WHEN** no process holds the lock, and the folder has `server.json`, `server.json.new-1` and an `mcp-*.json` file
- **THEN** the command takes the lock, removes these files, and `instance.files` reports `pass`

#### Scenario: Server starts during the repair
- **WHEN** a different process takes the lock before the command can take it
- **THEN** the command removes no file and reports the repair as not done

#### Scenario: Second repair
- **WHEN** a user runs `mission-control doctor --fix` again after a successful repair
- **THEN** the command changes nothing

### Requirement: Limits of the doctor instance repair
WHILE `mission-control doctor --fix` repairs an instance, with or without `--force`, the command SHALL use no network except the local control address of the instance, SHALL NOT change user data or the desktop app, and SHALL NOT stop a server that is newer, that has an unknown order or that has a different implementation.

#### Scenario: Newer server with force
- **WHEN** a `0.22.0` server runs and a `0.21.0` command runs `mission-control doctor --fix --force`
- **THEN** the server continues and `instance.server` stays `warn`

#### Scenario: Different implementation
- **WHEN** the server reports an implementation other than `moonbit` and a lower version, and a user runs `mission-control doctor --fix`
- **THEN** the server continues, and the result names its implementation

#### Scenario: Damaged user data
- **WHEN** `projects.toml` is damaged, the desktop app is older, and a user runs `mission-control doctor --fix`
- **THEN** both stay the same, `instance.files` stays `fail`, `desktop.version` stays `warn`, and the command exits with 1
