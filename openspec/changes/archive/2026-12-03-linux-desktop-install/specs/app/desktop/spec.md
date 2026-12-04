# app/desktop

## ADDED Requirements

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

### Requirement: Shared engine on Linux
The apps that the task installed on Linux SHALL share one copy of each version of the Chromium engine, and the copy SHALL have no debug data. WHEN an installation is complete, the task SHALL remove each copy that no installed app uses.

#### Scenario: Second instance
- **WHEN** the app of the instance `dev` is installed, and a user installs the app of the instance `review-42` with the same version of Proton
- **THEN** both apps use one copy of the engine, and both windows can be open at the same time

#### Scenario: New version of the engine
- **WHEN** the instances `dev` and `review-42` use one engine, and a user installs `dev` with a version of Proton that has another engine
- **THEN** `review-42` keeps its engine, and the task removes that engine after the user also installs `review-42` again

### Requirement: Application menu on Linux
WHEN the task installs the app on Linux and the base folder is the default one, the task SHALL write an entry with the name of the instance and the Mission Control icon for the application menu. IF `MISSION_CONTROL_HOME` gives another base folder, THEN the task SHALL NOT write an entry.

#### Scenario: Start from the menu
- **WHEN** a user installs the app of the instance `dev` on Linux and selects `Mission Control (dev)` in the application menu
- **THEN** the window of the instance `dev` opens, and the desktop shows it with the Mission Control icon

#### Scenario: Trial folder
- **WHEN** `MISSION_CONTROL_HOME` has the path of a trial folder, and a user installs the app on Linux
- **THEN** the application menu does not change

## MODIFIED Requirements

### Requirement: Keyboard in the window
WHEN the desktop window gets the focus, the app SHALL give the keyboard to the page, also when the pointer is not over the window.

#### Scenario: Palette without the pointer
- **WHEN** the window has the focus, the pointer is outside of it and the user presses Ctrl+K on Linux
- **THEN** the command palette opens

#### Scenario: Start on another workspace
- **WHEN** the window opens on a workspace that is not visible on Linux, the desktop shows that workspace and the user presses Ctrl+K
- **THEN** the command palette opens
