# Spec Delta

## MODIFIED Requirements

### Requirement: Default gate policy for error findings and unscored items
The default policy SHALL fail the gates of an item that has an error finding. WHEN an item has no score, the default policy SHALL pass the scorecard floor gate with the detail `no score`.

#### Scenario: Error finding fails the gates
- **WHEN** an intent item scores 95.54 with `min_scorecard = 95` and one of its documents has one error finding
- **THEN** the scorecard floor gate passes, the error findings gate fails, and `evaluate_workspace_sdlc` reports `gates_passed = false`

#### Scenario: Item without a score
- **WHEN** no scoring rule selects a document of an intent item or a part of such a document
- **THEN** the item has no score and the scorecard floor gate passes with the detail `no score`

#### Scenario: Spec delta with only a rename
- **WHEN** the one proposed requirements specification of a live change has only one complete rename, and no document of the change has a finding with the severity error
- **THEN** the item has no error finding, and the error findings gate passes

### Requirement: Scoring inspector tab in the Knowledge Base reader and Review
WHILE a user views a document in the Knowledge Base reader or Review, the UI SHALL show a `Scoring` inspector tab after the `Comments` tab, with the score and the grade of the document, each scored part with its score, the lowest part, and each finding with its rule, its severity, its message and its points. WHILE viewing a mounted document outside the workspace, the tab SHALL state that a score is not available and SHALL show no scorecard.

#### Scenario: Scoring tab of a spec delta in Review
- **WHEN** a user opens `spec.md` of the change `add-status` in Review and selects the `Scoring` inspector tab
- **THEN** the tab shows `A` with the score, the three requirements with their scores, `Hide status` as the lowest part, and the findings `-8 openspec-requirement-no-scenario` and `-0.5 requirement-scenario-limit`, and the `Metadata` tab keeps its card with the gates

#### Scenario: Scoring tab is after the Comments tab of a main specification
- **WHEN** a user opens a current requirements specification such as `openspec/specs/contracts/commands/spec.md` in Review
- **THEN** the inspector shows the tabs `Metadata`, `Comments` and `Scoring` in that order

#### Scenario: Scoring tab is after the Comments tab of the Knowledge Base reader
- **WHEN** a user opens an in-workspace document in the Knowledge Base reader for the first time after the page opens
- **THEN** the inspector shows the tabs `Links`, `Comments` and `Scoring` in that order, with `Links` selected

#### Scenario: Mounted document outside workspace tree shows unavailable notice
- **WHEN** a user opens a document from a mount outside the workspace tree in the Knowledge Base reader and selects the `Scoring` tab
- **THEN** the `Scoring` tab states that a score is not available for the document, and the UI does not call `read_scorecard`

#### Scenario: Refused scorecard is visible in the Scoring tab
- **WHEN** the server refuses `read_scorecard` for the open document
- **THEN** the `Scoring` tab shows the message of the server and no score
