# app/automation Specification

## Purpose

Let a user inspect automation, edit a rule visually, and see its effect on the work that is already in progress.

## Requirements

### Requirement: Automation view
WHEN a user opens Automation, the UI SHALL list accessible triggers across projects with their source, effective permissions, scope, active revisions, last result, next due time when known, observation status and links to history and approvals.

#### Scenario: Unavailable source
- **WHEN** a project loses access to a reports folder
- **THEN** the affected row shows the interruption and other projects remain usable

#### Scenario: No data
- **WHEN** a project has no triggers
- **THEN** the UI explains how to create one if the user has permission

### Requirement: Visual rule editor
The UI SHALL let an authorized user create and edit triggers with controls for event, location, conditions, action and permissions. The UI SHALL offer each supported kind, explain inherited restrictions, identify invalid fields and preserve unsaved input on error.

#### Scenario: Report rule
- **WHEN** an owner selects an approved external folder, a report pattern and a check
- **THEN** the preview names the effective root, matching files, check and policy without requiring YAML entry

#### Scenario: Keyboard operation
- **WHEN** a user navigates and corrects an invalid duration with the keyboard
- **THEN** the message identifies the field, focus reaches it and the draft stays available

### Requirement: Simulation and review
WHEN a user tests a rule, the UI SHALL show the simulated event, matched conditions, intended effect and policy result without executing it. The UI SHALL show a validated file diff and require confirmation before saving for future runs.

#### Scenario: Invalidated preview
- **WHEN** a second user changes the pack after preview
- **THEN** the editor retains the draft and offers a fresh comparison without overwriting the file

### Requirement: Live controls
The UI SHALL separate saving for future runs, adopting on selected active runs and immediate pause or resume. The UI SHALL show affected runs, old and new revisions, obsolete requests, work already underway and any missing permission before confirmation.

#### Scenario: Restricted editor
- **WHEN** a user can edit but cannot adopt
- **THEN** the editor explains the restriction and provides no enabled adoption control

#### Scenario: Pause
- **WHEN** the owner pauses a trigger across two revisions
- **THEN** the UI shows both paused, preserves their definitions and identifies any action already dispatched
