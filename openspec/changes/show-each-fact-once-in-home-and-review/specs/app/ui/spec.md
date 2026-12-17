## MODIFIED Requirements

### Requirement: Document estimated reading time
WHEN the UI renders a Markdown document in the Review or Knowledge Base reader, the UI SHALL display an estimated reading time derived purely from the document body (omitting YAML frontmatter) at 200 words per minute for prose, 100 words per minute for fenced code blocks, and 15 seconds per fenced diagram, with total duration equal to the sum of section durations.

#### Scenario: Display reading time for a document with prose, code, and diagrams
- **WHEN** a user opens a Markdown document that has YAML frontmatter, prose sections, a fenced code block, and a fenced `mermaid` diagram in Review or Knowledge Base
- **THEN** the document header shows the formatted reading time (`< 1 min read` or `N min read`) without counting frontmatter lines, and the total seconds equal the sum of all section seconds

#### Scenario: Empty or very short document never shows zero minutes
- **WHEN** a user opens a short document with 25 words of prose
- **THEN** the document header displays `< 1 min read` rather than `0 min read`

## ADDED Requirements

### Requirement: One place for each fact in the Review reader
WHILE Review shows a document in the Workspace layout, the UI SHALL show its role and baseline in the document header and not in the `Metadata` tab, its path in the `Metadata` tab and not in the document header, and the score and the gates of the change in the gates card of the `Metadata` tab. The project header SHALL NOT show the rollup grade, which the top bar shows.

#### Scenario: Several changes
- **WHEN** a workspace has three changes and a user opens the change picker
- **THEN** the picker shows the grade of each change, so that the user can compare them

#### Scenario: Requirements document of a change
- **WHEN** a user opens the requirements document with one requirement of the change `add-status` at a width of 1440 px
- **THEN** the document header shows `Requirements specification` and `Proposed`, and the row of the document shows `1 req` one time
- **AND** the path `openspec/changes/add-status/specs/status/spec.md` shows only in the `Metadata` tab
- **AND** the project header shows the workflow and the score floor, and no grade

#### Scenario: Current specification
- **WHEN** a user opens a current specification from Plan
- **THEN** the document header shows `Requirements specification` and `Current`, and the `Metadata` tab shows its path, its number of requirements and its number of scenarios

#### Scenario: Design in HTML
- **WHEN** a user opens the document `design.html` of a change, which has no reading controls in its header
- **THEN** the `Metadata` tab shows its reading time

#### Scenario: Change without a live evaluation
- **WHEN** the workspace has no evaluation of the change
- **THEN** Review shows the document, the packet list and the `Metadata` tab, and no gates card

### Requirement: Color of a gate means attention
WHILE the gates card of Review shows the gates of a change, the UI SHALL give a gate that did not pass the warning badge with its state in words, and SHALL show the state of a passed gate as text without a badge. The project header SHALL show the score floor of the workflow without a warning color.

#### Scenario: One gate did not pass
- **WHEN** four gates of a change passed and the gate `Task Completion` did not pass
- **THEN** only `Task Completion` has a badge, with the text `Open`, and the other four show the text `Pass`

### Requirement: Review controls and titles on a narrow screen
WHILE Review shows a document at any viewport width from 320 px to 1440 px, the UI SHALL keep each control of the document header and each requirement card inside the viewport, and SHALL break the title of a requirement only between words when each word fits on its line.

#### Scenario: Requirement on a phone
- **WHEN** a user opens a requirements document with the requirement `Results without a signal` at a width of 320 px or 390 px
- **THEN** the title breaks only between words, its badges are below it, and no part of the document header or the card is outside the viewport

### Requirement: Order of the Review landing page
WHEN a user opens the landing page of Review for a workspace that has active changes, the UI SHALL show the active changes before the entries `Delivery checks` and `Comments`, and SHALL show those two entries before the specifications.

#### Scenario: One active change
- **WHEN** a workspace has one active change and two current specifications, and a user opens the landing page of Review
- **THEN** the change is the first entry below the search, then come `Delivery checks` and `Comments`, and then the specifications

#### Scenario: Comments without active changes
- **WHEN** a workspace has no active change and no specification
- **THEN** the landing page still shows the entries `Delivery checks` and `Comments`

### Requirement: Reading mode needs a document
WHILE Review shows its landing page, `Comments` or `Delivery checks`, the UI SHALL NOT show the switch of the reading modes `Structured`, `Preview` and `Source`.

#### Scenario: Switch on the screen of a document only
- **WHEN** a user opens the landing page of Review and then a document
- **THEN** the project header has no reading mode switch at first, and it has the switch while the document is open
