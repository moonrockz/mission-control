# app/config-editor Specification

## Purpose

Give users a direct, main-canvas configuration editor for Mission Control TOML and YAML files across all `moon-lander-config` scopes (`Local Override`, `Project`, `User`, and `Global`), with syntax validation, safe persistence, and immediate application of saved layout and workspace source changes.

## ADDED Requirements

### Requirement: Main-canvas configuration editor surface
WHEN the user opens any configuration scope editor from the command palette or Settings, the UI SHALL display the configuration editor directly on the main canvas inside the workbench shell rather than inside the full-page Settings overlay. WHILE the configuration editor is open on the main canvas, the UI SHALL keep surrounding workbench dock slots usable and SHALL let the user return to the active perspective cleanly.

#### Scenario: Open user configuration on the main canvas
- **WHEN** a user runs `Preferences: Open User Config (TOML)` from the command palette
- **THEN** the main canvas opens the user configuration file in the code editor while the primary sidebar and other dock slots remain accessible in the shell

#### Scenario: Return from configuration editor to active perspective
- **WHEN** the configuration editor is open on the main canvas and the user activates the close control or selects a perspective tab
- **THEN** the main canvas returns to the active perspective view without losing unsaved drafts for other scopes

### Requirement: Multi-scope configuration resolution
WHEN the UI requests configuration files for the optional active workspace, the server SHALL resolve target paths, serialization formats (`TOML` or `YAML`), active loader status, existing contents, and parse errors across `Local Override`, `Project`, `User`, and `Global` scopes using `moon-lander-config` conventions for the host platform.

#### Scenario: Resolve all four scopes for an open workspace
- **WHEN** a workspace is open and the UI requests configuration files
- **THEN** the server returns entries for `Local Override`, `Project`, `User`, and `Global` with platform-native target paths and raw text for each existing file

#### Scenario: Resolve user and global scopes without an open workspace
- **WHEN** no project workspace is open and the UI opens the configuration editor
- **THEN** the `User` and `Global` scopes remain editable while `Project` and `Local Override` are marked unavailable until a workspace opens

### Requirement: Syntax-validated configuration persistence
WHEN the user saves a configuration file from the main-canvas editor, the server SHALL validate non-empty TOML or YAML syntax before writing any bytes to disk. IF the text has a syntax error, THEN the server SHALL refuse the write with a diagnostic message and SHALL leave the file on disk unchanged.

#### Scenario: Refuse invalid TOML syntax on save
- **WHEN** a user types malformed TOML into the `Project` configuration buffer and activates Save
- **THEN** the server rejects the save with a syntax error message, the editor shows the error banner, and the file on disk is unchanged

#### Scenario: Save valid TOML and refresh live UI state
- **WHEN** a user saves valid `[ui.panels]` TOML in the `Project` configuration editor
- **THEN** the server writes the file atomically, returns the refreshed configuration snapshot, and the UI applies the updated dock layout immediately

### Requirement: Workspace containment and starter drafts
WHERE the user saves `Project` or `Local Override` configuration, the server SHALL verify canonical symlink containment inside the workspace root before writing. WHILE editing an empty new scope file, the UI SHALL offer a starter template and per-scope unsaved draft retention across scope switches.

#### Scenario: Preserve unsaved draft across scope switch
- **WHEN** a user edits the `Project` buffer, switches to the `User` scope, and switches back to `Project`
- **THEN** the `Project` editor restores the unsaved edits and keeps its modified indicator until saved or reverted

#### Scenario: Reject workspace symlink escape
- **WHEN** a workspace configuration target resolves through a symlink outside the workspace root
- **THEN** the server refuses the write with a containment refusal message
