# Spec Delta

## ADDED Requirements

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
