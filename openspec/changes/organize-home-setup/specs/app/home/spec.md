## MODIFIED Requirements

### Requirement: Home opens on Today

WHEN a person opens Home without a deliberate destination, the UI SHALL open Setup automatically on first use and show Today with the saved persona question on return.

#### Scenario: First page

- **WHEN** a returning user opens Mission Control with no route
- **THEN** Home shows Today, My reviews and Setup, the current persona and the question, with setup available even without a project

#### Scenario: Setup stays within reach

- **WHEN** a returning user opens Home after each setup step has an answer or was skipped
- **THEN** Your setup offers Resume setup until required work is complete and Manage setup afterwards, even with optional steps open
- **AND** each button stays complete from 320 px to 1440 px, and goes to the next line when the line has no room for it

#### Scenario: Action items without a sentence about the persona

- **WHEN** Today shows action items that do not come from a source of assigned work
- **THEN** the list has its title and its number, and no sentence that describes the persona
- **AND** the list of an engineer with a source of assigned work still says `Assigned to you`

#### Scenario: First use

- **WHEN** a person starts with an empty instance
- **THEN** the checklist opens with the known repository context, and Finish later allows work without another automatic interruption

### Requirement: Home list column

WHILE Home is selected, the UI SHALL show Today, My reviews with the pending count and Setup in one keyboard accessible tab row without a duplicate list column.

#### Scenario: Persona view

- **WHEN** a user opens Home and uses the arrow keys on the tabs
- **THEN** focus follows the selected tab, and Account still offers all seven personas

## ADDED Requirements

### Requirement: Separate Home panels

WHILE Home is open, the UI SHALL place Your setup with context, progress and a Resume setup or Manage setup action in the secondary sidebar and Tracked activity with scope, freshness, project setup and discovery in the companion sidebar. The UI SHALL keep independent controls, saved layout choices and native panel behavior.

#### Scenario: Today stays about work

- **WHEN** a person hides one panel
- **THEN** the other stays available and the canvas retains actions, selected work, runs and recent items without either summary

#### Scenario: Both sidebars are hidden

- **WHEN** a person changes scope beside the Home tabs with both sidebars hidden
- **THEN** the activity panel reflects the same scope when reopened and Setup retains the intended Project

#### Scenario: Space is limited

- **WHEN** a person uses a narrow or scaled window or leaves Zen or Reading
- **THEN** each applicable panel is reachable by keyboard and can close with focus returned, without losing the saved layout or mixing discovery with tracked activity

### Requirement: Setup in context

WHEN a person selects Setup or resumes from a project or repository, the UI SHALL use the same checklist for that context, hide the duplicate summary and preserve drafts and the prior work selection on return.

#### Scenario: Return to a review

- **WHEN** a person opens Setup from My reviews and goes back
- **THEN** the selected review, revision and draft remain available

#### Scenario: Repository choices

- **WHEN** a person opens setup for a project or starts New repository
- **THEN** the intended checkout, guided setup, existing repository, starter, demo, optional steps, Assist, permissions, preview, cancel and back remain available where applicable
