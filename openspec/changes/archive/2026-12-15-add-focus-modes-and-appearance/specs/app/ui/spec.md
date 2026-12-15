# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
