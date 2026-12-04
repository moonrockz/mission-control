# cli/desktop-install Specification

## Purpose
Let a person who has the `mission-control` command get the desktop app and keep it new, without a clone of the repository, a compiler or administrator rights.

```console
$ mission-control desktop install
Installed Mission Control 0.6.0 for the instance stable.
To open it: mission-control desktop
```

## Requirements

### Requirement: Install command
WHEN a user runs `mission-control desktop install` and no app is installed for the instance, the command SHALL install the app of the newest release, SHALL print its version and the command that opens it, and SHALL exit with 0.

#### Scenario: First installation
- **WHEN** a user runs `mission-control desktop install` on a machine without the app, and then `mission-control desktop`
- **THEN** the first command exits with 0, and the second one opens the window

#### Scenario: One app for all instances
- **WHEN** only the app of the instance `stable` is installed, and a user runs `mission-control desktop --instance review-42`
- **THEN** that app opens the window of the instance `review-42`

### Requirement: Install with an app that is there
WHEN a user runs `desktop install` without `--version` and without `--from`, and an app is installed for the instance, the command SHALL change nothing, SHALL print the installed version and SHALL exit with 0. WHERE a newer release exists, the command SHALL name `mission-control desktop update`.

#### Scenario: Older app
- **WHEN** the app 0.6.0 is installed, the newest release is 0.7.0 and a user runs `mission-control desktop install`
- **THEN** the command prints both versions and `mission-control desktop update`, and the app stays at 0.6.0

### Requirement: Update command
WHEN a user runs `mission-control desktop update`, the command SHALL replace the installed app with the app of the newest release when that release is newer. IF the installed app is the newest one, THEN the command SHALL say so and SHALL exit with 0. The command SHALL accept `upgrade` as another name of `update`.

#### Scenario: New release
- **WHEN** the app 0.6.0 is installed, the newest release is 0.7.0 and a user runs `mission-control desktop update`
- **THEN** the command prints 0.6.0 and 0.7.0 and exits with 0, and the app has the version 0.7.0

#### Scenario: Newest app
- **WHEN** the newest release is installed and a user runs `mission-control desktop upgrade`
- **THEN** the command says that the app is the newest one, downloads no archive and exits with 0

#### Scenario: App from the repository
- **WHEN** the installed app does not say its version, and a user runs `mission-control desktop update`
- **THEN** the command installs the newest release

### Requirement: Update without an app
IF no app is installed for the instance, THEN the command `desktop update` SHALL say so, SHALL name `mission-control desktop install` and SHALL exit with 1.

#### Scenario: No app
- **WHEN** a user runs `mission-control desktop update` on a machine without the app
- **THEN** the command names `mission-control desktop install` and exits with 1

### Requirement: Selected version
WHERE a user gives `--version` to `desktop install`, the command SHALL install the app of that version, also when another version is installed. IF the source has no app of that version, THEN the command SHALL name the version and the source and SHALL exit with 1.

#### Scenario: Older version
- **WHEN** the app 0.7.0 is installed and a user runs `mission-control desktop install --version 0.6.0`
- **THEN** the app has the version 0.6.0

#### Scenario: Not a version
- **WHEN** a user runs `mission-control desktop install --version new`
- **THEN** the command prints a usage message that names `new` and exits with 2

### Requirement: Fixed version
WHERE the setting `desktop.version` has a version, the commands `desktop install` and `desktop update` SHALL use that version as the newest release, and the option `--version` SHALL win over the setting.

#### Scenario: Version of a team
- **WHEN** `desktop.version` is `0.6.0`, the app 0.5.1 is installed, the newest release is 0.7.0 and a user runs `mission-control desktop update`
- **THEN** the app has the version 0.6.0

### Requirement: Installation from a folder
WHERE a user gives `--from FOLDER` to `desktop install`, the command SHALL install the app from that folder, SHALL use no network, and SHALL replace an app that is there.

#### Scenario: No network
- **WHEN** a folder has the files of a release, the machine has no network and a user runs `mission-control desktop install --from FOLDER`
- **THEN** the command installs the app and exits with 0

### Requirement: App for one instance
WHERE a user gives `--instance`, the commands `desktop install` and `desktop update` SHALL change the app of that instance only.

#### Scenario: Second app
- **WHEN** the instance `stable` has the app 0.6.0 and a user runs `mission-control desktop install --instance review-42 --version 0.7.0`
- **THEN** the instance `review-42` has the app 0.7.0, and `stable` has the app 0.6.0

### Requirement: App that runs
IF the app that the command must replace runs, THEN the command SHALL download no archive, SHALL change nothing, SHALL name the commands that show and stop its servers, and SHALL exit with 1.

#### Scenario: Update with an open window
- **WHEN** the window of the app is open, a newer release exists and a user runs `mission-control desktop update`
- **THEN** the command names `mission-control status` and `mission-control stop`, downloads no archive and exits with 1, and the window continues

#### Scenario: Start during the download
- **WHEN** a user opens the app while the command downloads the new one
- **THEN** the command exits with 1, and the old app stays

### Requirement: Old app after a failure
IF an installation or an update fails or the user stops it, THEN the installed app SHALL stay complete and SHALL open. The next run SHALL remove the files that the failed run left.

#### Scenario: Network ends
- **WHEN** the network ends during the download of an update
- **THEN** the command names the file and the cause and exits with 1, and `mission-control desktop` opens the old app

#### Scenario: Stop with Ctrl+C
- **WHEN** a user stops `mission-control desktop update` with Ctrl+C and runs it again
- **THEN** the second run installs the new app, and no file of the first run is left

### Requirement: Two runs at the same time
IF another run changes the app of the same instance, THEN the command SHALL say so, SHALL change nothing and SHALL exit with 1.

#### Scenario: Second terminal
- **WHEN** `mission-control desktop update` runs and a user runs it again in a second terminal
- **THEN** the second run exits with 1, and the first run completes

### Requirement: Machine without an app
IF the releases have no app for the operating system and the processor of the machine, THEN the command SHALL name both, SHALL name `mission-control web` and SHALL exit with 1. WHERE the machine has Windows on arm64, the command SHALL install the app for Windows x64.

#### Scenario: Linux on arm64
- **WHEN** a user runs `mission-control desktop install` on Linux arm64
- **THEN** the command names `linux-arm64` and `mission-control web` and exits with 1

#### Scenario: Mac with an Intel processor
- **WHEN** a user runs `mission-control desktop install` on a Mac with an Intel processor
- **THEN** the command names `darwin-x64` and `mission-control web` and exits with 1

### Requirement: Progress
WHILE the command downloads an archive and standard error is a terminal, the command SHALL show the file, the bytes that it has and the size of the file. WHILE standard error is not a terminal, the command SHALL write one line for each archive.

#### Scenario: Output in a file
- **WHEN** a script writes standard error of `mission-control desktop install` to a file
- **THEN** the file has one line for each archive, and no control characters

### Requirement: Command older than the app
WHEN the command installs an app that is newer than the command, the command SHALL print both versions and SHALL exit with 0.

#### Scenario: Old command
- **WHEN** the command 0.6.0 installs the app 0.7.0
- **THEN** the output has 0.6.0 and 0.7.0, and the command exits with 0
