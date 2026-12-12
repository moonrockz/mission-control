# Spec Delta

## MODIFIED Requirements

### Requirement: Containment facts of live intent items
The server SHALL find the live intent item of each document from its path and the design selection of the packet, before the server makes a resource view. The server SHALL state, for each document of a live intent item, one containment fact on the view of that document, with the identifier of the item as its value and with the built-in origin. The server SHALL state no containment fact for an unselected design, a supporting file or a document of an archived change.

#### Scenario: Document of a live change
- **WHEN** a client invokes `read_resource_view` for `proposal.md` of the live change `add-status`
- **THEN** the reply has a fact about the full resource with the key `member-of`, the identifier of the item `add-status` as its value, and the built-in origin

#### Scenario: Document of an archived change
- **WHEN** a client invokes `read_resource_view` for a document of an archived change
- **THEN** the reply has no fact with the key `member-of` that has the built-in origin

#### Scenario: Archived document with the frontmatter field
- **WHEN** a document of an archived change has the frontmatter field `member-of` with the identifier of the live change `add-status`
- **THEN** the reply of `read_resource_view` has that fact with the origin of the resource itself only, and the document is not a member of `add-status`

#### Scenario: Live item without a document
- **WHEN** a live intent item has no document
- **THEN** no containment fact names the item, and the item has no member and no score

#### Scenario: HTML selected from two designs
- **WHEN** the schema selects `design.html` and only the related `design.md` changes
- **THEN** only the HTML design has the built-in containment fact of the two designs, and the item score and member count stay the same

#### Scenario: Markdown selected from two designs
- **WHEN** the schema selects `design.md` and only the related `design.html` changes
- **THEN** only the Markdown design has the built-in containment fact of the two designs, and the item score and member count stay the same

### Requirement: Contract of the stage of a live intent item
WHEN a client invokes `evaluate_workspace_sdlc`, the server SHALL evaluate, for each live intent item, the contract of the stage of the item in the effective workflow, with the artifact facts of the item, and SHALL return in the evaluation of the item the status of each required kind and of each produced kind. IF the effective workflow does not have the stage of the item, or the stage is off, THEN the server SHALL return `stage not in workflow` for the item and no next stage.

#### Scenario: Change in the stage propose
- **WHEN** the live change `add-status` has `proposal.md` and `specs/status/spec.md`, has no `design.md`, no `design.html` and no `tasks.md`, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the item has the stage `propose`, `proposal` in its required kinds has the status `present`, `requirements-specification` in its produced kinds has the status `present`, and `design` and `task-list` in its produced kinds have the status `missing`

#### Scenario: Kinds that no source states
- **WHEN** the live change `add-status` has the stage `implement`, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the produced kinds `code` and `test` of the item have the status `not tracked`

#### Scenario: Stage that the workflow does not have
- **WHEN** the live change `add-status` has the stage `propose`, and the effective workflow is `lid-v1`
- **THEN** the evaluation of the item has `stage not in workflow` and no next stage, and the item keeps its score and its gate checks

#### Scenario: One HTML design
- **WHEN** the client calls `evaluate_workspace_sdlc` for a live change with `design.html` as its only design in a stage that requires a design
- **THEN** the item has exactly one design fact for the HTML file and the required design has the status `present`
