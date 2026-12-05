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

### Requirement: Persistent code word wrap
The UI SHALL give each code viewer and code editor a word-wrap control that defaults to unwrapped lines (`NoWrap`). WHEN the user toggles word wrap, the UI SHALL update every code viewer immediately and SHALL keep the choice in browser storage for the next page of the same browser. IF browser storage holds an unknown word-wrap value, THEN the UI SHALL fall back to `NoWrap`.

#### Scenario: Toggle word wrap and reload
- **WHEN** a user activates the word-wrap toggle on a code viewer and reloads the page
- **THEN** code viewers stay wrapped after the reload

#### Scenario: Unknown stored word-wrap value
- **WHEN** browser storage holds an unrecognized word-wrap string
- **THEN** the UI loads with word wrap turned off

### Requirement: Fenced diagram rendering
WHEN the UI renders Markdown in Structured or Preview mode, the UI SHALL render fenced `mermaid`, `plantuml`, and `bpmn` blocks as SVG images encoded in `data:image/svg+xml` URIs, with an expandable source viewer and Copy control. IF a fenced diagram fails to parse or render, THEN the UI SHALL show a diagnostic notice and the syntax-highlighted source block instead of an empty frame.

#### Scenario: Render Mermaid and PlantUML blocks
- **WHEN** a specification or design document contains fenced `mermaid` and `plantuml` blocks in Structured or Preview mode
- **THEN** the UI displays rendered SVG images for both blocks and hides raw source inside an expandable disclosure

#### Scenario: Fallback on invalid diagram source
- **WHEN** a document contains an invalid fenced `mermaid` block
- **THEN** the UI shows a render error banner together with the syntax-highlighted source code

#### Scenario: Source mode keeps raw Markdown
- **WHEN** a user switches a document with fenced diagrams to `Source` reading mode
- **THEN** the UI shows line-numbered raw Markdown without rendered diagram cards

### Requirement: Interactive diagram zoom, pan, and lightbox
The UI SHALL frame each rendered diagram card to fit its container by default (`Fit`), SHALL give per-diagram zoom controls (`-`, range slider, `+`, `Fit`, and `100%`) clamped between 10% and 300% per document, and SHALL support mouse drag-to-pan and keyboard spatial navigation when zoomed. WHEN the user opens a diagram lightbox overlay, the UI SHALL provide Fullscreen and New Tab controls, and SHALL close the overlay on Escape, route or settings navigation, or terminal connection loss.

#### Scenario: Step zoom from Fit and pan inside lightbox
- **WHEN** a user opens a diagram lightbox, zooms in past the container width, drags the canvas, and presses `Home`, `0`, and `Escape`
- **THEN** the canvas scrolls during drag, returns to origin on `Home`, resets to `Fit` on `0`, and closes on `Escape`

#### Scenario: Open diagram in a CSP-isolated new tab
- **WHEN** a user activates `Open diagram in new tab` on a rendered diagram
- **THEN** the browser opens a standalone `blob:` HTML document with `Content-Security-Policy: default-src 'none'; img-src data:; style-src 'unsafe-inline'` displaying the diagram as an `<img>` element

#### Scenario: Close lightbox on server restart
- **WHEN** a diagram lightbox is open and the server connection ends (`Restarted` or `Stopped`)
- **THEN** the UI clears the lightbox overlay so the disconnected status and reconnect controls stay reachable

### Requirement: Structured specification narrative sections
WHEN the UI displays an OpenSpec specification in Structured Review mode, the UI SHALL render `Purpose` and other narrative sections (including any embedded fenced diagrams) alongside the requirement cards rather than omitting prose outside `## Requirements`.

#### Scenario: Display Purpose section with embedded diagram
- **WHEN** a user opens a Main Specification that contains a `## Purpose` section with a fenced `mermaid` diagram in Structured mode
- **THEN** the UI renders the `Purpose` section card and its SVG diagram above the requirement cards

### Requirement: Reusable vector icon catalog
The UI SHALL render navigation, workspace, and status icons from one shared vector asset catalog that inherits theme foreground colors and exposes decorative or labeled accessibility semantics.

#### Scenario: Decorative icon inside a labeled control
- **WHEN** the UI renders a button or badge that pairs a vector icon with text or an accessible label
- **THEN** the vector icon sets `aria-hidden="true"`, inherits `currentColor`, and comes from the shared vector asset catalog without raw path strings in the view

#### Scenario: Standalone icon requires an accessible label
- **WHEN** a view renders a standalone vector icon without adjacent visible text
- **THEN** the asset constructor requires a non-empty accessible label and emits `role="img"` with `aria-label`

### Requirement: Vector brand emblem fallback
WHEN the page provides no raster icon link for the default Moonrockz brand mark, the UI SHALL render a built-in Moonrockz vector emblem instead of plain text initials.

#### Scenario: Default brand mark without a page favicon link
- **WHEN** the UI mounts with the default Moonrockz brand mark and the page provides no icon link
- **THEN** the sidebar header and mobile bar display the built-in Moonrockz vector SVG emblem instead of plain text initials

#### Scenario: Default brand mark with a page favicon link
- **WHEN** the server page provides a raster icon link and the user keeps the default Moonrockz brand mark
- **THEN** the shell reads the icon URL once at startup and passes it as explicit data to the brand emblem component

### Requirement: Pure UI sub-package boundary
The web UI module SHALL keep pure domain, theme, asset, diagram, component, and view sub-packages free of browser JavaScript FFI and network transport imports, and SHALL isolate browser and server transport I/O in dedicated boundary sub-packages.

#### Scenario: Pure view and state sub-packages contain no browser FFI
- **WHEN** a contributor inspects the pure domain, theme, asset, diagram, component, and perspective view sub-packages
- **THEN** none of them declare JavaScript FFI bindings or import SignalR, HTTP, or direct DOM storage APIs

#### Scenario: Bundled server script parity
- **WHEN** a contributor builds the modularized web UI and runs the web bundle task
- **THEN** the build produces one browser script in the server UI bundle and passes unit, bundle-validation, and browser checks
