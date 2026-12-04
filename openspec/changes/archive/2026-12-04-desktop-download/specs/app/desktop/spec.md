# Spec Delta

## ADDED Requirements

### Requirement: Start menu on Windows
WHEN the app is installed on Windows and the base folder is the default one, the installation SHALL write a shortcut with the Mission Control icon to the Start menu of the user. The name SHALL be `Mission Control` for the instance of the channel, and `Mission Control (<instance>)` for each other instance.

#### Scenario: Start from the menu
- **WHEN** a user installs the app on Windows and opens `Mission Control` in the Start menu
- **THEN** the window of the instance `stable` opens, and no console window opens

#### Scenario: Update
- **WHEN** a user updates the app
- **THEN** the Start menu has one entry for it, and the entry opens the new app

### Requirement: Applications folder on macOS
WHEN the app is installed on macOS and the base folder is the default one, the installation SHALL put the app into the folder `Applications` of the user. The name SHALL be `Mission Control` for the instance of the channel, and `Mission Control (<instance>)` for each other instance.

#### Scenario: Start with Spotlight
- **WHEN** a user installs the app on macOS, searches for `Mission Control` with Spotlight and opens the result from the folder `Applications` of the user
- **THEN** the window of the instance `stable` opens

#### Scenario: Other app with this name
- **WHEN** the folder has an app `Mission Control` that Mission Control did not install
- **THEN** the installation names the path, changes nothing and fails

#### Scenario: Two apps
- **WHEN** a user installs the app of the instance `stable` and the app of the instance `dev`, and opens both from the folder
- **THEN** one window shows the instance `stable`, and the other one shows the instance `dev`

### Requirement: Other name of the app on macOS
WHEN a user gives the app another name on macOS and opens it, the app SHALL open its window.

#### Scenario: New name in the Finder
- **WHEN** a user changes the name of `Mission Control` to `MC` in the folder `Applications` and opens it
- **THEN** the window of the instance `stable` opens

### Requirement: Trial folder
IF `MISSION_CONTROL_HOME` gives another base folder, THEN the installation SHALL put the app only below that folder, and SHALL change no menu and no folder for applications.

#### Scenario: Trial on Windows
- **WHEN** `MISSION_CONTROL_HOME` has the path of a trial folder, and a user installs the app on Windows
- **THEN** the Start menu does not change

### Requirement: App without a paid signature
WHEN the command installed the app on macOS, the first start of the app SHALL show no message of the operating system that blocks the app.

#### Scenario: First start on macOS
- **WHEN** a user installs the app with `mission-control desktop install` on macOS and opens it
- **THEN** the window opens, and the user changes no security setting

## MODIFIED Requirements

### Requirement: Instance of an installed app
An installed desktop app SHALL have a file that names the instance that it was installed for, next to the app, or on macOS in the app. WHERE an app has no such file, the app SHALL open the instance of its channel. IF the file has no valid instance name, THEN the app SHALL show a message that names the file and SHALL NOT open another instance.

#### Scenario: App from the repository
- **WHEN** a user installs the app with `mise run desktop:install` and opens it with a double-click
- **THEN** the window shows the instance `dev`

#### Scenario: App of a release
- **WHEN** a user installs the app of a release without `--instance` and opens it with a double-click
- **THEN** the window shows the instance `stable`

### Requirement: Installation on Linux
WHEN a user runs `mise run desktop:install` on Linux x64, the task SHALL build the app and install it for the instance, so that `mission-control desktop` opens it. IF a step fails, THEN the task SHALL keep the installed app.

#### Scenario: First installation
- **WHEN** a user runs `mise run desktop:install` on Linux x64, and then `mission-control desktop --instance dev`
- **THEN** a window shows the UI of the instance `dev`

#### Scenario: The app runs
- **WHEN** the app of the instance `dev` runs on Linux, and a user runs `mise run desktop:install`
- **THEN** the task stops with exit code 1, names the folder of the app and changes nothing

#### Scenario: Missing tool
- **WHEN** the machine has no `strip`, and a user runs `mise run desktop:install`
- **THEN** the task stops with exit code 1 before the build and names the tool

#### Scenario: App of a release
- **WHEN** a user runs `mission-control desktop install` on Linux x64 on a machine without `strip` and without a compiler
- **THEN** the command installs the app, and `mission-control desktop` opens it

### Requirement: Shared engine on Linux
The apps that are installed on Linux SHALL share one copy of each version of the Chromium engine, and the copy SHALL have no debug data. WHEN an installation is complete, the installation SHALL remove each copy that no installed app uses.

#### Scenario: Second instance
- **WHEN** the app of the instance `dev` is installed, and a user installs the app of the instance `review-42` with the same version of Proton
- **THEN** both apps use one copy of the engine, and both windows can be open at the same time

#### Scenario: New version of the engine
- **WHEN** the instances `dev` and `review-42` use one engine, and a user installs `dev` with a version of Proton that has another engine
- **THEN** `review-42` keeps its engine, and the installation removes that engine after the user also installs `review-42` again

### Requirement: Application menu on Linux
WHEN the app is installed on Linux and the base folder is the default one, the installation SHALL write an entry with the name of the instance and the Mission Control icon for the application menu. IF `MISSION_CONTROL_HOME` gives another base folder, THEN the installation SHALL NOT write an entry.

#### Scenario: Start from the menu
- **WHEN** a user installs the app of the instance `dev` on Linux and selects `Mission Control (dev)` in the application menu
- **THEN** the window of the instance `dev` opens, and the desktop shows it with the Mission Control icon

#### Scenario: Trial folder
- **WHEN** `MISSION_CONTROL_HOME` has the path of a trial folder, and a user installs the app on Linux
- **THEN** the application menu does not change
