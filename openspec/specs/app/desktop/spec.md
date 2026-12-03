# app/desktop Specification

## Purpose
Give people a Mission Control window that they can open with a double-click or from the terminal, with the same server and the same UI as the browser.

## Requirements

### Requirement: Desktop window
WHEN the desktop app starts, the app SHALL find or start the server of its instance and SHALL open one window with the UI of that server. The app SHALL NOT need the CLI.

#### Scenario: Double-click
- **WHEN** a user opens the desktop app with a double-click on a machine without the CLI, and no server runs
- **THEN** a window shows the UI, and the server continues after the user closes the window

### Requirement: Server outside the window process
The desktop app SHALL run the server in a separate process from the window.

#### Scenario: User moves the window
- **WHEN** a user moves or resizes the window for 30 seconds
- **THEN** a browser view of the same instance stays connected

### Requirement: One window for each instance
WHEN a user opens the desktop app of an instance that already has a window, the app SHALL bring that window to the front and SHALL NOT open a second one. WHERE the user gives a folder, that window SHALL also open the project.

#### Scenario: Second start with a folder
- **WHEN** a window is open and the user runs `mission-control desktop .` in `/code/docs`
- **THEN** the window comes to the front and shows the project `docs`

#### Scenario: Second start before the page is ready
- **WHEN** a user opens the app, and runs `mission-control desktop .` in `/code/docs` before the window shows its page
- **THEN** the same window shows the project `docs` when its page connects

### Requirement: Start after a close
WHEN a user opens the desktop app while an earlier window of the same instance closes, the app SHALL open a new window and SHALL NOT show an error.

#### Scenario: Close and open again
- **WHEN** a user closes the window and opens the app again at once
- **THEN** a new window opens

### Requirement: Window without a server
IF the server of a window ended, THEN the next start of the desktop app SHALL start a server and SHALL replace that window with a window of the new server.

#### Scenario: Stop with an open window
- **WHEN** a window is open, the user runs `mission-control stop` and opens the app again
- **THEN** one window is open, and it shows `Connected`

### Requirement: Folder dialog
WHERE the view is a desktop window, the UI SHALL have a `Browse…` control that opens the folder dialog of the operating system and writes the path that the user selects into the path field.

#### Scenario: Select a folder
- **WHEN** a user selects `Browse…` in the window and selects the folder `/code/docs`
- **THEN** the path field has `/code/docs`

#### Scenario: Browser
- **WHEN** a user opens the dialog that adds a project in a browser
- **THEN** the dialog has no `Browse…` control

### Requirement: Instance of an installed app
An installed desktop app SHALL have a file next to it that names the instance that it was installed for. IF the file has no valid instance name, THEN the app SHALL show a message that names the file and SHALL NOT open another instance.

#### Scenario: App from the repository
- **WHEN** a user installs the app with `mise run desktop:install` and opens it with a double-click
- **THEN** the window shows the instance `dev`

### Requirement: App icon
The packaged desktop app SHALL have the Mission Control icon. WHEN the app opens a window on Windows, the app SHALL give the window the same icon, for the title bar and the taskbar. WHERE the app runs on macOS, its icon SHALL be a rounded square of the Apple icon grid. WHERE the app runs on Linux, the class and the icon name of its windows SHALL be the identifier of the app for the instance.

#### Scenario: Window on Windows
- **WHEN** a user opens the installed app on Windows
- **THEN** the title bar and the taskbar show the Mission Control icon

#### Scenario: App on macOS
- **WHEN** a user installs the app on macOS
- **THEN** macOS shows the icon without a gray tile

#### Scenario: Window on Linux
- **WHEN** a user opens the window of the instance `dev` on Linux, and the icon theme has the icon `dev.moonrockz.mission-control.dev`
- **THEN** the window has this icon and the class `dev.moonrockz.mission-control.dev`

### Requirement: Keyboard in the window
WHEN the desktop window gets the focus, the app SHALL give the keyboard to the page, also when the pointer is not over the window.

#### Scenario: Palette without the pointer
- **WHEN** the window has the focus, the pointer is outside of it and the user presses Ctrl+K on Linux
- **THEN** the command palette opens

### Requirement: No console window
WHEN a user opens the installed desktop app on Windows, the app SHALL NOT show a console window.

#### Scenario: Double-click on Windows
- **WHEN** a user opens the installed app with a double-click on Windows
- **THEN** only the Mission Control window opens
