# Spec Delta

## ADDED Requirements

### Requirement: HTML design in a reading packet
WHEN a live OpenSpec change contains `design.html` as its only design, the adapter SHALL expose it as the Design document with its media type and revision and retain the usual role order, task progress and requirement results. WHEN both design formats exist, the adapter SHALL use the schema's declared format or prefer `design.md` if none is declared and expose the other format as a related file.

#### Scenario: Standalone design
- **WHEN** a change contains `proposal.md`, `design.html`, a proposed specification and `tasks.md`
- **THEN** Review has one Design entry, the HTML source is available and there is no missing design diagnostic

#### Scenario: Two design files
- **WHEN** the schema selects `design.md` and the folder also contains `design.html`
- **THEN** the Markdown design owns the role and the HTML alternative appears once as a related file

### Requirement: Revision-bound review attachments
WHEN a proposal or design references a local HTML page, image or supported page asset, the server SHALL resolve the reference relative to its referring file within the same authorized change snapshot and expose the media type, path, fingerprint and owning document. The server SHALL keep supporting files out of task progress, required document counts, read obligations and score denominators.

#### Scenario: Linked prototype and captures
- **WHEN** both Markdown documents refer to `mockups/index.html` and seven distinct PNG files in one change
- **THEN** both can open the same prototype and images, and those eight attachments create no additional packet requirements

#### Scenario: Nested asset
- **WHEN** `mockups/index.html` references `images/overview.png`
- **THEN** the resource belongs to `mockups/images/overview.png` at the selected revision

### Requirement: Unavailable review asset
IF an attachment is outside the authorized change, exceeds the configured limits, has an unsupported type, is missing or cannot be read at the selected revision, THEN the server SHALL return a reason for that reference and keep the rest of the packet available without substituting another revision.

#### Scenario: Earlier revision
- **WHEN** a reviewer opens an older proposal and only the current workspace has the requested image
- **THEN** the server reports the missing image for the older revision and returns no current image bytes

#### Scenario: Out-of-scope file
- **WHEN** a local reference resolves outside the authorized change
- **THEN** the server refuses that reference and the remaining proposal text is available

#### Scenario: Asset changed after selection
- **WHEN** a live page still has the same text but a local style sheet has changed since the reviewer selected the page
- **THEN** the server refuses the changed bytes for the existing reference and offers a new snapshot

#### Scenario: Link to a different change
- **WHEN** a page links to an asset in another change in the same workspace through a file system link
- **THEN** the server returns no bytes for that asset and keeps the other references available

#### Scenario: Dependency limit
- **WHEN** the total size of a page and its assets exceeds the limit of the host
- **THEN** the server identifies the limit and stops the load without dropping the referring document
