# Spec Delta

## ADDED Requirements

### Requirement: Rendered design and local links
WHEN a reviewer opens a Markdown proposal or design in Structured or Preview mode, the UI SHALL display its available local images with alternative text and offer controls for linked HTML pages. WHEN the reviewer opens an HTML design or attachment, the UI SHALL offer a rendered Preview and a line-numbered, inert Source view inside Review.

#### Scenario: Static design offline
- **WHEN** a reviewer opens a standalone HTML design with inline styles, SVG figures, table of contents links and disclosure controls while offline
- **THEN** the reviewer can read the styled design, follow its fragment links, expand details and inspect the HTML source

#### Scenario: Open a linked mockup
- **WHEN** the reviewer activates the interactive mockup link in the proposal with the keyboard
- **THEN** the mockup opens within the selected change with the file name, revision and return control visible

### Requirement: Isolated interaction
WHEN a reviewer opens an HTML preview, the UI SHALL keep page content separate from the application and keep scripts inactive until the reviewer explicitly starts permitted interaction. WHILE interaction is active, the host SHALL prevent access to application state, workspace operations, external requests and real review actions.

#### Scenario: Simulated decision
- **WHEN** the reviewer starts the sample prototype, selects the architecture decision and approves the sample revision
- **THEN** the prototype shows its local response while the real review status, approvals, comments and sign-off remain unchanged

#### Scenario: Switch of revision
- **WHEN** the reviewer opens a different revision of the same page
- **THEN** the previous interaction stops and the new revision requires its own start action

### Requirement: Fallback for a page that cannot render
IF the host cannot provide an isolated interactive preview, the page requires scripts that are disabled or rendering fails, THEN the UI SHALL explain the limitation, show available static captures with their descriptions and offer permitted source and a return control without leaving an empty preview.

#### Scenario: Script-dependent prototype
- **WHEN** interaction is unavailable for a page whose body is populated by a script
- **THEN** the reviewer can open the supplied screen captures and read the HTML source without running the script

#### Scenario: No fallback image
- **WHEN** an image is missing and a prototype cannot start
- **THEN** the UI shows the image description and the reason, and the original document remains readable

### Requirement: Return and comment context
WHEN the reviewer returns from an attachment, the UI SHALL restore the selected item, document, reading mode, position and keyboard focus. WHEN the reviewer comments on a preview, the UI SHALL bind the comment to the reviewed file and revision and retain the referring document and any selected source anchor.

#### Scenario: Back from a mockup
- **WHEN** a reviewer opens a prototype halfway through a design and returns
- **THEN** focus returns to the invoking link at the earlier position and the current sign-off target is unchanged

#### Scenario: Updated prototype
- **WHEN** a comment belongs to an earlier prototype revision and the page has changed
- **THEN** the reviewer can identify the earlier revision and the comment is not silently applied to the new rendering

### Requirement: Interaction controls
WHILE a reviewer uses an interactive preview, the UI SHALL keep Reset, Close, Source and the file identity outside the page. WHEN the reviewer closes the preview, leaves the item or loses permission, the UI SHALL end interaction and discard its state. WHEN the reviewer resets the preview, the UI SHALL start a new instance only if the same revision and permission are still valid.

#### Scenario: Open without starting
- **WHEN** a reviewer opens the linked example before selecting Start interactive preview
- **THEN** the UI shows the file and revision, the captures and a Source control without running the example

#### Scenario: Reset a sample decision
- **WHEN** the reviewer resets the example after approving ADR-08
- **THEN** the example returns to its initial state and no real decision exists for that action

#### Scenario: Permission withdrawn
- **WHEN** the host withdraws permission for interaction during the example
- **THEN** the page stops and the reviewer can return to the referring document without starting another instance

#### Scenario: Close and reopen
- **WHEN** the reviewer closes an interactive example and opens it again
- **THEN** the preview starts in static mode and has no previous interaction state
