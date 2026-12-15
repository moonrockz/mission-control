## MODIFIED Requirements

### Requirement: State Contract panel from the reply
WHEN a workspace returns the reply of `evaluate_workspace_sdlc`, the UI SHALL show in the `State Contract` panel of the `State Machine` and `BPMN 2.0` views of `Process` the required inputs and the expected outputs of the inspected stage of the effective workflow. The UI SHALL use item status only for the selected item in its own stage. The UI SHALL show no demonstration text in the panel for such a workspace.

#### Scenario: Change in the stage propose
- **WHEN** a user selects the live change `add-status`, which has the stage `propose`, in the `State Machine` view, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the panel shows `Proposal` under `Required Inputs`, and `Design`, `Requirements specification` and `Task list` under `Expected Outputs`, and shows no text of the demonstration data

#### Scenario: Reply that is not loaded
- **WHEN** a live workspace has no reply of `evaluate_workspace_sdlc`, because the command did not complete
- **THEN** the panel shows no entry and no text of the demonstration data

### Requirement: Stages of the Plan diagram from the reply
WHEN a workspace returns the reply of `evaluate_workspace_sdlc`, the UI SHALL show in the `State Machine` and `BPMN 2.0` views of `Process` one selectable node for each stage of the effective workflow that is on, in the order of the reply, with the label of the stage and the number of live intent items when positive. WHEN a user selects the control of a stage that has no live intent item, the UI SHALL show the contract of that stage in the `State Contract` panel with no status.

#### Scenario: Workflow of the workspace
- **WHEN** the effective workflow is a definition of the workspace with the stages `explore`, `propose`, `proposal-review`, `implement` and `done`, in that order
- **THEN** the diagram has those five nodes in that order, with the labels of the pack

#### Scenario: Stage without an item
- **WHEN** no live intent item has the stage `verify`, and a user selects the control of `verify`
- **THEN** the panel shows the required inputs and the expected outputs of `verify` with no status

#### Scenario: Stage that is off
- **WHEN** the stage `security` of the effective workflow is off
- **THEN** the diagram has no node for `security`

### Requirement: Problems of the effective workflow in Plan
WHEN the effective workflow of the reply has a problem, the UI SHALL show in the `State Machine` and `BPMN 2.0` views of `Process` the number of problems and each problem with its message and its source.

#### Scenario: Refused setting
- **WHEN** the effective workflow has one `workflow-override-refused` problem for the setting `min_scorecard` of `.mission-control/workflow.toml`
- **THEN** the view shows one problem with the message, the file and the key

#### Scenario: Problem links reach Workflow
- **WHEN** a user follows a workflow problem from Plan
- **THEN** Process opens the affected workflow and preserves the Plan return path

## ADDED Requirements

### Requirement: Inspection preserves item identity
WHEN a user selects a different stage, the UI SHALL show that stage's contract without item status and keep the original work selected.

#### Scenario: Two populated stages and one empty stage
- **WHEN** a user with work in Propose inspects a populated Review stage, switches representations and then inspects an empty stage
- **THEN** neither stage inherits Propose status or selects another item, and Back restores the original work
