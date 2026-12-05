# Spec Delta

## MODIFIED Requirements

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user switch between `Plan`, `Build`, `Review`, and `Knowledge` from the top bar via pointer, `1`/`2`/`3`/`4` shortcuts, or Left/Right arrow keys in the tablist, keeping the open project and active item across switches.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Plan`, selects a workflow item, and selects `Review`
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses `1`, `2`, `3`, or `4`
- **THEN** the UI switches to `Plan`, `Build`, `Review`, or `Knowledge` respectively

#### Scenario: Arrow-key navigation inside the perspective tablist
- **WHEN** focus is on the active perspective tab and the user presses `ArrowRight` or `ArrowLeft`
- **THEN** the UI moves focus and activates the next or previous perspective tab while associating it with the perspective tabpanel

### Requirement: Review perspective reader
WHILE the `Review` perspective is active for an open project, the UI SHALL scope reading packet documents, paths, scores, and read progress to the active workflow item, SHALL project `Structured`, `Preview`, and `Source` from one shared requirement source with inline clickable terms, SHALL link Concept Peek to `Knowledge`, and SHALL adapt panes to available workspace width.

#### Scenario: Inspect a dictionary term in prose
- **WHEN** a user selects a highlighted dictionary term inline in `Structured` or `Preview`
- **THEN** the reading companion shows the concept definition, source graph, and constraint summary and reveals `Concept Peek` in view on narrow screens without leaving the document

#### Scenario: Open active concept in Knowledge Data Dictionary
- **WHEN** a user activates `Open in Dictionary` from Review's Concept Peek panel
- **THEN** the UI switches to `Knowledge` in `Data Dictionary` view with that concept selected

#### Scenario: Switch document reading modes
- **WHEN** a user selects `Preview` or `Source` in `Review`
- **THEN** the reading canvas displays the matching prose preview (with inline dictionary terms) or line-numbered source text for the active item and active document

#### Scenario: Review follows the selected workflow item
- **WHEN** a user selects a different workflow item in `Build` or `Plan` and opens `Review`
- **THEN** the reading packet outline, document paths, read flags, and sign-off target all belong to that selected workflow item

## ADDED Requirements

### Requirement: Knowledge perspective workbench
WHILE the `Knowledge` perspective is active for an open project, the UI SHALL let the user switch between `Data Dictionary` (Named Graph filter, searchable SKOS concepts, `Structured`/`Turtle`/`JSON-LD` view, local concept creation, backlinks, and live Prose Term Audit) and `Knowledge Base` (source filter, searchable local and mounted OKF documents, inline term links, and link neighborhood).

#### Scenario: Filter dictionary concepts and inspect RDF serializations
- **WHEN** a user opens `Knowledge` in `Data Dictionary`, filters by Named Graph or search text, selects a concept, and switches to `Turtle` or `JSON-LD`
- **THEN** the concept list filters accordingly and the reader displays valid `Turtle` or `JSON-LD` serialization matching the selected concept

#### Scenario: Add a local dictionary concept and resolve Prose Term Audit findings
- **WHEN** a user adds a valid local concept to the writable graph or accepts an unlinked term / normalizes `CC#` in the Prose Term Audit
- **THEN** the new local concept appears in the concept list immediately and term audit normalization updates the live scorecard and sidebar warnings across perspectives

#### Scenario: Browse Knowledge Base documents and jump to linked dictionary terms
- **WHEN** a user switches `Knowledge` to `Knowledge Base`, filters documents, selects a document, and clicks an inline dictionary term or link-neighborhood item
- **THEN** the UI navigates to the target document or opens that concept in `Data Dictionary`
