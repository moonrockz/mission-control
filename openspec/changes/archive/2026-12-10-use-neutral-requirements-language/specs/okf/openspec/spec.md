# Spec Delta

## ADDED Requirements

### Requirement: Baseline of a requirements specification
The OpenSpec profile SHALL derive the field `baseline` for each requirements specification of an `openspec/` tree: `current` for `specs/<capability>/spec.md`, and `proposed` for each spec delta of a change, also when the change is archived. The OpenSpec profile SHALL define the key `baseline` with the values `current` and `proposed` in its vocabulary.

#### Scenario: Main specification
- **WHEN** the tree has `openspec/specs/okf/documents/spec.md`
- **THEN** the full resource of that document has the fact `baseline: current` with the built-in origin

#### Scenario: Spec delta of an active change
- **WHEN** the tree has `openspec/changes/add-thing/specs/app/gates/spec.md`
- **THEN** the full resource of that document has the facts `baseline: proposed` and `state: active`

#### Scenario: Spec delta of an archived change
- **WHEN** the tree has `openspec/changes/archive/2026-01-01-first/specs/okf/documents/spec.md`
- **THEN** the full resource of that document has the facts `baseline: proposed` and `state: archived`

### Requirement: Kind of a requirements specification
The OpenSpec profile SHALL find the kind of a requirements specification from its type and its baseline together: a main specification for `current`, and a spec delta for `proposed`. The OpenSpec profile SHALL use one rule for a document, from its metadata, and for a resource view, from the facts about the full resource that the built-in origin trusts.

#### Scenario: View of a spec delta
- **WHEN** the resource view of `openspec/changes/add-thing/specs/app/gates/spec.md` has the facts `type: Requirements Specification` and `baseline: proposed` with the built-in origin
- **THEN** the checks of the profile that read a view handle the document as a spec delta

#### Scenario: Baseline fact of a bundle
- **WHEN** a classifier of a rule pack of the bundle `product` gives the full resource of that spec delta the fact `baseline: current`
- **THEN** the checks of the profile that read a view handle the document as a spec delta

#### Scenario: View without a baseline
- **WHEN** a resource view has the fact `type: Requirements Specification` and no fact `baseline` that the built-in origin trusts
- **THEN** the checks of the profile that read a view select no requirement of that document

### Requirement: Change facts of requirements
The OpenSpec profile SHALL give the fact `requirement-change` about each part of a proposed requirements specification that has the type `Requirement` and is inside a delta section with the operation `ADDED`, `MODIFIED` or `REMOVED`, from the facts that the built-in origin trusts. The value SHALL be `added`, `modified` or `removed`. The OpenSpec profile SHALL give no `requirement-change` fact about a different part, and SHALL NOT change the field `change`, which holds the name of a change.

#### Scenario: Requirement in a delta section
- **WHEN** a spec delta has `## MODIFIED Requirements` and then `### Requirement: Score floor`
- **THEN** the part of `Score floor` has the fact `requirement-change: modified` with the built-in origin

#### Scenario: Section heading in lower case
- **WHEN** a spec delta has the heading `## added requirements` and then `### Requirement: Score floor`
- **THEN** the part of `Score floor` has the fact `requirement-change: added`

#### Scenario: Requirement of a main specification
- **WHEN** a main specification has `### Requirement: Score floor` in its section `## Requirements`
- **THEN** the part of `Score floor` has no fact with the key `requirement-change`

#### Scenario: Delta heading in a main specification
- **WHEN** a main specification has `## MODIFIED Requirements` and then `### Requirement: Score floor`
- **THEN** the part of `Score floor` has no fact with the key `requirement-change`

#### Scenario: Baseline fact of a bundle
- **WHEN** a classifier of a rule pack of the bundle `product` gives a main specification the fact `baseline: proposed`, and the main specification has `## MODIFIED Requirements` and then `### Requirement: Score floor`
- **THEN** the part of `Score floor` has no fact with the key `requirement-change`

#### Scenario: Requirement heading in a rename section
- **WHEN** a spec delta has `## RENAMED Requirements` and then `### Requirement: Score floor`
- **THEN** the part of `Score floor` has no fact with the key `requirement-change`

#### Scenario: Operation fact of a bundle
- **WHEN** a classifier of a rule pack of the bundle `product` gives the section `Notes` of a spec delta the facts `type: Delta Section` and `operation: REMOVED`, and that section has `### Requirement: Old status`
- **THEN** the part of `Old status` has no fact `requirement-change` with the built-in origin

#### Scenario: Name of the change
- **WHEN** the spec delta `openspec/changes/add-status/specs/app/status/spec.md` has `## MODIFIED Requirements` and then `### Requirement: Score floor`
- **THEN** the full resource has the fact `change: add-status`, and the part of `Score floor` has the fact `requirement-change: modified` and no fact with the key `change`

### Requirement: Change facts agree with the structured content
The OpenSpec profile SHALL give, for each requirement that the structured content of a proposed requirements specification has in a delta section with the operation `ADDED`, `MODIFIED` or `REMOVED`, a `requirement-change` fact whose value is that operation in lower case.

#### Scenario: Specifications of this repository
- **WHEN** a test makes the resource view and the structured content of each spec delta below `openspec/`
- **THEN** each requirement of such a delta section of the structured content has a `requirement-change` fact with the operation of that section in lower case

### Requirement: Earlier type names of the native form
IF a native concept has the type `Specification` or the type `Spec Delta`, THEN the `openspec-invalid-name` rule SHALL report a finding that names the type `Requirements Specification` and the `baseline` value to use, `current` or `proposed`. IF a caller exports a bundle that has such a concept, THEN the library SHALL fail the export with an error that names the earlier type, the type `Requirements Specification` and that `baseline` value.

#### Scenario: Native concept with the type Spec Delta
- **WHEN** a native concept has the frontmatter `type: Spec Delta`, `change: add-thing` and `capability: app/gates`
- **THEN** validation reports `openspec-invalid-name` with a message that names `Requirements Specification` and `baseline: proposed`

#### Scenario: Native concept with the type Specification
- **WHEN** a native concept has the frontmatter `type: Specification` and `capability: app/gates`
- **THEN** validation reports `openspec-invalid-name` with a message that names `Requirements Specification` and `baseline: current`

#### Scenario: Export of a concept with an earlier type name
- **WHEN** a caller exports a native bundle that has a concept with the frontmatter `type: Spec Delta`, `change: add-thing` and `capability: app/gates`
- **THEN** the export fails with an error that names the path of the concept, `Spec Delta`, `Requirements Specification` and `baseline: proposed`, and the caller gets no plan

## MODIFIED Requirements

### Requirement: OpenSpec tree as a bundle
The library SHALL ship an OpenSpec profile that loads an `openspec/` tree as an OKF bundle. It SHALL classify `specs/<capability>/spec.md` as a Requirements Specification with the baseline `current`, the `proposal.md` of each change as its Change, the `design.md` and `tasks.md` of the change as Design and Tasks, and each spec delta of the change as a Requirements Specification with the baseline `proposed`.

#### Scenario: Specification
- **WHEN** the tree has `openspec/specs/okf/documents/spec.md`
- **THEN** the bundle has a Requirements Specification concept for the capability `okf/documents`, with the baseline `current`

#### Scenario: Change
- **WHEN** the tree has `openspec/changes/add-okf-module/` with `proposal.md`, `design.md`, `tasks.md` and spec deltas
- **THEN** the bundle has a Change concept `add-okf-module` (its `proposal.md`) that links to its Design, Tasks and deltas

#### Scenario: Spec delta
- **WHEN** the tree has `openspec/changes/add-okf-module/specs/okf/documents/spec.md`
- **THEN** the bundle has a Requirements Specification concept for the change `add-okf-module` and the capability `okf/documents`, with the baseline `proposed`

#### Scenario: Archived change
- **WHEN** the tree has a change under `openspec/changes/archive/`
- **THEN** the Change concept has the `state` value `archived`

### Requirement: OpenSpec relationships
The OpenSpec profile SHALL link each spec delta to the main specification of its capability, and each Change to the capabilities it adds or modifies, so that the link graph and backlinks work across OpenSpec content.

#### Scenario: Backlinks of a capability
- **WHEN** two changes have deltas for `okf/documents`
- **THEN** the main specification `okf/documents` has backlinks from both changes

### Requirement: Native OpenSpec types
The OpenSpec profile SHALL define native OKF types and frontmatter keys for Requirements Specification, Requirement, Scenario, Change and Task, so that an OKF bundle with frontmatter can hold OpenSpec content. The OpenSpec profile SHALL read a native concept with the type `Requirements Specification` as a main specification when its `baseline` is `current`, and as a spec delta when its `baseline` is `proposed`. Native and OpenSpec-tree forms SHALL give the same structured view.

#### Scenario: Same view
- **WHEN** a caller loads one capability from an `openspec/` tree and the same capability from a native OKF bundle
- **THEN** both give equal requirements, scenarios and links

#### Scenario: Baseline in the native form
- **WHEN** a caller imports a tree with one main specification and one spec delta
- **THEN** the two native concepts have the frontmatter `type: Requirements Specification`, one with `baseline: current` and one with `baseline: proposed`

### Requirement: Export to OpenSpec
The library SHALL export a native OKF bundle with OpenSpec types into an edit plan that creates an `openspec/` tree that the OpenSpec CLI accepts.

#### Scenario: Export plan
- **WHEN** a caller exports a bundle with one Requirements Specification concept with the baseline `current` for `okf/documents`
- **THEN** the plan creates `openspec/specs/okf/documents/spec.md` with the same requirements and scenarios

### Requirement: Invalid OpenSpec names
The `openspec-invalid-name` rule SHALL report a name value that is not valid, a requirement heading without a name, a `state` value that is not `active` or `archived`, and a Requirements Specification concept whose `baseline` value is not `current` or `proposed`. The view SHALL leave out the content that has an invalid name, and export SHALL refuse it.

#### Scenario: Invalid name in a native concept
- **WHEN** a native `Requirements Specification` concept with `baseline: current` has `capability: ../x`
- **THEN** the view leaves the concept out and validation reports `openspec-invalid-name`

#### Scenario: Requirement heading without a name
- **WHEN** a spec has the heading `### Requirement:` with no name
- **THEN** the view has no requirement for it, its scenarios belong to no other requirement, and validation reports `openspec-invalid-name`

#### Scenario: Native specification without a baseline
- **WHEN** a native `Requirements Specification` concept has `capability: app/gates` and no `baseline`
- **THEN** the view leaves the concept out and validation reports `openspec-invalid-name`

#### Scenario: Export of a native specification without a valid baseline
- **WHEN** a caller exports a native bundle that has a `Requirements Specification` concept with no `baseline`, or with `baseline: main`
- **THEN** the export fails with an error that names the path of the concept, the key `baseline` and its value, and the caller gets no plan

#### Scenario: Invalid change state
- **WHEN** a native `Change` concept has `state: done`
- **THEN** validation reports `openspec-invalid-name`

#### Scenario: Export of an invalid requirement name
- **WHEN** a caller exports a bundle with a native `Requirement` concept whose `requirement` value is blank
- **THEN** export raises the conversion error for an invalid name

### Requirement: OpenSpec projection of native Scenario names
The OpenSpec profile SHALL take the name of a native Scenario concept from its frontmatter field `scenario`, or from the display title of the document when that field is absent. The OpenSpec profile SHALL give that scenario the line of the field `scenario`, or the line of the field `requirement` when the field `scenario` is absent.

#### Scenario: Scenario concept with the field
- **WHEN** a native Scenario concept has `requirement: Works` on line 4 and `scenario: Simple` on line 5 of its frontmatter
- **THEN** the requirement `Works` has the scenario `Simple` with line 5

#### Scenario: Scenario concept without the field
- **WHEN** the native Scenario concept `reqs/fallback.md` has `requirement: Works` on line 4 of its frontmatter, no field `scenario` and no title
- **THEN** the requirement `Works` has a scenario with the name `fallback` and line 4

#### Scenario: Native bundle that a person wrote
- **WHEN** a test makes the structured view of a native bundle that has one Requirements Specification with `baseline: current`, one Requirement concept and two Scenario concepts in separate files, one of them without the field `scenario`
- **THEN** the structured view is equal to the view that the test recorded with the line parser before its removal
