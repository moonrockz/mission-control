# app/ui Specification

## Purpose
Give the browser and the desktop window one screen with the same features, so that a person who cannot use the desktop app has the full product.

## Requirements

### Requirement: One UI
The browser and the desktop window SHALL show the same UI from the same server. The UI SHALL have each feature in both, except a feature that only a desktop window can have.

#### Scenario: Same list
- **WHEN** a user opens an instance in the browser and in the desktop window
- **THEN** both show the same projects in the same order

### Requirement: Primary sidebar
The UI SHALL show the projects in the primary sidebar on the left, with a control that adds a project, and SHALL show the name and the path of the open project in the main area.

#### Scenario: Open a project
- **WHEN** a user selects the project `research` in the primary sidebar
- **THEN** the primary sidebar marks `research`, and the main area shows its name and its path

#### Scenario: Empty list
- **WHEN** the project list is empty
- **THEN** the main area shows `Add a project to start`

### Requirement: Hide the primary sidebar
WHERE the window is wide, the UI SHALL have a control that hides the primary sidebar, and a control in the main area that shows it again. WHEN the user presses Ctrl+B, or Cmd+B on macOS, the UI SHALL do the same as the control. The UI SHALL keep the choice for the next page of the same browser. WHEN the primary sidebar changes, the UI SHALL NOT keep the focus on a hidden element. WHERE the window is small, the UI SHALL show the same content in a sheet.

#### Scenario: Control
- **WHEN** a user selects `Hide primary sidebar` in a wide window
- **THEN** the main area uses the space of the primary sidebar, and its control `Show primary sidebar` has the focus

#### Scenario: Shortcut in a dialog
- **WHEN** a dialog is open and a user presses Ctrl+B
- **THEN** the primary sidebar does not change

#### Scenario: Two open pages
- **WHEN** a user hides the primary sidebar in one of two open tabs
- **THEN** the other tab still shows it

#### Scenario: Next page of the same browser
- **WHEN** a user hides the primary sidebar and loads the page again
- **THEN** the primary sidebar is hidden

#### Scenario: Text that the UI does not know
- **WHEN** the browser kept no choice, or a text that is not a choice
- **THEN** the page shows the primary sidebar

#### Scenario: Small window
- **WHEN** a user hides the primary sidebar, makes the window small and opens the project list
- **THEN** the sheet shows the projects, and the shortcut does nothing

#### Scenario: Wide window again
- **WHEN** a user hides the primary sidebar, makes the window small and then wide again
- **THEN** the primary sidebar is hidden

### Requirement: Add by path
The UI SHALL let the user add a project with a text field for the path. IF the server refuses the path, THEN the UI SHALL show the message of the server next to the field and SHALL keep the text.

#### Scenario: Wrong path
- **WHEN** a user adds the path `/code/reserch`, which does not exist
- **THEN** the UI shows a message that names the path, and the field still has `/code/reserch`

### Requirement: Status bar
The UI SHALL show the state of the connection, the kind of the view (`Browser` or `Desktop`), and the version of the server. WHILE workspace preview surfaces run on local mockup data, the UI SHALL also show a `Mockup` indicator chip in the status bar.

#### Scenario: Connected browser
- **WHEN** a browser is connected to a 0.5.0 server
- **THEN** the bar shows `Connected`, `Browser`, and `0.5.0`

#### Scenario: Mockup preview indicator
- **WHEN** a user opens the UI while workspace surfaces use local mockup data
- **THEN** the status bar shows a `Mockup` indicator chip that identifies the preview surfaces

### Requirement: Instance name in the UI
WHILE the instance is not `stable`, the UI SHALL show the instance name in the status bar and in the title of the page.

#### Scenario: Nightly
- **WHEN** a user opens the instance `nightly`
- **THEN** the bar and the title contain `nightly`

### Requirement: Connection loss
WHEN the connection stops, the UI SHALL show `Reconnecting…` and SHALL try to connect at once, after 1, 2 and 5 seconds, and then each 5 seconds. WHEN the connection is back, the UI SHALL read the project list again. IF a connection stops before it was open for 5 seconds, THEN the UI SHALL count it as a failed try and SHALL wait for the next delay.

#### Scenario: Short loss
- **WHEN** the connection of a view stops and another view adds a project before the connection is back
- **THEN** the first view then shows `Connected` and the new project

#### Scenario: Server that drops each connection
- **WHEN** the server accepts each connection and stops it at once
- **THEN** the view waits 1, 2 and 5 seconds before its next tries, and then 5 seconds before each try

### Requirement: Hidden view
WHILE a view is hidden, the server SHALL keep its connection, also when the browser runs the timers of the page only one time each minute.

#### Scenario: Hidden window
- **WHEN** a user hides the desktop window for 5 minutes
- **THEN** `mission-control status` shows 1 view during the whole time

### Requirement: Server started again
IF the server refuses the session of a view after a restart, THEN the UI SHALL stop its tries and SHALL show how to open Mission Control again. The text SHALL name `mission-control web` in a browser and `mission-control desktop` in a desktop window. WHERE the instance is not `stable`, the command in the text SHALL have `--instance` and the name.

#### Scenario: Old tab
- **WHEN** a user stops the server, starts it again and looks at an old browser tab
- **THEN** the tab shows `Mission Control restarted. Run mission-control web to open it again.`

### Requirement: Stop from the UI
The UI SHALL have a control that stops Mission Control, and SHALL ask the user to confirm. WHEN the user confirms, each view SHALL say that Mission Control stopped and SHALL NOT try to connect.

#### Scenario: Stop in a browser
- **WHEN** a user selects `Stop Mission Control` in the browser and confirms
- **THEN** the server ends, and the page says that Mission Control stopped

#### Scenario: User does not confirm
- **WHEN** a user selects `Stop Mission Control` and then cancels
- **THEN** the server continues

### Requirement: Page icon
Each page that the server gives SHALL have the Mission Control icon as its icon, also a page for a browser without a session.

#### Scenario: Browser tab
- **WHEN** a user opens the UI in a browser
- **THEN** the tab shows the Mission Control icon

### Requirement: Light and dark
The UI SHALL default to the light or dark setting of the operating system and the `Moonrockz` color scheme. The UI SHALL let the user choose a color scheme (`Moonrockz`, `Minimal`, or `Warm Editorial`) and an appearance (`System`, `Light`, or `Dark`) in Settings or via a quick appearance control in the top bar, kept for the next page of the same browser.

#### Scenario: Dark setting
- **WHEN** the operating system uses the dark setting and no appearance override is stored
- **THEN** the UI has a dark background

#### Scenario: Switch color scheme and appearance
- **WHEN** a user selects `Warm Editorial` and `Light` in Settings and reloads the page
- **THEN** the UI loads with the `Warm Editorial` color scheme and a light background

#### Scenario: Quick appearance cycle from top bar
- **WHEN** a user activates the top-bar appearance toggle control
- **THEN** the UI cycles `System`, `Light`, and `Dark` appearance immediately and persists the new choice in browser storage

#### Scenario: Stored value that the UI does not know
- **WHEN** browser storage holds an unknown color scheme or appearance value
- **THEN** the UI falls back to `Moonrockz` and `System`

### Requirement: Accessible theme contrast
The UI SHALL maintain a contrast ratio of at least 4.5:1 between text and background on status badges, grade badges, and primary action buttons across every color scheme (`Moonrockz`, `Minimal`, and `Warm Editorial`) and both `Light` and `Dark` appearances.

#### Scenario: Badge and primary button contrast across themes
- **WHEN** the UI renders success badges, warning badges, grade badges, and primary buttons in `Moonrockz`, `Minimal`, and `Warm Editorial` under both `Light` and `Dark` appearances
- **THEN** every foreground-to-background text pairing achieves at least a 4.5:1 WCAG AA contrast ratio

### Requirement: Configurable brand identity
The UI SHALL display the Mission Control brand emblem and title in the primary sidebar header and mobile top bar, defaulting to the Moonrockz icon and `Mission Control`. The UI SHALL let the user customize the brand mark (`Moonrockz`, `Monogram`, `Emoji`, or uploaded `Custom Image`) and display title in Settings, keeping the choice in browser storage and falling back to defaults on invalid stored data.

#### Scenario: Customize brand mark and display title
- **WHEN** a user opens `Appearance & Branding` in Settings, chooses `Monogram` with `AC` and sets the display title to `Acme Control`, and reloads the page
- **THEN** the sidebar header displays the `AC` monogram badge and `Acme Control` title across reloads

#### Scenario: Open branding settings from the brand emblem
- **WHEN** a user selects the brand emblem in the primary sidebar header
- **THEN** the UI opens Settings directly on the `Appearance & Branding` section

#### Scenario: Reject invalid custom brand image data
- **WHEN** browser storage contains an untrusted or non-image brand URL
- **THEN** the UI ignores the invalid URL and falls back to the default Moonrockz brand icon
