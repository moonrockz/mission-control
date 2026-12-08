# tooling/release Specification

## Purpose
Make the build and release scripts parse their inputs and classify failures once, as typed values, so that a typo or an unexpected text cannot change what a release does.

## Requirements

### Requirement: Release inputs
The release script SHALL parse the GitHub event, the dry-run flag and the ref once into a run trigger (pull request, dry run or push) and a git ref (a branch or a version tag), and SHALL stop with a typed error that names an event or a ref type that it does not know.

#### Scenario: Unknown event
- **WHEN** the release plan runs with the event `pull-request`
- **THEN** the script stops with an error that names `pull-request`, and plans no release

### Requirement: Build targets
The build, test and distribution scripts SHALL parse each target argument into a backend (`wasm`, `wasm-gc`, `js` or `native`) or a distribution target, and SHALL stop with a usage error for any other text before they run a build.

#### Scenario: Misspelled target
- **WHEN** a user runs `mise run test -- jss`
- **THEN** the script stops with a usage error that names `jss`, and runs no test

### Requirement: Failure classes
The publish and release scripts SHALL classify a failed command once into refused, conflict, transient, already published or other, from one table, and SHALL retry only transient failures.

#### Scenario: Same table in both scripts
- **WHEN** the publish and the release script classify the same output
- **THEN** both give the same class

### Requirement: Script exit codes
Every task script SHALL exit with 0 for success, 1 for a failure and 2 for a usage error.

#### Scenario: Usage error
- **WHEN** a user runs `moonx scripts/versions.mbtx` with no arguments
- **THEN** the script prints its usage and exits with 2

### Requirement: Release facts
The release script SHALL read whether the commit is on main and the state of the GitHub release (missing, incomplete or complete) as typed values, and SHALL skip only a version whose release is complete.

#### Scenario: Draft release
- **WHEN** the GitHub release of the version is a draft with every asset
- **THEN** the plan releases the version

### Requirement: Typed script errors
The version and credentials scripts SHALL give each error as a typed case, and SHALL print the message of that case.

#### Scenario: No version line
- **WHEN** the root `moon.mod` has no version line
- **THEN** the version check fails with the message `The root moon.mod has no version line.`

### Requirement: Whole breaking change notes
WHEN a commit body wraps a `BREAKING CHANGE:` footer at a line that starts with `Type::name` or `owner/module:`, the changelog SHALL show the whole footer.

#### Scenario: Wrapped footer
- **WHEN** a footer line ends with `use OpenSpecProfile() or` and the next line starts with `OpenSpecProfile::of_tree.`
- **THEN** the breaking change note ends with `OpenSpecProfile::of_tree.`

### Requirement: Shared version scope
The version script SHALL require the root version for every workspace module except `moonrockz/mission-control-tools`, and SHALL NOT change the tools version when it sets the workspace version.

#### Scenario: Tools version differs
- **WHEN** the root `moon.mod` is 0.1.0 and `apps/tools/moon.mod` is 0.3.0
- **THEN** `mise run validate:versions` passes when every other module and sibling import is 0.1.0

### Requirement: Separate release workflows
The main Release workflow SHALL NOT build, tag or publish the tools CLI, and its tag filter SHALL NOT match a `tools-v` tag.

#### Scenario: Tools tag push
- **WHEN** the tag `tools-v0.1.0` is pushed
- **THEN** the main Release workflow does not start

### Requirement: Desktop app version
The version script SHALL require the root version for the module `apps/desktop-host` and its sibling imports, and SHALL set that version with the workspace version, although the module is not a workspace member.

#### Scenario: Desktop app has an old version
- **WHEN** the root `moon.mod` is 0.5.0 and `apps/desktop-host/moon.mod` is 0.4.0
- **THEN** `mise run validate:versions` fails and names `apps/desktop-host/moon.mod`

### Requirement: UI bundle check
The validation task SHALL build the web UI and SHALL fail when the bundle in the server package is not equal to the new build. WHEN the release script sets a version, the script SHALL write the bundle again.

#### Scenario: Old bundle
- **WHEN** a change to `apps/web` does not include a new bundle
- **THEN** `mise run validate` fails and names `mise run web:bundle`

### Requirement: Release files of the desktop app
WHEN the Release workflow releases a version, the GitHub release SHALL have `desktop.json` and the archives of the app and of the engine for each platform of the app. The workflow SHALL NOT mark the release as complete without one of these files.

#### Scenario: One build fails
- **WHEN** the build of the app for `darwin-arm64` fails
- **THEN** the workflow creates no release, and "Re-run failed jobs" continues the release after the cause is gone

#### Scenario: Release without the app
- **WHEN** the GitHub release of the newest version has no `desktop.json`
- **THEN** `mise run release:status` fails and names the file

### Requirement: Check of the desktop app before a release
WHEN the files of the desktop app are built, the workflow SHALL install the app of each platform from these files with the command of the release, on a machine that did not build it, and SHALL check that the server of the app answers with the version of the release. IF a check fails, THEN the workflow SHALL publish nothing.

#### Scenario: File that is missing in an archive
- **WHEN** an archive of the app does not have its program
- **THEN** the check of this platform fails, and the workflow publishes nothing

### Requirement: Command that can make an encrypted connection
The command in the release archive of each platform of the app SHALL make encrypted connections to GitHub. WHEN the release files are built, the workflow SHALL check this with a request to GitHub from the command of each of these platforms. IF a check fails, THEN the workflow SHALL publish nothing.

#### Scenario: Command that cannot load OpenSSL
- **WHEN** `mission-control-linux-x64.tar.gz` has a static command, which cannot load OpenSSL
- **THEN** the check of `linux-x64` fails, and the workflow publishes nothing

### Requirement: Commands for Linux x64
WHEN the Release workflow releases a version, the GitHub release SHALL have `mission-control-linux-x64.tar.gz` with a command for glibc 2.31 and later, and `mission-control-linux-x64-musl.tar.gz` with a static command.

#### Scenario: Linux without glibc
- **WHEN** a user starts the command of `mission-control-linux-x64-musl.tar.gz` on Alpine
- **THEN** the command starts, and needs no library of the system

### Requirement: Desktop builds of a pull request
WHEN a pull request changes the desktop app, its installation or the release files, the workflow SHALL build and check the app of each platform one time for each different code of the pull request (see `tooling/ci`), and SHALL publish nothing.

#### Scenario: Change of the docs
- **WHEN** a pull request changes only files in `docs/`
- **THEN** the workflow does not build the app

#### Scenario: Same code again
- **WHEN** the builds and the checks of the app passed for a pull request, and the next push only ticks a task
- **THEN** the workflow does not build the app again

### Requirement: Separate build for each binary
WHEN CI or the Release workflow builds the release files, the workflow SHALL build each native binary in its own job, without a wait for another binary, and SHALL pack the release files only after each binary is built.

#### Scenario: Windows build that takes long
- **WHEN** the build of `windows-x64` takes longer than the other builds
- **THEN** the other binaries are built at the same time, and only the pack job waits for it

#### Scenario: Failed build of one binary
- **WHEN** the build of `darwin-x64` fails, and a person runs the failed jobs again
- **THEN** the workflow builds only `darwin-x64` again, and packs the same files of the other binaries

### Requirement: Build of one binary
WHEN a person or a workflow names a target, the distribution script SHALL build the binary of only this target. IF the target has no build of its own, or the machine cannot build it, THEN the distribution script SHALL build nothing and SHALL name the reason.

#### Scenario: Static command for Linux
- **WHEN** a person builds the binary of `linux-x64-musl`
- **THEN** the script makes the static program, and does not build the one with glibc

#### Scenario: Windows on ARM
- **WHEN** a person builds the binary of `windows-arm64`
- **THEN** the script stops with a usage error that says that the archive has the program of `windows-x64`

#### Scenario: Windows binary on Linux
- **WHEN** a person builds the binary of `windows-x64` on Linux
- **THEN** the script fails and says that it needs a Windows machine

### Requirement: Complete set of binaries
IF a binary of the release is missing, THEN the distribution script SHALL fail before it writes a release file, and SHALL name the target.

#### Scenario: Missing artifact
- **WHEN** the pack step runs without the binary of `linux-arm64`
- **THEN** the script fails and names `linux-arm64`, and it writes no file to `dist/`

### Requirement: Command for Windows on ARM
WHEN the Release workflow releases a version after 0.6.0, the GitHub release SHALL have `mission-control-windows-arm64.zip` with a command that starts on Windows on ARM. WHEN the release files are built, the workflow SHALL start this command on a machine with Windows on ARM. IF the command does not start, THEN the workflow SHALL publish nothing.

#### Scenario: Installation with mise
- **WHEN** a user on Windows on ARM runs `mise use -g github:moonrockz/mission-control`
- **THEN** mise installs `mission-control-windows-arm64.zip`, and `mission-control version` gives the version of the release

#### Scenario: Release before this file
- **WHEN** a maintainer runs `mise run release:status` and the newest release is v0.6.0
- **THEN** the check does not ask for `mission-control-windows-arm64.zip`

### Requirement: Publish list has each imported workspace module
The publish list SHALL have each module of the workspace that a module of the list imports, at a position before the module that imports it. IF a module of the list imports a module of the workspace that is not in the list or that comes after it, THEN the tests of the publish script SHALL fail and SHALL name the two modules.

#### Scenario: An imported module is not in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/numerics` is a member of the workspace, `moonrockz/rego` imports it, and no copy of the list has `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which is not in the list

#### Scenario: An imported module comes later in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/rego` comes before `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which comes later

#### Scenario: A module outside the workspace is not necessary in the list
- **WHEN** the tests of the publish script run the check with a fixture in which a module of the list imports `moonbitlang/x`, which is not a member of the workspace
- **THEN** the check reports nothing for that import

#### Scenario: The lists of the repository
- **WHEN** the tests of the publish script read `moon.work`, the `moon.mod` file of each member and the publish list
- **THEN** the check reports nothing
