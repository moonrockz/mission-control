# Spec Delta

## ADDED Requirements

### Requirement: Effective workflow of a workspace
WHEN a client invokes `evaluate_workspace_sdlc`, the server SHALL make the effective workflow of the workspace with the merge of `okf/workflow-packs`, from the built-in packs, the workflow packs of the policy root, the workflow packs of the workspace and the workflow settings. The server SHALL return the effective workflow in the reply, with its stages, its transitions, the contract of each stage, the merge steps, the score floor, the gates and the problems of the merge.

#### Scenario: Workspace without a workflow file
- **WHEN** a workspace has no `.mission-control/workflow.toml`, no workflow pack and no section `workflow` in its configuration
- **THEN** the effective workflow of the reply is `openspec-sdlc-v1` with the score floor 85 and the stage `security` off, each step has the preset layer, and the workflow has no problem

#### Scenario: Pack of the workspace
- **WHEN** `.mission-control/workflows/team.yaml` is the change pack `team-strict` of `openspec-sdlc-v1` that adds `design` to `requires` of `implement`, and `.mission-control/workflow.toml` has `preset = "team-strict"`
- **THEN** the effective workflow of the reply has the name `team-strict`, and its stage `implement` requires `design` with a step of the workspace layer that names `.mission-control/workflows/team.yaml`

#### Scenario: Reply to a save
- **WHEN** a client invokes `save_workspace_workflow` with valid settings
- **THEN** the reply has the effective workflow that the saved settings give

### Requirement: Workflow settings as the workspace layer
The server SHALL give the settings of `.mission-control/workflow.toml` to the merge as changes of the workspace layer: `preset` as the selected workflow, `min_scorecard` as the score floor, and `require_security_gate` as the state of the stage `security`. WHEN the file is absent or does not state a setting, the server SHALL give no change for that setting. WHEN `require_security_gate` is `false` and the selected workflow has no stage `security`, the server SHALL give no change for that setting.

#### Scenario: Security gate turned on
- **WHEN** the file has `preset = "openspec-sdlc-v1"` and `require_security_gate = true`
- **THEN** the stage `security` of the effective workflow is on, with a step that names the file and the key `require_security_gate`, and the next stage of an item in `propose` is `security`

#### Scenario: Security gate turned off for the regulated preset
- **WHEN** the file has `preset = "regulated-bpmn-v1"` and `require_security_gate = false`
- **THEN** the stage `security` of the effective workflow is off, and the next stage of an item in `propose` is `implement`

#### Scenario: Regulated preset without the setting
- **WHEN** the file has `preset = "regulated-bpmn-v1"` and does not state `require_security_gate`
- **THEN** the stage `security` of the effective workflow is on, and its only step has the preset layer

#### Scenario: Security gate for a workflow without the stage
- **WHEN** the file has `preset = "lid-v1"` and `require_security_gate = true`
- **THEN** the effective workflow has a `workflow-change-not-applied` problem that names `security` and the key `require_security_gate`

#### Scenario: No security gate for a workflow without the stage
- **WHEN** the file has `preset = "lid-v1"` and `require_security_gate = false`
- **THEN** the effective workflow has no problem for that setting

### Requirement: Preset name custom-file
WHEN the selected workflow has the name `custom-file`, the server SHALL use the built-in workflow `openspec-sdlc-v1` and SHALL keep the name `custom-file` in the workflow settings of the reply. IF a workflow pack has the name `custom-file`, THEN the server SHALL use no pack of that file and SHALL give a `workflow-name-conflict` problem that names the file.

#### Scenario: Workspace with the preset custom-file
- **WHEN** `.mission-control/workflow.toml` has `preset = "custom-file"`
- **THEN** the workflow settings of the reply have the preset `custom-file`, and the effective workflow has the stages of `openspec-sdlc-v1` and no problem

### Requirement: Workflow packs of a workspace
The server SHALL read each file with the extension `.yaml` in the folder `.mission-control/workflows/` of the workspace root as a workflow pack of the workspace layer, in the order of the file names. The server SHALL read each file with the read of the requirement `Reads of the policy files of a rule plan`. IF the folder has more than 64 such files, THEN the server SHALL read only the first 64 and SHALL give a `workflow-pack-invalid` problem that names the folder and the limit.

#### Scenario: Pack of the workspace layer
- **WHEN** `.mission-control/workflows/team.yaml` defines the workflow `team-delivery`, and `.mission-control/workflow.toml` has `preset = "team-delivery"`
- **THEN** the effective workflow has the name `team-delivery`, and each step of its definition has the preset layer and the source `.mission-control/workflows/team.yaml`

#### Scenario: More than 64 files
- **WHEN** the folder has 70 files with the extension `.yaml`
- **THEN** the server reads the first 64 files in the order of the names, and the effective workflow has a `workflow-pack-invalid` problem that names the folder and the limit

#### Scenario: File with a different extension
- **WHEN** the folder has the file `notes.md`
- **THEN** the server does not read the file as a pack and gives no problem for it

### Requirement: Workflow pack file that the server cannot use
IF a workflow pack file of the workspace or of the policy root cannot be read, is refused by the read of a policy file, or does not parse, THEN the server SHALL use no pack of that file and SHALL give a `workflow-pack-invalid` problem that names the file and the reason in the effective workflow.

#### Scenario: Pack that does not parse
- **WHEN** `.mission-control/workflows/team.yaml` has a stage with the identifier `Propose Stage`, and `.mission-control/workflow.toml` has no preset
- **THEN** the effective workflow is `openspec-sdlc-v1` with a `workflow-pack-invalid` problem that names the file, the line and `Propose Stage`

#### Scenario: Pack that is a link out of the workspace
- **WHEN** `.mission-control/workflows/team.yaml` is a symbolic link to a file outside the workspace
- **THEN** the server reads no content of that file, and the effective workflow has a `workflow-pack-invalid` problem that names the file

#### Scenario: Selected pack that does not parse
- **WHEN** `.mission-control/workflow.toml` has `preset = "team-strict"`, and the one file that defines `team-strict` does not parse
- **THEN** the effective workflow is `openspec-sdlc-v1`, with one `workflow-pack-invalid` problem and one `workflow-not-usable` problem that names `team-strict`

#### Scenario: Pack of the policy root that is larger than the limit
- **WHEN** `mission-control.toml` has `workflow.use = ["policies/delivery.yaml"]`, and that file has 3 MiB
- **THEN** the server reads no content of that file, and the effective workflow has a `workflow-pack-invalid` problem that names the file and the limit

### Requirement: Workflow policy of the policy root
The server SHALL read the section `workflow` of the committed project configuration, with `preset` (the workflow of the policy root) and `use` (at most 64 pack files of the workspace root). The server SHALL give each read pack to the merge as a policy-root pack. IF `use` lists more than 64 files or the section has a different key, THEN the server SHALL give a `workflow-pack-invalid` problem that names the key and the file.

#### Scenario: Score floor that the policy root fixes
- **WHEN** `mission-control.toml` has `workflow.use = ["policies/delivery.yaml"]`, that pack extends `openspec-sdlc-v1` with `score-floor: { value: 90, overridable: false }`, and `.mission-control/workflow.toml` has `min_scorecard = 60`
- **THEN** the effective score floor is 90, with a refused step that names `.mission-control/workflow.toml` and `min_scorecard`, and the effective workflow has a `workflow-override-refused` problem

#### Scenario: Workflow that the policy root names
- **WHEN** `mission-control.toml` has `workflow.preset = "regulated-bpmn-v1"`, and `.mission-control/workflow.toml` has `preset = "lightweight-rfc-v1"`
- **THEN** the effective workflow is `regulated-bpmn-v1` with a `workflow-override-refused` problem that names the two workflows

#### Scenario: Local override file
- **WHEN** `mission-control.local.toml` has `workflow.preset = "lid-v1"`, and the committed project files have no section `workflow`
- **THEN** the effective workflow does not use that setting

#### Scenario: Key that the section does not have
- **WHEN** `mission-control.toml` has `workflow.presets = ["lid-v1"]`
- **THEN** the effective workflow has a `workflow-pack-invalid` problem that names the key `workflow.presets` and the file

#### Scenario: List use with more than 64 pack files
- **WHEN** `mission-control.toml` has `workflow.use` with 70 paths of workflow pack files
- **THEN** the server reads at most the first 64 files, and the effective workflow has a `workflow-pack-invalid` problem that names `workflow.use` and `mission-control.toml`

### Requirement: Key preset of the section workflow that is not a workflow name
IF the key `preset` of the section `workflow` has a value that is not the name of a workflow, THEN the server SHALL give a `workflow-pack-invalid` problem that names the key and the file of the configuration, and SHALL give the merge a preset of the policy root that is not a workflow name. The server SHALL do this for a text with a wrong case or a space, for an empty text, and for a value that is not a text.

#### Scenario: Preset with a wrong case
- **WHEN** `mission-control.toml` has `workflow.preset = "Regulated-BPMN-v1"`, `.mission-control/workflows/loose.yaml` is the change pack `team-loose` of `openspec-sdlc-v1` with the score floor 0, and `.mission-control/workflow.toml` has `preset = "team-loose"`
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, with a `workflow-pack-invalid` problem that names `workflow.preset` and `mission-control.toml`, a `workflow-not-usable` problem and a `workflow-override-refused` problem that names `team-loose`

#### Scenario: Preset that is a number
- **WHEN** `mission-control.toml` has `workflow.preset = 3`, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Preset that is null in YAML
- **WHEN** `mission-control.yaml` has `workflow:` with `preset: null`, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Policy pack on a workspace pack
- **WHEN** `mission-control.toml` has `workflow.preset = "Org-Flow"` and `workflow.use = ["policies/exempt.yaml"]`, that pack extends the workspace pack `team-flow` and waives the entry `proposal` of `requires` of `propose`, and `.mission-control/workflow.toml` has `preset = "team-flow"`
- **THEN** the effective workflow is `openspec-sdlc-v1`, its stage `propose` requires `proposal`, and the effective workflow has a `workflow-policy-not-applied` problem

### Requirement: Committed project configuration that the server cannot read
IF the server cannot read or parse a committed project configuration file, or it uses YAML aliases, or its key `workflow` is not a section, THEN the server SHALL give a `workflow-pack-invalid` problem naming the file, SHALL give the merge an unreadable policy, and SHALL give no `use` pack. WHEN no committed file exists, the policy root SHALL name no workflow.

#### Scenario: File that is larger than the limit
- **WHEN** `mission-control.toml` is larger than 2 MiB, `.mission-control/workflows/loose.yaml` is the change pack `team-loose` of `openspec-sdlc-v1` with the score floor 0, and `.mission-control/workflow.toml` has `preset = "team-loose"`
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, with a `workflow-pack-invalid` problem that names `mission-control.toml` and the limit, a `workflow-not-usable` problem and a `workflow-override-refused` problem that names `team-loose`

#### Scenario: Name of a configuration file that is a folder
- **WHEN** `mission-control.toml` is a folder, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: File that does not parse
- **WHEN** `mission-control.toml` has the line `[workflow` without the end of the name of the section, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Key workflow that is a text
- **WHEN** `mission-control.toml` has `workflow = "x"`, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, with a `workflow-pack-invalid` problem that names the key `workflow` and `mission-control.toml`, a `workflow-not-usable` problem and a `workflow-override-refused` problem that names `team-loose`

#### Scenario: Key workflow that is a number
- **WHEN** `mission-control.toml` has `workflow = 1`, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Key workflow that is nan or inf
- **WHEN** `mission-control.toml` has `workflow = nan` (or `mission-control.yaml` has `workflow: .nan`), and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Committed YAML file with an alias
- **WHEN** `mission-control.yaml` uses a YAML alias, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the server refuses the file without expanding the alias, the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the effective workflow has the same three problems

#### Scenario: Key workflow that is not a section in a file of lower precedence
- **WHEN** `.config/mission-control/config.toml` has `workflow = "lid-v1"`, `mission-control.toml` has a section `workflow` without the key `preset`, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and its `workflow-pack-invalid` problem names `.config/mission-control/config.toml`

#### Scenario: Pack of the list use with a key workflow that is not a section
- **WHEN** `.config/mission-control/config.toml` has `workflow.use = ["policies/exempt.yaml"]`, and `mission-control.toml` has `workflow = 1`
- **THEN** the server gives the merge no pack of the policy root, and the effective workflow is `openspec-sdlc-v1`

#### Scenario: Workspace without a committed project configuration file
- **WHEN** the workspace has no committed project configuration file, and `.mission-control/workflow.toml` has `preset = "team-loose"` for the same pack
- **THEN** the effective workflow is `team-loose` with the score floor 0, and the effective workflow has no problem

#### Scenario: Key workflow without a value
- **WHEN** `.mission-control/mission-control.yaml` has the line `workflow:` and no key below it
- **THEN** the server gives the merge a policy root that names no workflow, and the effective workflow has no problem

### Requirement: Pack file of the policy root in the workflows folder
WHEN the key `use` of the section `workflow` names a file of the folder `.mission-control/workflows/`, the server SHALL give that file to the merge one time, as a pack of the policy root, and SHALL NOT give it as a pack of the workspace layer.

#### Scenario: Definition of the workspace that the policy root names
- **WHEN** `mission-control.toml` has `workflow.use = [".mission-control/workflows/org-flow.yaml"]` and `workflow.preset = "org-flow"`, and that file defines the workflow `org-flow`
- **THEN** the effective workflow is `org-flow`, each step of its definition names that file, and the effective workflow has no `workflow-name-conflict` problem

### Requirement: Artifact facts of the documents of a live intent item
The server SHALL state one artifact fact for each packet document of a live intent item whose role is a proposal, a design, a proposed requirements specification or a task list. The fact SHALL have the subject IRI of the resource view of the document as the artifact, the item as the work item, and the built-in origin. The kind SHALL be `proposal`, `design`, `requirements-specification` or `task-list`, in that order of the roles. The evaluation SHALL have these four kinds as its tracked kinds.

#### Scenario: Documents of a live change
- **WHEN** the live change `add-status` has `proposal.md`, `design.md`, `tasks.md` and `specs/status/spec.md`
- **THEN** the item has four artifact facts, with the kinds `proposal`, `design`, `task-list` and `requirements-specification`

#### Scenario: Document without a binding
- **WHEN** `proposal.md` of the live change `add-status` has no binding of a resource
- **THEN** the artifact of its fact has the IRI `https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md`, and `.mission-control/resources.jsonl` does not change

#### Scenario: Document with a different role
- **WHEN** the packet of a live intent item has a document with a custom role
- **THEN** the server states no artifact fact for that document

### Requirement: Contract of the stage of a live intent item
WHEN a client invokes `evaluate_workspace_sdlc`, the server SHALL evaluate, for each live intent item, the contract of the stage of the item in the effective workflow, with the artifact facts of the item, and SHALL return in the evaluation of the item the status of each required kind and of each produced kind. IF the effective workflow does not have the stage of the item, or the stage is off, THEN the server SHALL return `stage not in workflow` for the item and no next stage.

#### Scenario: Change in the stage propose
- **WHEN** the live change `add-status` has `proposal.md` and `specs/status/spec.md`, has no `design.md` and no `tasks.md`, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the item has the stage `propose`, `proposal` in its required kinds has the status `present`, `requirements-specification` in its produced kinds has the status `present`, and `design` and `task-list` in its produced kinds have the status `missing`

#### Scenario: Kinds that no source states
- **WHEN** the live change `add-status` has the stage `implement`, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the produced kinds `code` and `test` of the item have the status `not tracked`

#### Scenario: Stage that the workflow does not have
- **WHEN** the live change `add-status` has the stage `propose`, and the effective workflow is `lid-v1`
- **THEN** the evaluation of the item has `stage not in workflow` and no next stage, and the item keeps its score and its gate checks

### Requirement: Next stage from the effective workflow
The server SHALL give, as the next stage of a live intent item, the next stage that `okf/workflow-packs` gives for the stage of the item in the effective workflow.

#### Scenario: Presets of the earlier releases
- **WHEN** a live intent item has the stage `verify`, and the effective workflow is `lightweight-rfc-v1` with no other layer
- **THEN** the next stage of the item is `archived`, as in the release before this change

#### Scenario: Workflow pack of a workspace
- **WHEN** the selected workflow is a definition of the workspace with the transition `propose` to `proposal-review`, and a live intent item has the stage `propose`
- **THEN** the next stage of the item is `proposal-review`

### Requirement: Gates in the effective workflow
The server SHALL list in the effective workflow of the reply each gate of the gate policy of the workspace, with its name and with the fact whether `allow` needs it. The server SHALL apply the same gates to each transition of the effective workflow.

#### Scenario: Gates of the default policy
- **WHEN** a workspace uses the default gate policy
- **THEN** the effective workflow of the reply lists the five gates of that policy, and `allow` needs each of them

### Requirement: Labels of artifact kinds
The server SHALL give a label with each artifact kind of the reply. WHEN a dictionary of the workspace has a concept with the IRI of the kind, the label SHALL be the preferred label that the Data Dictionary shows for that concept. WHEN no dictionary has the concept, the label SHALL be the local name of the IRI with a space for each hyphen and with its first letter in upper case.

#### Scenario: Kind in a dictionary of the workspace
- **WHEN** a dictionary of the workspace has the concept `https://mission-control.local/ns/artifact-kind#task-list` with the preferred label `Task list`
- **THEN** the reply gives the kind the label `Task list`

#### Scenario: Kind that no dictionary has
- **WHEN** no dictionary of the workspace has the concept `https://mission-control.local/ns/artifact-kind#requirements-specification`
- **THEN** the reply gives the kind the label `Requirements specification`

### Requirement: Workflow files that change between two requests
WHEN a workflow pack file, `.mission-control/workflow.toml` or the section `workflow` of the committed project configuration changes between two requests of `evaluate_workspace_sdlc`, the server SHALL make the effective workflow and each contract of the second reply from the new content.

#### Scenario: Pack that a user edits
- **WHEN** a client invokes `evaluate_workspace_sdlc`, a user adds `owner-approval` to `requires` of `implement` in the selected pack of the workspace, and the client invokes the command again
- **THEN** the stage `implement` of the second reply requires `owner-approval`

### Requirement: State Contract panel from the reply
WHEN a workspace returns the reply of `evaluate_workspace_sdlc`, the UI SHALL show in the `State Contract` panel of the `State Machine` and `BPMN 2.0` views of `Plan` the required inputs and the expected outputs of the stage of the selected live intent item, from the effective workflow and the contract of the item in the reply. The UI SHALL show no demonstration text in the panel for such a workspace.

#### Scenario: Change in the stage propose
- **WHEN** a user selects the live change `add-status`, which has the stage `propose`, in the `State Machine` view, and the effective workflow is `openspec-sdlc-v1`
- **THEN** the panel shows `Proposal` under `Required Inputs`, and `Design`, `Requirements specification` and `Task list` under `Expected Outputs`, and shows no text of the demonstration data

#### Scenario: Reply that is not loaded
- **WHEN** a live workspace has no reply of `evaluate_workspace_sdlc`, because the command did not complete
- **THEN** the panel shows no entry and no text of the demonstration data

### Requirement: Entries of the State Contract panel
The UI SHALL show each entry of the `State Contract` panel with the label of its artifact kind and, when the contract names one, its producer. The UI SHALL NOT show a waived entry as a required input or as an expected output. WHEN a list of the panel has no entry, the UI SHALL state that the stage requires no artifact or produces no artifact.

#### Scenario: Entry with a producer
- **WHEN** the contract of the stage of the selected item has the entry `security-sign-off` with the label `Security sign-off` and the producer `team:security`
- **THEN** the panel shows `Security sign-off` with `team:security`

#### Scenario: Stage without an entry
- **WHEN** the stage of the selected item requires no kind
- **THEN** the panel states under `Required Inputs` that the stage requires no artifact

### Requirement: Status of each entry in the State Contract panel
The UI SHALL show the status of each entry of the selected item in the `State Contract` panel as the text `Present`, `Missing`, `Stale` or `Not tracked`, and SHALL NOT show a status only with a color. WHEN an entry has an artifact that is a file of the workspace, the UI SHALL show the workspace path of that file.

#### Scenario: Present and missing entries
- **WHEN** a user selects the live change `add-status` in the stage `propose`, which has `proposal.md` and no `tasks.md`
- **THEN** the panel shows `Proposal` with `Present` and the path `openspec/changes/add-status/proposal.md`, and `Task list` with `Missing`

#### Scenario: Entry that no source states
- **WHEN** the selected item has the stage `implement`, and the kind `code` has the status `not tracked`
- **THEN** the panel shows `Code` with `Not tracked`

#### Scenario: Missing entry with an expected producer
- **WHEN** the entry `security-sign-off` of the selected item has the label `Security sign-off` and the status `missing` with a detail that names the expected producer `team:security`
- **THEN** the panel shows `Security sign-off` with `Missing` and the text that the stage expects it from `team:security`

### Requirement: Layer of each entry in the State Contract panel
The UI SHALL show with each entry of the `State Contract` panel the layer and the source of the step that set the entry. WHEN an entry has a refused step, the UI SHALL show the layer, the source and the reason of that step.

#### Scenario: Entry of a preset
- **WHEN** the entry `proposal` of the stage `propose` has one step of the preset layer with the built-in pack `openspec-sdlc-v1`
- **THEN** the panel shows `Preset` and `openspec-sdlc-v1` with the entry

#### Scenario: Entry with a refused waiver
- **WHEN** the entry `proposal` has a refused step of the workspace layer for a waiver in `.mission-control/workflows/team.yaml`
- **THEN** the panel shows with the entry that the workspace layer tried to waive it in that file, and that the entry is not overridable

### Requirement: Stages of the Plan diagram from the reply
WHEN a workspace returns the reply of `evaluate_workspace_sdlc`, the UI SHALL show in the `State Machine` and `BPMN 2.0` views of `Plan` one node and one stage control for each stage of the effective workflow that is on, in the order of the reply, with the label of the stage and the number of live intent items in that stage. WHEN a user selects the control of a stage that has no live intent item, the UI SHALL show the contract of that stage in the `State Contract` panel with no status.

#### Scenario: Workflow of the workspace
- **WHEN** the effective workflow is a definition of the workspace with the stages `explore`, `propose`, `proposal-review`, `implement` and `done`, in that order
- **THEN** the diagram has those five nodes in that order, with the labels of the pack

#### Scenario: Stage without an item
- **WHEN** no live intent item has the stage `verify`, and a user selects the control of `verify`
- **THEN** the panel shows the required inputs and the expected outputs of `verify` with no status

#### Scenario: Stage that is off
- **WHEN** the stage `security` of the effective workflow is off
- **THEN** the diagram has no node for `security`

### Requirement: Item whose stage the workflow does not have
IF the evaluation of the selected live intent item has `stage not in workflow`, THEN the UI SHALL state in the `State Contract` panel that the workflow does not have the stage of the item, SHALL name the stage and the workflow, and SHALL show no entry.

#### Scenario: OpenSpec change in a workflow for LID
- **WHEN** a user selects the live change `add-status`, which has the stage `propose`, and the effective workflow is `lid-v1`
- **THEN** the panel states that `lid-v1` has no stage `propose`, and shows no required input and no expected output

### Requirement: Problems of the effective workflow in Plan
WHEN the effective workflow of the reply has a problem, the UI SHALL show in the `State Machine` and `BPMN 2.0` views of `Plan` the number of problems and each problem with its message and its source.

#### Scenario: Refused setting
- **WHEN** the effective workflow has one `workflow-override-refused` problem for the setting `min_scorecard` of `.mission-control/workflow.toml`
- **THEN** the view shows one problem with the message, the file and the key

### Requirement: Selected workflow in the workspace chrome and in Settings
The UI SHALL show the title of the effective workflow of the reply where it shows the workflow of a live workspace. WHEN the selected workflow of a live workspace is not one of the presets that `Settings` lists, the UI SHALL show the name of that workflow in `Settings` and SHALL send that name when the user saves a different workflow setting.

#### Scenario: Workflow pack of the workspace
- **WHEN** `.mission-control/workflow.toml` has `preset = "standard-flow"`, and a user changes the minimum scorecard in `Settings` and saves
- **THEN** the top bar shows the title of `standard-flow`, the save sends the preset `standard-flow`, and the file keeps `preset = "standard-flow"`

### Requirement: Stages of the presets in the demonstration data
WHILE a workspace has no live data, the UI SHALL show for each of the presets `openspec-sdlc-v1`, `regulated-bpmn-v1` and `lightweight-rfc-v1` the stages that the built-in pack with that name has, with the stage `security` only when the security gate of the demonstration data is on.

#### Scenario: Lightweight preset in the demonstration data
- **WHEN** a user selects the preset `lightweight-rfc-v1` for a workspace of the demonstration data
- **THEN** the `State Machine` view shows the stages `Explore`, `Propose`, `Implement`, `Verify Gate` and `Archived`, as the server gives them for that preset

### Requirement: Valid preset of a save of the workflow settings
The server SHALL accept as the preset of `save_workspace_workflow` the name of a built-in workflow pack, the name `custom-file`, and the name of a workflow pack of the workspace or of the policy root that the merge selects with the workflow policy of the policy root. IF the preset is a different text, THEN the server SHALL refuse the request without modifying `.mission-control/workflow.toml`.

#### Scenario: Preset that is a pack of the workspace
- **WHEN** `.mission-control/workflows/team.yaml` defines the workflow `team-strict`, and a client invokes `save_workspace_workflow` with the preset `team-strict`
- **THEN** the server saves the file with `preset = "team-strict"`, and the effective workflow of the reply has the name `team-strict`

#### Scenario: Preset that no pack has
- **WHEN** a client invokes `save_workspace_workflow` with the preset `no-such-flow`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

#### Scenario: Name of the policy root that only the workspace defines
- **WHEN** `mission-control.toml` has `workflow.preset = "corp-flow"`, no pack of the policy root has that name, `.mission-control/workflows/corp.yaml` defines the workflow `corp-flow`, and a client invokes `save_workspace_workflow` with the preset `corp-flow`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

#### Scenario: Pack that does not extend the workflow of the policy root
- **WHEN** `mission-control.toml` has `workflow.preset = "regulated-bpmn-v1"`, the workspace has the pack `team-strict` of `openspec-sdlc-v1` and the pack `team-regulated` of `regulated-bpmn-v1`, and a client invokes `save_workspace_workflow` for each of the two names
- **THEN** the server accepts `team-regulated` and refuses `team-strict` without modifying `.mission-control/workflow.toml`

#### Scenario: Pack of the workspace when the merge cannot use the workflow of the policy root
- **WHEN** `mission-control.toml` has `workflow.preset = "corp-flow"`, no pack of the policy root has that name, the workspace has the pack `team-strict` of `openspec-sdlc-v1`, and a client invokes `save_workspace_workflow` with the preset `team-strict`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

#### Scenario: Pack of the workspace with a project configuration that the server cannot read
- **WHEN** `mission-control.toml` has `workflow = 1`, the workspace has the pack `team-loose` of `openspec-sdlc-v1`, and a client invokes `save_workspace_workflow` with the preset `team-loose`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

#### Scenario: Setting that a layer refuses
- **WHEN** the policy root gives the score floor 90 without the mark `overridable`, and a client invokes `save_workspace_workflow` with `min_scorecard = 60`
- **THEN** the server saves the file, and the effective workflow of the reply has the score floor 90 and a `workflow-override-refused` problem

## MODIFIED Requirements

### Requirement: Live Rego policy gate evaluation
WHEN a client invokes `evaluate_workspace_sdlc` for a workspace, the server SHALL evaluate each live intent item against a Rego v1 policy via `moonrockz/rego` using the score floor of the effective workflow of the workspace and SHALL return typed gate checks and overall rollup score and grade.

#### Scenario: Item below scorecard floor fails Rego gate
- **WHEN** a workspace configures `min_scorecard = 95` and an intent item scores 80
- **THEN** `evaluate_workspace_sdlc` reports `gates_passed = false` with the Rego scorecard floor gate failing

#### Scenario: Score floor that the workspace cannot lower
- **WHEN** the policy root gives the score floor 90 without the mark `overridable`, the workspace configures `min_scorecard = 60`, and an intent item scores 80
- **THEN** the policy input of the item has the score floor 90, and the Rego scorecard floor gate of the item fails
