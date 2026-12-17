# app/command-palette Specification

## Purpose
Let a user find and run each action of the UI from the keyboard, with one list that a person can search, so that a new action does not need its own place on the screen.

The palette is in the browser and in the desktop window. It opens with a shortcut, Find in the Home toolbar or Find in the workspace sidebar.

## Requirements

### Requirement: Open the palette
WHEN the user presses Ctrl+K or Ctrl+Shift+P, or Cmd+K or Cmd+Shift+P on macOS, the UI SHALL open the command palette with the cursor in its search field. The UI SHALL also have a control in the Home toolbar or the workspace primary sidebar that opens the palette and shows the first shortcut.

#### Scenario: Shortcut
- **WHEN** a user presses Ctrl+K in the browser on Windows
- **THEN** the palette opens and the search field has the focus

#### Scenario: Shortcut that the browser keeps
- **WHEN** a browser uses Ctrl+Shift+P for itself
- **THEN** Ctrl+K and the visible Find control open the palette

### Requirement: Actions in the palette
The palette SHALL list each action of the UI that the user can do at that time: one action that opens each project, `Add project…`, `Remove project from list` for the open project, `Switch to Plan`, `Switch to Build`, and `Switch to Review` when a project is open, `Navigate Back` and `Navigate Forward`, `Open Settings`, `Hide primary sidebar` or `Show primary sidebar` in a wide window with a list column, and `Stop Mission Control`. The palette SHALL group the projects and the commands.

#### Scenario: No open project
- **WHEN** the project list is empty and a user opens the palette
- **THEN** the palette has `Add project…` and does not have `Remove project from list`

#### Scenario: No connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** the actions that need the server are disabled

#### Scenario: Primary sidebar with no connection
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette in a wide window with a list column
- **THEN** `Hide primary sidebar` is enabled, or `Show primary sidebar` while the primary sidebar is hidden

#### Scenario: Primary sidebar in a small window
- **WHEN** a user opens the palette in a small window
- **THEN** the palette has no action for the primary sidebar

#### Scenario: Switch perspective from the palette
- **WHEN** a project is open and a user opens the palette, types `review`, and presses Enter
- **THEN** the palette closes and the UI activates the `Review` perspective

#### Scenario: Back and Forward availability in the palette
- **WHEN** navigation history has no earlier entry and a user opens the palette
- **THEN** `Navigate Back` is disabled, and `Navigate Back` is enabled after visiting another perspective or project

#### Scenario: Open Settings from the palette
- **WHEN** a user opens the palette, types `settings`, and presses Enter
- **THEN** the palette closes and the full-page Settings overlay opens

#### Scenario: Home canvas
- **WHEN** a user opens Find in the Home toolbar
- **THEN** the palette offers Home view and perspective commands and omits the primary sidebar toggle

### Requirement: Search in the palette
WHEN the user types in the palette, the UI SHALL show only the actions that contain each typed word in their title or their search words, in any order and without a difference between upper case and lower case. A project action SHALL also match the path of its project.

#### Scenario: Words in another order
- **WHEN** a user types `project add`
- **THEN** the palette shows `Add project…`

#### Scenario: Part of a path
- **WHEN** the list has `/work/docs` and `/home/docs`, and a user types `docs work`
- **THEN** the palette shows the project `/work/docs` and does not show `/home/docs`

#### Scenario: No match
- **WHEN** no action matches the text
- **THEN** the palette says that it found no command

### Requirement: Run an action
WHEN the user selects an action with Enter or with the pointer, the UI SHALL close the palette and SHALL do the same operation as the control for that action on the screen.

#### Scenario: Open a project from the keyboard
- **WHEN** a user presses Ctrl+K, types `research` and presses Enter
- **THEN** the palette closes and the main area shows the project `research`

### Requirement: Keyboard use of the palette
WHILE the palette is open, the Up and Down keys SHALL move the selection, and the Escape key SHALL close the palette without an action and SHALL give the focus back to the element that had it.

#### Scenario: Escape
- **WHEN** a user opens the palette, types `stop` and presses Escape
- **THEN** the palette closes and Mission Control continues

### Requirement: Workspace lifecycle actions in the palette
WHERE an open project uses the Git backend and the UI is connected, the palette SHALL include `Add workspace…`, `Create worktree workspace…`, `Discover repository activity`, `Forget workspace…` for a registration, rename and reset for available checkouts and `Delete workspace…` only for an available non-default linked worktree. WHERE the open project is a plain folder without Git, the palette SHALL NOT list those actions.

#### Scenario: Workspace lifecycle actions for a non-default Git worktree
- **WHEN** a user opens the palette with a non-default linked Git worktree available
- **THEN** the palette includes `Add workspace…`, `Forget workspace…`, `Discover repository activity`, `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, and `Delete workspace…` for the eligible target without opening it

#### Scenario: Workspace lifecycle actions hidden for a plain folder project
- **WHEN** a user opens a plain-folder project without Git and opens the palette
- **THEN** the palette does not list `Add workspace…`, `Forget workspace…`, `Discover repository activity`, `Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, or `Delete workspace…`

### Requirement: Diagnostics toggle in the palette
The palette SHALL include `Open Diagnostics` when the bottom drawer is closed or shows the `Problems` tab, and `Close Diagnostics` when the drawer shows `Events` or `Activity`, also while the UI is disconnected so users can inspect connection diagnostics. WHEN a user runs `Open Diagnostics`, the UI SHALL show the diagnostics tab that the user selected last, or `Events` when the user selected none.

#### Scenario: Toggle Diagnostics from the command palette
- **WHEN** a user opens the command palette, types `diagnostics`, and presses Enter
- **THEN** the palette closes and the Diagnostics Monitor panel opens

#### Scenario: Open Diagnostics from the Problems tab
- **WHEN** the drawer shows `Problems`, the user selected no diagnostics tab before, and the user opens the command palette, types `diagnostics`, and presses Enter
- **THEN** the palette showed `Open Diagnostics` and no entry `Close Diagnostics`, and the drawer stays open and shows `Events`

### Requirement: Category prefixes in the command palette
The palette SHALL display a VS Code-style category prefix (`Preferences:`, `View:`, `Navigation:`, `Workspace:`, `Diagnostics:`, or `App:`) before each command title. WHEN the user types words matching a category prefix, a command title, or both, the UI SHALL filter the list to matching commands.

#### Scenario: Filter commands by Preferences category prefix
- **WHEN** a user opens the command palette and types `Preferences:`
- **THEN** the palette lists Settings and configuration editor commands under the `Preferences` category and hides unrelated workspace lifecycle commands

#### Scenario: Match across category and title words
- **WHEN** a user opens the command palette and types `view inspector`
- **THEN** the palette matches `View: Toggle Inspector`

### Requirement: Palette mode and extension prefixes
WHEN the user starts the palette query with a mode prefix (`>` for commands only, `@` for workspace symbols and dictionary concepts, `#` for specifications and knowledge base documents, or `<category>:` for a command category), the UI SHALL filter results to that mode and SHALL display subtle inline prefix hints inside the palette.

#### Scenario: Restrict palette to commands with leading greater-than prefix
- **WHEN** a user opens the command palette and types `> user config`
- **THEN** the palette runs in command mode, excludes project and workspace entries, and selects `Preferences: Open User Config (TOML)`

#### Scenario: Jump to a specification with hash prefix
- **WHEN** a user opens the command palette and types `# launch`
- **THEN** the palette lists matching OpenSpec specifications and knowledge documents so pressing Enter opens the selected document directly

#### Scenario: Jump to a dictionary concept with at-sign prefix
- **WHEN** a user opens the command palette and types `@`
- **THEN** the palette lists live Data Dictionary concepts and symbols in the active workspace so pressing Enter opens the selected concept

### Requirement: Reach every config editor and dock toggle from the palette
The palette SHALL include commands to open each configuration scope editor directly on the main canvas (`Preferences: Open Project Config (TOML)`, `Preferences: Open Local Override Config (TOML)`, `Preferences: Open User Config (TOML)`, and `Preferences: Open Global Config (TOML)`), `Preferences: Open Settings (UI)`, and commands for available docks (`View: Toggle Primary Sidebar`, `View: Toggle Navigation Pane`, `View: Toggle Inspector`, and `View: Toggle Secondary Sidebar`).

#### Scenario: Open Project Config Editor from the command palette
- **WHEN** a workspace is open and a user opens the command palette, types `Preferences: Open Project Config`, and presses Enter
- **THEN** the palette closes and the `Project` configuration editor opens on the main canvas

#### Scenario: Toggle Navigation Pane from the command palette
- **WHEN** a user opens the command palette, types `View: Toggle Navigation Pane`, and presses Enter
- **THEN** the palette closes and `Navigation Pane` toggles its visibility without changing the open perspective

### Requirement: Knowledge views in the palette
WHILE a project is open, the palette SHALL list `Open Data Dictionary`, `Open Knowledge Base` and `Open Rules` in the `Navigation` category. WHEN a user runs one of them, the UI SHALL activate the Knowledge perspective with that view. The view switch of the Knowledge perspective and the palette SHALL use the same action for each view.

#### Scenario: Open Rules from the palette
- **WHEN** a project is open in `Plan`, and a user opens the palette, types `rules` and presses Enter
- **THEN** the palette closes, and the UI activates `Knowledge` with the view `Rules`

#### Scenario: No open project
- **WHEN** the project list is empty and a user opens the palette
- **THEN** the palette has no action that opens a view of the Knowledge perspective

### Requirement: Agent actions in the command palette
The palette SHALL include `Enlist Agent` and idempotent `Open Agent Sessions` when a project is open, SHALL focus Sessions for `Open Agent Sessions` in the Agents view or open and focus the drawer elsewhere, SHALL disable both actions while disconnected from the server, and SHALL dispatch the same pure `ActionChosen` messages as the shell controls.

#### Scenario: Opening Agent Sessions from the command palette is idempotent
- **WHEN** a project is open and connected outside the Agents view and a user invokes `Open Agent Sessions` from the command palette when the drawer is closed, and again when the drawer is already open
- **THEN** the palette closes and the Agent Sessions drawer is open and focused in both cases

#### Scenario: Enlist Agent is disabled while disconnected
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** `Enlist Agent` and `Open Agent Sessions` are disabled

#### Scenario: The Agents view already shows a conversation
- **WHEN** the user invokes `Open Agent Sessions` twice in Agents
- **THEN** focus stays in Sessions, opening the list sheet if needed, and the conversation stays selected without a drawer

#### Scenario: Enlist from the Agents view
- **WHEN** the user invokes `Enlist Agent` in Agents
- **THEN** the main area focuses the new session composer for that workspace without using a target from a hidden perspective

### Requirement: Intrinsic symbol visibility in palette
WHILE `[ui.dictionary] show_intrinsic` is `false`, the Command Palette `@` symbol search SHALL exclude concepts whose graph origin is `Intrinsic`. WHILE `show_intrinsic` is `true`, the Command Palette `@` symbol search SHALL include `Intrinsic` concepts alongside workspace concepts.

#### Scenario: Intrinsic symbols hidden in palette by default
- **WHEN** `show_intrinsic` is `false` and a user opens the Command Palette and types `@Product`
- **THEN** the palette does not list `urn:mc:vocab#Product` from the intrinsic graph

#### Scenario: Intrinsic symbols shown in palette when enabled
- **WHEN** `show_intrinsic` is `true` and a user opens the Command Palette and types `@Product`
- **THEN** the palette lists `Product` (`Class`) so pressing Enter opens `urn:mc:vocab#Product` in Knowledge → Data Dictionary

### Requirement: Problems actions in the palette
The palette SHALL include `View: Show Problems` when the `Problems` tab is not in view and `View: Hide Problems` when it is in view, also while the UI is disconnected. WHILE the problem list has a matching problem, the palette SHALL include `Navigation: Go to Next Problem` and `Navigation: Go to Previous Problem` with their shortcuts. WHILE a workspace is open and the UI is connected, the palette SHALL include `View: Refresh Problems`.

#### Scenario: Show Problems from the command palette
- **WHEN** the drawer is closed, and a user opens the command palette, types `problems`, selects `View: Show Problems` and presses Enter
- **THEN** the palette closes and the drawer opens with the `Problems` tab

#### Scenario: Next problem from the palette
- **WHEN** the problem list has three matching problems and the first one is selected, and a user runs `Navigation: Go to Next Problem`
- **THEN** the second problem is selected, and the entry showed the shortcut `F8`

#### Scenario: No matching problem
- **WHEN** the filters of the `Problems` tab hide each problem of the open workspace
- **THEN** the palette has no entry `Go to Next Problem` and no entry `Go to Previous Problem`

#### Scenario: Refresh needs a connection
- **WHEN** the UI is disconnected
- **THEN** the palette has no entry `Refresh Problems`, and has the entry `Show Problems`

### Requirement: Server-backed palette actions link to canonical tool metadata
Each server-backed action in the Command Palette (including Add workspace, Forget workspace and Discover repository activity) SHALL declare its canonical `ToolSpec` identifier from the shared contracts tool registry, while UI-local navigation, perspective, layout, and shortcut actions SHALL declare no server tool identifier.

#### Scenario: Every server-backed palette action resolves in the canonical tool registry
- **WHEN** a test inspects every Command Palette action that declares a server tool identifier (including `OpenConfigEditor`)
- **THEN** each identifier matches an existing `ToolSpec` entry in the shared contracts tool registry and requires an active server connection

#### Scenario: UI-local palette actions have no server tool identifier
- **WHEN** a test inspects UI-local navigation and layout actions such as `SetPerspective`, `NavigateBack`, and `SetPrimarySidebar`
- **THEN** each declares no server tool identifier and remains enabled according to UI state

### Requirement: Feedback from the palette

The UI SHALL use the same Feedback action in the palette and in context.

#### Scenario: A user cancels capture

- **WHEN** a user cancels capture
- **THEN** the previous task and unsaved edits remain available.
