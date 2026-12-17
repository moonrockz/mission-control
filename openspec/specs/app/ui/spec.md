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
WHILE a strip item other than Home is selected, the UI SHALL show in the primary sidebar on the left the list column of the selected strip item. WHILE `Intents` or `Knowledge` is selected, the list column SHALL show the projects with a control that adds a project, and the UI SHALL show the name and the path of the open project in the main area.

#### Scenario: Open a project
- **WHEN** `Intents` is selected and a user selects the project `research` in the primary sidebar
- **THEN** the primary sidebar marks `research`, and the main area shows its name and its path

#### Scenario: Empty list
- **WHEN** `Intents` is selected and the project list is empty
- **THEN** the main area shows `Add a project to start`

#### Scenario: List column of Home
- **WHEN** a user selects `Home` in the strip
- **THEN** the Home toolbar shows the configured brand and Find, the strip offers Stop and Account, and the canvas provides the view tabs without a primary sidebar

### Requirement: Hide the primary sidebar
WHERE a view has a list column and a wide window, the UI SHALL let the user toggle the primary sidebar with controls and Ctrl+B or Cmd+B on macOS, remember the choice in this browser and move focus off hidden controls. WHERE a view has a list column in a small window, the UI SHALL show the same content in a sheet. WHILE Home is selected, the UI SHALL leave the saved choice and width unchanged.

#### Scenario: Control
- **WHEN** a user selects `Hide primary sidebar` in a wide window with a list column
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

#### Scenario: Workspace preference survives Home
- **WHEN** a user hides the list in Intents, visits Home, presses the sidebar shortcut and returns to Intents
- **THEN** the list stays hidden and its saved width is unchanged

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
The UI SHALL default to the light or dark setting of the operating system and the `Moonrockz` color scheme. The UI SHALL offer Moonrockz, Minimal, Halloween, Cobalt, Emerald, Monokai, GitHub, VS Code and Claude Code as labeled keyboard controls in Settings → Appearance & Layout. The UI SHALL mark the selection with a check, show focus separately, apply the selection immediately and save it independently of System, Light or Dark appearance.

#### Scenario: Dark setting
- **WHEN** the operating system uses the dark setting and no appearance override is stored
- **THEN** the UI has a dark background

#### Scenario: Switch color scheme and appearance
- **WHEN** a user selects `Cobalt` and `Light` in Settings and reloads the page
- **THEN** the UI loads with the `Cobalt` color scheme and a light background

#### Scenario: Quick appearance cycle from top bar
- **WHEN** a user activates the top-bar appearance toggle control
- **THEN** the UI cycles `System`, `Light`, and `Dark` appearance immediately and persists the new choice in browser storage

#### Scenario: Stored value that the UI does not know
- **WHEN** browser storage holds an unknown color scheme or appearance value
- **THEN** the UI replaces only the unknown value with its default, `Moonrockz` for scheme or `System` for appearance

#### Scenario: Legacy preference
- **WHEN** a browser has saved `warm-editorial`
- **THEN** the UI uses Claude Code and preserves unrelated settings

### Requirement: Accessible theme contrast
The UI SHALL maintain a contrast ratio of at least 4.5:1 between text and background on status badges, grade badges, and primary action buttons across every color scheme at Standard and High contrast and both `Light` and `Dark` appearances.

#### Scenario: Badge and primary button contrast across themes
- **WHEN** the UI renders success badges, warning badges, grade badges, and primary buttons in each scheme and contrast under both `Light` and `Dark` appearances
- **THEN** every foreground-to-background text pairing achieves at least a 4.5:1 WCAG AA contrast ratio

#### Scenario: Contrast follows the operating system
- **WHEN** the user selects System contrast and the operating system requests more contrast
- **THEN** the UI switches to High without a reload and returns to Standard when the request ends

### Requirement: Configurable brand identity
The UI SHALL display the Mission Control brand emblem and title in the primary sidebar header and mobile top bar, defaulting to the Moonrockz icon and `Mission Control`. The UI SHALL let the user customize the brand mark (`Moonrockz`, `Monogram`, `Emoji`, or uploaded `Custom Image`) and display title in Settings, keeping the choice in browser storage and falling back to defaults on invalid stored data.

#### Scenario: Customize brand mark and display title
- **WHEN** a user opens `Appearance & Layout` in Settings, chooses `Monogram` with `AC` and sets the display title to `Acme Control`, and reloads the page
- **THEN** the sidebar header displays the `AC` monogram badge and `Acme Control` title across reloads

#### Scenario: Open branding settings from the brand emblem
- **WHEN** a user selects the brand emblem in the primary sidebar header
- **THEN** the UI opens Settings directly on the `Appearance & Layout` section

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

### Requirement: Document estimated reading time
WHEN the UI renders a Markdown document in the Review or Knowledge Base reader, the UI SHALL display an estimated reading time derived purely from the document body (omitting YAML frontmatter) at 200 words per minute for prose, 100 words per minute for fenced code blocks, and 15 seconds per fenced diagram, with total duration equal to the sum of section durations.

#### Scenario: Display reading time for a document with prose, code, and diagrams
- **WHEN** a user opens a Markdown document that has YAML frontmatter, prose sections, a fenced code block, and a fenced `mermaid` diagram in Review or Knowledge Base
- **THEN** the document header and inspector show the formatted reading time (`< 1 min read` or `N min read`) without counting frontmatter lines, and the total seconds equal the sum of all section seconds

#### Scenario: Empty or very short document never shows zero minutes
- **WHEN** a user opens a short document with 25 words of prose
- **THEN** the document header displays `< 1 min read` rather than `0 min read`

### Requirement: Optional per-section reading times
The UI SHALL hide per-section reading times by default and SHALL provide synchronized toggles inline beside the document reading time, in Settings -> Reading & Narration, and in the Command Palette, persisted in the browser. WHILE per-section reading times are enabled, the UI SHALL show each section's estimated reading time on Structured cards, Structured specification requirement headers, Preview `##` headings, and the Knowledge Base outline.

#### Scenario: Toggle per-section reading times from the document header
- **WHEN** a user enables `Section times` in the Review or Knowledge Base reader
- **THEN** each section card, `##` heading, and Knowledge Base outline entry displays its section duration badge (`< 1 min` or `N min`), and the preference stays enabled on reload

#### Scenario: Default state keeps section headings uncluttered
- **WHEN** the UI opens in a fresh browser with no stored preference
- **THEN** per-section reading time badges are not rendered until the user enables them

### Requirement: Section-aware browser voice narration
WHILE voice narration is enabled in preferences, the UI SHALL provide a document `Listen` control, a compact active playback bar (`Pause`/`Resume`, `Stop`, previous/next section, speed `0.75x` to `2x`, and active section label), and per-section read controls that highlight the active section. The UI SHALL omit frontmatter, strip Markdown and inline HTML, keep spoken chunks within 240 characters, speak short cues for code and diagrams, and stop playback automatically when navigating away.

#### Scenario: Listen to a document from a chosen section and step between sections
- **WHEN** a user activates the read control on section 2 of a multi-section document and then activates `Next section`
- **THEN** the UI speaks the clean text chunks starting at section 2, highlights the active section, advances to section 3 on `Next section`, and speaks short cues instead of raw code or diagram source

#### Scenario: Navigating to another document stops narration
- **WHEN** voice narration is speaking a document and the user switches to a different document or perspective
- **THEN** the UI cancels active browser speech synthesis immediately and resets playback to idle

### Requirement: Voice narration preferences
The UI SHALL provide a `Reading & Narration` section in Settings where the user can disable voice narration, pick playback speed, filter and select a browser voice (prioritizing the browser language and capping rendered rows), and preview with `Test Voice`. WHEN the user disables voice narration, the UI SHALL hide read-aloud controls and stop active speech immediately.

#### Scenario: Disabling voice narration hides controls and stops speech
- **WHEN** narration is active and the user sets `Voice Narration` to `Off` in Settings or the Command Palette
- **THEN** active speech synthesis stops immediately, read-aloud controls disappear from document readers, and the preference stays `Off` on reload

#### Scenario: Oversized system voice catalogs remain responsive in Settings
- **WHEN** the browser reports more than 250 speech voices (such as Linux `espeak-ng` variant lists)
- **THEN** pure voice curation deduplicates and curates the list (keeping all base voices, the default voice, the saved voice, and preferred-language variants), and Settings filters by browser language or search text with a bounded rendered row cap

### Requirement: Safe speech fallback
IF browser speech synthesis is absent, blocked, stalls before starting, or fails at runtime, THEN the UI SHALL reset playback to idle, SHALL display a non-fatal status message naming the error code, and SHALL NOT crash or throw an uncaught exception.

#### Scenario: Browser speech failure degrades safely with diagnostic code
- **WHEN** browser speech synthesis is unavailable, stalls past the start timeout, or raises an utterance error such as `synthesis-failed` or `not-allowed`
- **THEN** the UI remains interactive, resets playback to idle, and displays a non-fatal status message naming the error code without throwing an uncaught exception

### Requirement: Clean teardown during reconnect and reload
WHEN the web UI reloads the page after redeeming an access code or token, or when the browser discards a page whose connection is active or reconnecting, the web UI SHALL stop reconnect retries and synchronously abort any in-flight `GET /session` check before navigation proceeds so that WebKit raises no `pageerror`, WHILE preserving server-restart detection and back/forward cache restoration.

#### Scenario: Reconnect via access code and reload in WebKit
- **WHEN** a connected tab in WebKit loses the server, opens the reconnect dialog, restarts the server on the same port, submits a valid 8-digit access code, and later clears cookies/storage and reloads the page
- **THEN** the tab reconnects on the current route, reaches the no-session recovery page after reload, and records zero `pageerror` events

#### Scenario: Programmatic reload aborts in-flight session check before navigation
- **WHEN** `POST /session/redeem` succeeds with a new view key while a `GET /session` request is in flight
- **THEN** the web UI synchronously aborts the pending `GET /session` request and stops the reconnect loop before calling `location.reload()` without emitting a `Stopped` state to the view

#### Scenario: Server restart detection remains functional
- **WHEN** an idle connected tab loses the server and the server restarts on the same port
- **THEN** the `GET /session` check sends the full origin URL with bearer key and cookie, classifies HTTP `403` as `Invalid`, and transitions the view to `Restarted`

#### Scenario: Back/forward cache lifecycle handling remains preserved
- **WHEN** the browser dispatches `pagehide` with `persisted: true` followed by `pageshow` with `persisted: true` (and no bfcache-inhibiting lifecycle listeners are added)
- **THEN** the page keeps its connection alive and continues receiving live server updates

### Requirement: Independent contrast
The UI SHALL save System (default), Standard or High contrast independently in Settings. WHILE High is active, the UI SHALL strengthen text, borders, focus, selection, code, diagram and status contrast. WHILE forced colors are active, the UI SHALL use system colors and retain visible focus and selection cues.

#### Scenario: Explicit contrast
- **WHEN** the user chooses Standard on a system that requests more contrast, changes scheme and reloads
- **THEN** Standard remains selected and the new scheme remains active

### Requirement: Zen across perspectives
WHEN the user enters Zen, the UI SHALL hide navigation, sidebars, inspectors, metadata and bottom panels and keep the active task and its tools.

#### Scenario: Return from a board
- **WHEN** the user enters Zen on a board and presses Escape
- **THEN** the UI restores Workspace with its prior panels, selection, draft, focus and scroll position

### Requirement: Reading a managed document
WHEN the user chooses Reading on an open Knowledge Base or Review document, the UI SHALL show centered read-only content with diagrams, Contents, adjustable type and measure, progress and previous and next document navigation. The UI SHALL keep the underlying Structured, Preview or Source choice.

#### Scenario: Leave Reading in stages
- **WHEN** the user opens Reading from Zen and opens Contents
- **THEN** successive Escape presses close Contents, return to Zen and return to Workspace with focus restored at each step

#### Scenario: Read Aloud on a phone
- **WHEN** the user starts Read Aloud and scrolls
- **THEN** the UI keeps the controls visible, highlights the spoken passage and supports pause, resume, stop, section navigation and saved speed

#### Scenario: Selected specification outside the filtered list
- **WHEN** a Review filter hides the selected specification
- **THEN** the UI keeps that document open and disables both navigation arrows

#### Scenario: Silent entry
- **WHEN** the user opens a document in Reading
- **THEN** speech waits for an explicit request and the UI reports unavailable speech when narration is enabled but unsupported
