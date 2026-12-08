# app/openspec-adapter Specification

## Purpose
Parse live OpenSpec changes and main specifications from a workspace into canonical intent projections and surface them in the server RPC and web UI.

## Requirements

### Requirement: OpenSpec adapter implements canonical IntentAdapter
The server SHALL provide an `OpenSpecIntentAdapter` implementing `@intent.IntentAdapter` with adapter identifier `openspec` that maps workspace OpenSpec documents into a canonical `IntentProjection`.

#### Scenario: Active OpenSpec change parsed into reading packet
- **WHEN** `OpenSpecIntentAdapter` projects `openspec/changes/add-audit/proposal.md`, `design.md`, `specs/audit/spec.md`, and `tasks.md`
- **THEN** the projection contains one `IntentItem` with slug `add-audit`, canonical reading packet documents in role order, parsed requirement deltas, and parsed checklist task progress

#### Scenario: Archived changes excluded from active items
- **WHEN** `openspec/changes/archive/2026-12-05-old/proposal.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` omits archived change directories from active `IntentItem`s

#### Scenario: Main specs collected separately
- **WHEN** `openspec/specs/cli/version/spec.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` collects it as a `MainSpec` document in `IntentProjection::specs`

### Requirement: Symlink-confined OpenSpec workspace traversal
WHEN the server inspects a workspace for OpenSpec intent, the server SHALL traverse `openspec/changes/` and `openspec/specs/` through pure `Inquiry` steps and SHALL refuse to read any directory or file whose canonical real path escapes the workspace root.

#### Scenario: Symlink escape skipped with diagnostic
- **WHEN** a file inside `openspec/changes/escape/proposal.md` resolves outside the workspace root
- **THEN** the server skips reading the escaped file and records a parse diagnostic in the returned `WorkspaceIntent`

### Requirement: Live workspace intent RPC
WHEN a client invokes `list_workspace_intent` with a valid `WorkspaceRef`, the server SHALL inspect the target workspace and SHALL return a `WorkspaceIntent` reply containing its live items, main specs, and diagnostics.

#### Scenario: Unknown workspace refused
- **WHEN** a client invokes `list_workspace_intent` for an unknown project or workspace ID
- **THEN** the server refuses the call with a human-readable message

### Requirement: Live OpenSpec display in web UI
WHEN the active workspace has live OpenSpec changes returned by `list_workspace_intent`, the UI SHALL display those live changes, stages, reading packet documents, and task counts in Plan, Build, and Review.

#### Scenario: Real OpenSpec change visible in Plan and Review
- **WHEN** a user opens a workspace containing `openspec/changes/add-live-audit/`
- **THEN** the Plan perspective lists the live change title and the Review perspective renders its live reading packet documents

### Requirement: OpenSpec adapter reads the OpenSpec projection
The OpenSpec adapter SHALL make the requirement deltas of a spec delta and of a main specification, and the task items of a task list, from the structured view that the OpenSpec profile gives for the resource view of the document. The server SHALL have no parser of its own for the requirements, the scenarios or the tasks of an OpenSpec document.

#### Scenario: Section heading in lower case
- **WHEN** a spec delta has the heading `## added requirements` and then `### Requirement: Score floor`
- **THEN** the document has one requirement delta with the kind `Added` and the title `Score floor`

#### Scenario: Requirement heading in a code block
- **WHEN** a spec delta has a fenced code block with the line `### Requirement: Example`
- **THEN** the document has no requirement delta with the title `Example`

#### Scenario: Requirement heading without a name
- **WHEN** a spec delta has the heading `### Requirement:` with no name
- **THEN** the document has no requirement delta for that heading

#### Scenario: Requirement fact of a workspace pack
- **WHEN** a classifier of a rule pack of the workspace gives a section of a spec delta the facts `type: Requirement` and `name: Extra`
- **THEN** the document has no requirement delta with the title `Extra`

### Requirement: OpenSpec adapter views from text snapshots
The OpenSpec adapter SHALL use the view that the request made from the text snapshot of a document. WHEN the request has no such view, the OpenSpec adapter SHALL make the view from that text snapshot with the pure view function of the server and a prepared context. The OpenSpec adapter SHALL read no file and SHALL NOT call the command `read_resource_view`. The prepared context SHALL have the classifiers of the rule plan of the bundle of the document and the host limits for Rego classifiers.

#### Scenario: File that changes after the snapshot
- **WHEN** the server collects the text of a spec delta that has the requirement `Score floor`, and the file loses that requirement before the projection runs
- **THEN** the document of the projection has the requirement delta `Score floor`

#### Scenario: One evaluation for each document in a scoring request
- **WHEN** a request projects the intent of a workspace and scores its live items, and a Rego classifier of a rule pack of the workspace that counts its evaluations applies to a spec delta
- **THEN** the classifier runs one time for that spec delta in that request, and the projection and the scorecard read the same view

#### Scenario: Rego classifier of a workspace pack at a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs as many steps for a spec delta as the host limit for one classifier
- **THEN** the projection has no `ParseProblem` diagnostic for that document

#### Scenario: Rego classifier of a workspace pack above a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs one step more for a spec delta than the host limit for one classifier
- **THEN** the document has its requirement deltas, and the projection has one `ParseProblem` diagnostic for the document that names the classifier and the host limit

### Requirement: Kinds of requirement deltas
The OpenSpec adapter SHALL give each requirement of a delta section the kind of the operation of that section. The OpenSpec adapter SHALL give the kind `Added` to each requirement of a main specification and to each requirement of a spec delta that is in no delta section.

#### Scenario: Modified requirement
- **WHEN** a spec delta has `### Requirement: Score floor` in the section `## MODIFIED Requirements`
- **THEN** the requirement delta `Score floor` has the kind `Modified`

#### Scenario: Requirement before the first delta section
- **WHEN** a spec delta has `### Requirement: Score floor` before its first heading of level 2
- **THEN** the requirement delta `Score floor` has the kind `Added`

### Requirement: Requirement text from the OpenSpec projection
The OpenSpec adapter SHALL give each requirement delta the text of the requirement from the structured view, with each line break and the white space around it replaced by one space.

#### Scenario: Text on two lines
- **WHEN** the text of a requirement has the line `WHEN a score is below the floor,` and the line `the gate SHALL fail.`
- **THEN** the text of the requirement delta is `WHEN a score is below the floor, the gate SHALL fail.`

### Requirement: Scenario clauses from the OpenSpec projection
The OpenSpec adapter SHALL give each scenario its title, the text of its WHEN clauses and the text of its THEN clauses from the structured view. WHEN a scenario has more than one clause of one kind, the OpenSpec adapter SHALL join the texts of those clauses with the word `AND` between them.

#### Scenario: AND clause
- **WHEN** a scenario has `- **WHEN** a score is 80` and then `- **AND** the floor is 90`
- **THEN** the WHEN text of the scenario is `a score is 80 AND the floor is 90`

#### Scenario: GIVEN clause
- **WHEN** a scenario has `- **GIVEN** a gate with a floor` and then `- **THEN** the gate fails`
- **THEN** the WHEN text of the scenario is `a gate with a floor`

#### Scenario: Keyword that is not bold
- **WHEN** a scenario has the item `- WHEN a score is 80` with no `**` marks
- **THEN** the WHEN text of the scenario is empty

### Requirement: Task items from the OpenSpec projection
The OpenSpec adapter SHALL give one task item for each task of the structured view that has a text, in the order of the text of the task list. The task item SHALL have the number of the task as its code, or an empty code when the task has no number, the text of the task as its label, and the done flag of the task.

#### Scenario: Star mark
- **WHEN** a task list has the line `* [x] 2.1 Add the module`
- **THEN** the document has a task item with the code `2.1`, the label `Add the module` and the completed flag

#### Scenario: Mark that is not a letter x
- **WHEN** a task list has the line `- [~] 2.2 Wait for the review`
- **THEN** the document has a task item with the code `2.2` that is not completed

#### Scenario: First word that is not a task number
- **WHEN** a task list has the line `- [ ] 1. Write the docs`
- **THEN** the document has a task item with an empty code and the label `1. Write the docs`

### Requirement: Empty spec delta diagnostic
IF a spec delta has no requirement, no rename and no incomplete rename in its structured view, THEN the OpenSpec adapter SHALL record a diagnostic of the kind `EmptySpec` for the document.

#### Scenario: Delta with only renames
- **WHEN** a spec delta has only a `RENAMED Requirements` section with `- FROM: Legacy export` and `- TO: New export`
- **THEN** the projection has no `EmptySpec` diagnostic for that document

#### Scenario: Delta with no content
- **WHEN** a spec delta has only the heading `## ADDED Requirements`
- **THEN** the projection has one `EmptySpec` diagnostic for that document

### Requirement: Classifier problems as diagnostics
IF the resource view of an OpenSpec document has a fact with the key `classifier-problem` about the full resource, THEN the OpenSpec adapter SHALL record one diagnostic of the kind `ParseProblem` for the document for each origin of that fact that is not the resource itself, with the value of the fact as its message. The OpenSpec adapter SHALL record that diagnostic with no test of the trust of a rule layer and with no test of the settings of the rule `rego-classifier-failed`.

#### Scenario: Rename classifier that fails
- **WHEN** the classifier `openspec-renames` fails for a spec delta that has the requirement `Score floor`
- **THEN** the document has the requirement delta `Score floor`, and the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Frontmatter field with the key
- **WHEN** a main specification has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the document has no `ParseProblem` diagnostic

#### Scenario: Frontmatter field equal to a failure
- **WHEN** the classifier `openspec-renames` fails for a spec delta, and the frontmatter of that document has the field `classifier-problem` with the same value as the problem
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Policy root that turns off the finding
- **WHEN** the policy root of the workspace turns off the rule `rego-classifier-failed`, and the classifier `openspec-renames` fails for a spec delta
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`
