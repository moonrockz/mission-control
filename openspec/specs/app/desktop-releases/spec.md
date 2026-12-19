# app/desktop-releases Specification

## Purpose
Define the files with which a release gives the desktop app to a machine, so that a download is complete and correct, an update is small, and another program can give the files or the installation in its own way.

## Requirements

### Requirement: List of a release
Each release of the app SHALL have a file `desktop.json` with the version, the version of the list format, and for each platform the name, the size and the SHA-256 of each archive and the ID of the engine. The platforms SHALL be `windows-x64`, `darwin-arm64` and `linux-x64`.

#### Scenario: List of a Windows app
- **WHEN** a program reads `desktop.json` of the release 0.6.0
- **THEN** the entry `windows-x64` has one archive for the app and one for the engine, each with its size and its SHA-256

### Requirement: Newer list format
IF the list has a format that the command does not know, THEN the command SHALL say that it is too old for this release, SHALL name its own version and SHALL exit with 1.

#### Scenario: Future release
- **WHEN** the list has the format 2 and the command knows only the format 1
- **THEN** the command says that a newer `mission-control` is necessary, changes nothing and exits with 1

### Requirement: Check of each archive
The installation SHALL compare the size and the SHA-256 of each archive with the list before it unpacks the archive. IF one of them is different, THEN the installation SHALL remove the archive, SHALL name it and SHALL fail.

#### Scenario: Damaged archive
- **WHEN** one byte of an archive is different
- **THEN** the installation fails and names the archive, and no file of the archive is unpacked

#### Scenario: Other source
- **WHEN** another program gives its own source of the files, and the source sends a wrong archive
- **THEN** the installation also fails

### Requirement: Engine that stays
WHEN the installed app has the engine that the new release needs, the update SHALL download only the archive of the app. The new app SHALL be complete without the files of the old one.

#### Scenario: Same engine
- **WHEN** the releases 0.6.0 and 0.6.1 have the same engine, and a user updates from 0.6.0 to 0.6.1
- **THEN** the command downloads only the archive of the app

#### Scenario: New engine
- **WHEN** the release 0.7.0 has another engine than the installed app
- **THEN** the command downloads both archives

### Requirement: Source of the app
WHERE the setting `desktop.source` has the address of a mirror, the command SHALL get the list and the archives from the mirror. WHERE no setting gives a source, the command SHALL get them from the GitHub releases of Mission Control. The newest release of a mirror SHALL be in its folder `latest`, and the version X.Y.Z in its folder `vX.Y.Z`.

#### Scenario: Mirror
- **WHEN** `desktop.source` is `https://mirror.example.com/mission-control` and a user runs `mission-control desktop install`
- **THEN** the command reads `https://mirror.example.com/mission-control/latest/desktop.json`, and connects to no other host

### Requirement: Other sources
The module of the desktop app SHALL have a public trait for the source of the files. An implementation SHALL give the list of a release and the bytes of an archive, and SHALL need no other part of the installation.

#### Scenario: Source in memory
- **WHEN** a test gives a source that has a release in memory
- **THEN** the installation of the command installs that release

### Requirement: Other providers
The module of the desktop app SHALL have a public trait for the installation of the app. An implementation SHALL say which app is installed and which release is available, and SHALL install a release. The commands `desktop install` and `desktop update` SHALL use only this trait.

#### Scenario: Provider without a download
- **WHEN** a test gives a provider that installs the app without a source, and runs `desktop update`
- **THEN** the command gives the same messages, records and exit codes as with the provider of the command

### Requirement: Steps of an installation
WHILE a provider installs a release, the provider SHALL report each step, the archive that it downloads, and the bytes that it has.

#### Scenario: Report for a progress bar
- **WHEN** a program gives a function for the reports and installs a release
- **THEN** the function gets the start of each download, the bytes in rising order, and the end of the installation

### Requirement: Install from a channel
WHERE a user gives `--channel insiders` or `--channel dev`, the install command SHALL get the newest build of that channel that has files for the platform and no failed check, and SHALL install it next to the app of the stable channel. The command SHALL print the build and the checks that did not run before it starts the download.

#### Scenario: Insiders next to stable
- **WHEN** a user with the stable app runs `mission-control desktop install --channel insiders`
- **THEN** the insiders app is installed, and the stable app does not change

#### Scenario: Platform that is not ready
- **WHEN** `insiders-42` has no macOS app and `insiders-41` has one
- **THEN** the command on macOS installs `insiders-41` and says that `insiders-42` is not ready for macOS

#### Scenario: Channel without a build
- **WHEN** the channel `dev` has no build
- **THEN** the command says so and changes nothing

### Requirement: Update of a channel
WHEN a user updates an app of a fast-track channel, the update command SHALL compare the number of the build and SHALL stay on the same channel. The default of both commands SHALL stay the stable release. The installer SHALL record the channel, number and commit for fast-track installations, read earlier stable records, reject a conflicting stable instance, and allow rollback to a lower good build after failure.

#### Scenario: Newer build of the same version
- **WHEN** the installed build is `insiders-42`, the newest one is `insiders-43` and both have the version 0.19.0
- **THEN** the update installs `insiders-43`

#### Scenario: Update with no option
- **WHEN** a user runs `mission-control desktop update` for the stable app
- **THEN** the command looks only at the stable releases
