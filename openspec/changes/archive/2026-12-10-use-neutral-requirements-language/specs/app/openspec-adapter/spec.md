# Spec Delta

## ADDED Requirements

### Requirement: Changes of requirements
The OpenSpec adapter SHALL give each requirement of a delta section with the operation `ADDED`, `MODIFIED` or `REMOVED` the change `Added`, `Modified` or `Removed`. The OpenSpec adapter SHALL give no change to a requirement of a main specification, to a requirement of a spec delta that is in no delta section, and to a requirement heading in a `RENAMED Requirements` section.

#### Scenario: Modified requirement
- **WHEN** a spec delta has `### Requirement: Score floor` in the section `## MODIFIED Requirements`
- **THEN** the requirement `Score floor` has the change `Modified`

#### Scenario: Requirement heading in a rename section
- **WHEN** a spec delta has `### Requirement: Score floor` in the section `## RENAMED Requirements`
- **THEN** the requirement `Score floor` has no change

#### Scenario: Requirement before the first delta section
- **WHEN** a spec delta has `### Requirement: Score floor` before its first heading of level 2
- **THEN** the requirement `Score floor` has no change

#### Scenario: Requirement of a main specification
- **WHEN** the main specification `openspec/specs/app/gates/spec.md` has `### Requirement: Score floor`
- **THEN** the requirement `Score floor` has no change

### Requirement: Renamed requirements from rename lines
The OpenSpec adapter SHALL give one requirement for each complete rename that the structured view has for a `RENAMED Requirements` section. That requirement SHALL have the title of the `TO:` line, the change `Renamed` with the title of the `FROM:` line as the earlier title, no text and no scenario. The OpenSpec adapter SHALL give the requirements of a document in the order of their lines. The OpenSpec adapter SHALL give no requirement for an incomplete rename.

#### Scenario: One rename
- **WHEN** a spec delta has `## RENAMED Requirements`, then `- FROM: ### Requirement: Minimum score` and `- TO: ### Requirement: Score floor`
- **THEN** the document has one requirement with the title `Score floor`, the change `Renamed` and the earlier title `Minimum score`

#### Scenario: Rename and a modified requirement
- **WHEN** a spec delta has `### Requirement: Gate report` in `## MODIFIED Requirements`, and then the rename of `Minimum score` to `Score floor` in `## RENAMED Requirements`
- **THEN** the document has the requirement `Gate report` with the change `Modified`, and then the requirement `Score floor` with the change `Renamed`

#### Scenario: Rename with no TO line
- **WHEN** a `RENAMED Requirements` section has the line `- FROM: ### Requirement: Minimum score` and no `TO:` line
- **THEN** the document has no requirement for that line

### Requirement: Missing artifact diagnostic of a requirements specification
WHEN the server writes a diagnostic of the kind `MissingArtifact` for the role of a requirements specification, the server SHALL write the kind text `missing_artifact:Requirements specification (proposed)` for the baseline `Proposed`, and `missing_artifact:Requirements specification (current)` for the baseline `Current`.

#### Scenario: Missing proposed specification
- **WHEN** a projection has a `MissingArtifact` diagnostic for the role of a requirements specification with the baseline `Proposed`
- **THEN** the kind of the diagnostic in the reply is `missing_artifact:Requirements specification (proposed)`

#### Scenario: Missing design
- **WHEN** a projection has a `MissingArtifact` diagnostic for the role `Design`
- **THEN** the kind of the diagnostic in the reply is `missing_artifact:Design`

## MODIFIED Requirements

### Requirement: OpenSpec adapter implements canonical IntentAdapter
The server SHALL provide an `OpenSpecIntentAdapter` implementing `@intent.IntentAdapter` with adapter identifier `openspec` that maps workspace OpenSpec documents into a canonical `IntentProjection`.

#### Scenario: Active OpenSpec change parsed into reading packet
- **WHEN** `OpenSpecIntentAdapter` projects `openspec/changes/add-audit/proposal.md`, `design.md`, `specs/audit/spec.md`, and `tasks.md`
- **THEN** the projection contains one `IntentItem` with slug `add-audit`, canonical reading packet documents in role order, `specs/audit/spec.md` as a requirements specification with the baseline `Proposed`, parsed requirements, and parsed checklist task progress

#### Scenario: Archived changes excluded from active items
- **WHEN** `openspec/changes/archive/2026-12-05-old/proposal.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` omits archived change directories from active `IntentItem`s

#### Scenario: Main specs collected separately
- **WHEN** `openspec/specs/cli/version/spec.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` collects it as a requirements specification with the baseline `Current` in `IntentProjection::specs`

### Requirement: OpenSpec adapter reads the OpenSpec projection
The OpenSpec adapter SHALL make the requirements of a spec delta and of a main specification, and the task items of a task list, from the structured view that the OpenSpec profile gives for the resource view of the document. The server SHALL have no parser of its own for the requirements, the scenarios or the tasks of an OpenSpec document.

#### Scenario: Section heading in lower case
- **WHEN** a spec delta has the heading `## added requirements` and then `### Requirement: Score floor`
- **THEN** the document has one requirement with the change `Added` and the title `Score floor`

#### Scenario: Requirement heading in a code block
- **WHEN** a spec delta has a fenced code block with the line `### Requirement: Example`
- **THEN** the document has no requirement with the title `Example`

#### Scenario: Requirement heading without a name
- **WHEN** a spec delta has the heading `### Requirement:` with no name
- **THEN** the document has no requirement for that heading

#### Scenario: Requirement fact of a workspace pack
- **WHEN** a classifier of a rule pack of the workspace gives a section of a spec delta the facts `type: Requirement` and `name: Extra`
- **THEN** the document has no requirement with the title `Extra`

### Requirement: OpenSpec adapter views from text snapshots
The OpenSpec adapter SHALL use the view that the request made from the text snapshot of a document. WHEN the request has no such view, the OpenSpec adapter SHALL make the view from that text snapshot with the pure view function of the server and a prepared context. The OpenSpec adapter SHALL read no file and SHALL NOT call the command `read_resource_view`. The prepared context SHALL have the classifiers of the rule plan of the bundle of the document and the host limits for Rego classifiers.

#### Scenario: File that changes after the snapshot
- **WHEN** the server collects the text of a spec delta that has the requirement `Score floor`, and the file loses that requirement before the projection runs
- **THEN** the document of the projection has the requirement `Score floor`

#### Scenario: One evaluation for each document in a scoring request
- **WHEN** a request projects the intent of a workspace and scores its live items, and a Rego classifier of a rule pack of the workspace that counts its evaluations applies to a spec delta
- **THEN** the classifier runs one time for that spec delta in that request, and the projection and the scorecard read the same view

#### Scenario: Rego classifier of a workspace pack at a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs as many steps for a spec delta as the host limit for one classifier
- **THEN** the projection has no `ParseProblem` diagnostic for that document

#### Scenario: Rego classifier of a workspace pack above a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs one step more for a spec delta than the host limit for one classifier
- **THEN** the document has its requirements, and the projection has one `ParseProblem` diagnostic for the document that names the classifier and the host limit

### Requirement: Requirement text from the OpenSpec projection
The OpenSpec adapter SHALL give each requirement its text from the structured view, with each line break and the white space around it replaced by one space.

#### Scenario: Text on two lines
- **WHEN** the text of a requirement has the line `WHEN a score is below the floor,` and the line `the gate SHALL fail.`
- **THEN** the text of the requirement is `WHEN a score is below the floor, the gate SHALL fail.`

### Requirement: Classifier problems as diagnostics
IF the resource view of an OpenSpec document has a fact with the key `classifier-problem` about the full resource, THEN the OpenSpec adapter SHALL record one diagnostic of the kind `ParseProblem` for the document for each origin of that fact that is not the resource itself, with the value of the fact as its message. The OpenSpec adapter SHALL record that diagnostic with no test of the trust of a rule layer and with no test of the settings of the rule `rego-classifier-failed`.

#### Scenario: Rename classifier that fails
- **WHEN** the classifier `openspec-renames` fails for a spec delta that has the requirement `Score floor`
- **THEN** the document has the requirement `Score floor`, and the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Frontmatter field with the key
- **WHEN** a main specification has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the document has no `ParseProblem` diagnostic

#### Scenario: Frontmatter field equal to a failure
- **WHEN** the classifier `openspec-renames` fails for a spec delta, and the frontmatter of that document has the field `classifier-problem` with the same value as the problem
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Policy root that turns off the finding
- **WHEN** the policy root of the workspace turns off the rule `rego-classifier-failed`, and the classifier `openspec-renames` fails for a spec delta
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

## REMOVED Requirements

### Requirement: Kinds of requirement deltas
**Reason**: The canonical model has a requirement with an optional change in place of a requirement delta with a kind. The requirement `Changes of requirements` holds the rule with the new names, and it gives no change where this requirement gave the kind `Added`: to a requirement of a main specification, and to a requirement of a spec delta that is in no delta section.
**Migration**: Read the change of a requirement, and handle a requirement that has no change. See the requirement `Changes of requirements`.
