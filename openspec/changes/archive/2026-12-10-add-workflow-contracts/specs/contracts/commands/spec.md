# Spec Delta

## ADDED Requirements

### Requirement: Effective workflow on the wire
The contracts SHALL give each `WorkspaceSdlc` reply one effective workflow, with its name, its title, its score floor, its stages in the order of the definition, its transitions, its gates and its problems. Each stage SHALL have its identifier, its label, the fact whether it is on, its mark `overridable`, its merge steps, and the entries of its required kinds and of its produced kinds. The score floor SHALL have its value, its mark and its merge steps.

#### Scenario: Effective workflow round-trip
- **WHEN** the server encodes a `WorkspaceSdlc` reply whose effective workflow has six stages, one stage that is off, five transitions, five gates and one problem, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Reply of the release before this change
- **WHEN** a caller decodes a `WorkspaceSdlc` reply without an effective workflow, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply to a save of the workflow settings
- **WHEN** the server encodes the reply of `save_workspace_workflow`
- **THEN** the reply has an effective workflow in the same form as the reply of `evaluate_workspace_sdlc`

### Requirement: Contract entries on the wire
The contracts SHALL give each entry of a contract on the wire with its artifact kind, which has the IRI and the label of the kind, with its producer when the entry has one, with its mark `overridable`, with the fact whether it is waived, and with its merge steps. The contracts SHALL write a producer as the text of the OKF actor.

#### Scenario: Entry with a producer
- **WHEN** the server encodes the entry `security-sign-off` with the producer team `security`, without the mark and with one step of the preset layer
- **THEN** the JSON of the entry has `"artifact_kind":{"iri":"https://mission-control.local/ns/artifact-kind#security-sign-off","label":"Security sign off"}`, `"producer":"team:security"`, `"overridable":false` and `"waived":false`

#### Scenario: Entry without a producer
- **WHEN** the server encodes an entry that has no producer
- **THEN** the JSON of the entry has no producer, and the UI decodes an entry without a producer

### Requirement: Merge steps on the wire
The contracts SHALL write each merge step with its layer, its source, its change and its result. The layer SHALL be a union of `Preset`, `PolicyRoot` and `Workspace`. The source SHALL be a union of `BuiltIn` with the name of a pack, `PackFile` with a workspace path, and `Setting` with a file and a key. The result SHALL be a union of `Applied`, `Refused` with a reason and `NotApplied` with a reason. The contracts SHALL write each of these unions in the union encoding of the coding standards.

#### Scenario: Step of a refused setting
- **WHEN** the server encodes the step of the setting `min_scorecard` of `.mission-control/workflow.toml` that gives the score floor 60 and that the merge refused because the score floor is not overridable
- **THEN** the JSON is `{"layer":"Workspace","source":{"Setting":{"file":".mission-control/workflow.toml","key":"min_scorecard"}},"change":{"ScoreFloorSet":60},"result":{"Refused":"NotOverridable"}}`

#### Scenario: Step of a built-in pack
- **WHEN** the server encodes the step with which the pack `openspec-sdlc-v1` defines an entry
- **THEN** the JSON is `{"layer":"Preset","source":{"BuiltIn":"openspec-sdlc-v1"},"change":"Defined","result":"Applied"}`

#### Scenario: Step with a tag field
- **WHEN** a caller decodes a step whose source is `{"kind":"setting","file":".mission-control/workflow.toml","key":"min_scorecard"}`
- **THEN** JSON decoding fails with a JSON decode error

### Requirement: Changes and reasons of a merge step on the wire
The contracts SHALL write the change of a merge step as a union of `Defined`, `EntryAdded`, `ProducerSet` with the text of the producer, `Waived`, `ScoreFloorSet` with the value, `StageTurnedOn`, `StageTurnedOff` and `MarkSet` with the mark. The contracts SHALL write the reason of a refused step as a union of `NotOverridable`, `MarkNotPermitted` and `InitialStage`, and the reason of a step that is not applied as `SameValue`.

#### Scenario: Refused mark of the workspace layer
- **WHEN** the server encodes the step of a workspace pack that gives an entry the mark `overridable` and that the merge refused
- **THEN** the JSON of the step has `"change":{"MarkSet":true}` and `"result":{"Refused":"MarkNotPermitted"}`

#### Scenario: Setting with the same value
- **WHEN** the server encodes the step of the setting `min_scorecard` that gives the score floor that the workflow already has
- **THEN** the JSON of the step has `"result":{"NotApplied":"SameValue"}`

#### Scenario: Change that is not known
- **WHEN** a caller decodes a step with `"change":"Removed"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Problems of an effective workflow on the wire
The contracts SHALL give each problem of an effective workflow one code and one message. The code SHALL be a union of `OverrideRefused`, `ChangeRefused`, `ChangeNotApplied`, `NameConflict`, `NotUsable`, `PolicyNotApplied` and `PackInvalid`. The contracts SHALL give with a problem the source of the change when the problem has one. IF a problem has a code that is not one of these, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Problems round-trip
- **WHEN** the server encodes an effective workflow with one problem of each code, and the UI decodes it
- **THEN** each decoded problem has the code, the message and the source that the server gave

#### Scenario: Problem code that is not known
- **WHEN** a caller decodes an effective workflow in which a problem has the code `Other`
- **THEN** JSON decoding fails with a validation error

### Requirement: Contract of an item on the wire
The contracts SHALL give each item evaluation of a `WorkspaceSdlc` reply the contract of the stage of the item, as a union of `StageNotInWorkflow` and `Evaluated`, which has the status entries of the required kinds and of the produced kinds. Each status entry SHALL have the artifact kind, the status as a union of `Present`, `Stale`, `Missing` and `NotTracked`, and the artifacts that count for the entry.

#### Scenario: Evaluated contract
- **WHEN** the server encodes the contract of an item whose one required kind `proposal` is present with the file `openspec/changes/add-status/proposal.md` and the built-in origin, and that has no produced kind
- **THEN** the JSON is `{"Evaluated":{"requires":[{"artifact_kind":{"iri":"https://mission-control.local/ns/artifact-kind#proposal","label":"Proposal"},"status":"Present","artifacts":[{"iri":"https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md","path":"openspec/changes/add-status/proposal.md","origin":"BuiltIn"}]}],"produces":[]}}`

#### Scenario: Stage that the workflow does not have
- **WHEN** the server encodes the contract of an item whose stage the effective workflow does not have
- **THEN** the JSON is the string `"StageNotInWorkflow"`

### Requirement: Detail of a status entry on the wire
WHEN the evaluation gives a detail for a status entry, the contracts SHALL write the detail as the union case `ProducerExpected` with the text of the expected producer. IF a status entry has a detail and a status that is not `Missing`, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Missing entry with an expected producer
- **WHEN** the server encodes a status entry of the kind `security-sign-off` with the status `missing` and the expected producer `team:security`
- **THEN** the JSON of the entry has `"status":"Missing"`, `"artifacts":[]` and `"detail":{"ProducerExpected":"team:security"}`

#### Scenario: Status entry without a detail
- **WHEN** the server encodes a status entry that has no detail
- **THEN** the JSON of the entry has no detail, and the UI decodes an entry without a detail

#### Scenario: Detail with a status that is not missing
- **WHEN** a caller decodes a status entry with `"status":"Present"` and `"detail":{"ProducerExpected":"team:security"}`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Item evaluation of the release before this change
- **WHEN** a caller decodes an item evaluation without a contract, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

### Requirement: Artifacts of a status entry on the wire
The contracts SHALL give each artifact of a status entry with its IRI, with its workspace path when it is a file of the workspace, and with the origin of its fact in the form of the requirement `Fact origin on the wire`. IF an artifact has an IRI that is not an absolute IRI, or an origin that is not valid, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Artifact that is not a file of the workspace
- **WHEN** the server encodes an artifact with the IRI `https://example.org/pull/12`, no workspace path and the origin of the policy root
- **THEN** the JSON is `{"iri":"https://example.org/pull/12","origin":"PolicyRoot"}`, and the UI decodes an artifact without a path

#### Scenario: Origin that is not valid
- **WHEN** a caller decodes an artifact with `"origin":"Adapter"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Validation of an effective workflow on decode
IF an effective workflow on the wire has a name or a stage identifier that is not a valid name of `okf/workflow-packs`, two stages with one identifier, a score floor that is not from 0 through 100, a transition with an end that is not a stage of the workflow, or an artifact kind whose IRI is not an absolute IRI, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Transition to a stage that the workflow does not have
- **WHEN** a caller decodes an effective workflow with the stages `explore` and `propose` and a transition from `propose` to `review`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score floor out of range
- **WHEN** a caller decodes an effective workflow with the score floor 150
- **THEN** JSON decoding fails with a validation error

#### Scenario: Kind that is not an IRI
- **WHEN** a caller decodes a contract entry whose artifact kind has the IRI `task list`
- **THEN** JSON decoding fails with a validation error
