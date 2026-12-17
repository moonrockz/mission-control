# okf/openspec Specification

## Purpose
Connect OpenSpec and OKF: read an OpenSpec tree as an OKF bundle, hold OpenSpec artifacts as native OKF concepts, and convert between the two forms.

## Requirements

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

### Requirement: Structured OpenSpec content
The OpenSpec profile SHALL give each requirement with its name, its text and its scenarios, each scenario with its WHEN and THEN clauses, each delta with its operation (added, modified, removed or renamed), and each task with its number, text and done flag.

#### Scenario: Requirement and scenario
- **WHEN** a spec has `### Requirement: Concept IDs` with `#### Scenario: Concept ID from path`
- **THEN** the profile gives the requirement `Concept IDs` with one scenario and its WHEN and THEN clauses

#### Scenario: Task state
- **WHEN** `tasks.md` has `- [x] 1.1 Add the module`
- **THEN** the profile gives task `1.1` as done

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

### Requirement: OpenSpec checks
The OpenSpec profile SHALL report a requirement without a scenario, a scenario that does not use four `#` characters, a requirement without `SHALL` or `MUST`, a modified requirement whose name matches no existing requirement, and a delta for a capability that does not exist and is not added. WHEN a change is archived, the profile SHALL NOT report its modified or removed requirements that match no requirement, or its deltas for a capability that does not exist.

#### Scenario: Requirement without scenario
- **WHEN** a spec has a requirement with no scenario
- **THEN** the profile reports a finding for that requirement

#### Scenario: Archived removal
- **WHEN** an archived change removes a requirement that the main spec no longer has
- **THEN** the profile reports no `openspec-modified-unknown` finding for it

#### Scenario: Active removal of an unknown requirement
- **WHEN** an active change removes a requirement that the main spec does not have
- **THEN** the profile reports an `openspec-modified-unknown` finding

### Requirement: Import from OpenSpec
The library SHALL import an `openspec/` tree into an edit plan that creates a native OKF bundle with one concept for each specification, change, proposal, design and task list, with a root `index.md` declaring `okf_version: "0.3"` and a `log.md`.

#### Scenario: Import plan
- **WHEN** a caller imports a tree with two specifications and one change
- **THEN** the plan creates concepts for both specifications and the change, a root `index.md` with `okf_version: "0.3"`, and a `log.md`

### Requirement: Export to OpenSpec
The library SHALL export a native OKF bundle with OpenSpec types into an edit plan that creates an `openspec/` tree that the OpenSpec CLI accepts.

#### Scenario: Export plan
- **WHEN** a caller exports a bundle with one Requirements Specification concept with the baseline `current` for `okf/documents`
- **THEN** the plan creates `openspec/specs/okf/documents/spec.md` with the same requirements and scenarios

### Requirement: Round trip
WHEN a caller imports an `openspec/` tree and exports the result, the library SHALL give a tree with the same specifications, changes, requirements, scenarios and tasks as the input.

#### Scenario: Round trip of this repository
- **WHEN** a caller imports the `openspec/` tree of this repository and exports it again
- **THEN** the exported tree has the same structured content as the original tree

### Requirement: Safe export names
OpenSpec export SHALL accept a `capability` or `change` value only when each path segment is not empty, is not `.` or `..`, does not start or end with `.`, does not end with a space, is not a Windows device name such as `CON`, and has no control character and none of `\ : * ? " < > |`. WHEN a value breaks a rule, export SHALL raise `InvalidName` with the key and the value.

#### Scenario: Path traversal
- **WHEN** a native concept has `capability: ../../evil` and a caller exports to `out`
- **THEN** export raises `InvalidName` for `capability`, and the plan writes nothing outside `out`

#### Scenario: Windows device name
- **WHEN** a native concept has `change: CON`
- **THEN** export raises `InvalidName` for `change`

### Requirement: Import date
OpenSpec import SHALL accept only a real calendar date in the form `YYYY-MM-DD` for its log entry, and SHALL raise `InvalidDate` for any other date text.

#### Scenario: Month out of range
- **WHEN** a caller imports with the date `2026-13-01`
- **THEN** import raises `InvalidDate`

### Requirement: Typed OpenSpec names
The OpenSpec profile SHALL parse capability paths, change names and requirement names once into values with the rules of `check-okf-inputs`, and SHALL give OpenSpec types and change states as enums, not as text. A requirement name SHALL keep the backticks of its heading.

#### Scenario: Change state
- **WHEN** the profile loads an archived change
- **THEN** the change has the archived state value

#### Scenario: Requirement name with backticks
- **WHEN** a spec has the heading ``### Requirement: Parse `okf_version` ``
- **THEN** the requirement name is ``Parse `okf_version` ``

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

### Requirement: Task numbers
The OpenSpec profile SHALL parse a task number as dot-separated positive integers and SHALL order task numbers by their numbers, so that `1.2` comes before `1.10`. A task without a number SHALL have no number.

#### Scenario: Numeric order
- **WHEN** a task list has the tasks `1.10` and `1.2`
- **THEN** `1.2` orders before `1.10`

### Requirement: Complete renames
The OpenSpec profile SHALL give a rename only when it has both a from name and a to name, and SHALL report a rename with one part as a finding.

#### Scenario: Rename without TO
- **WHEN** a `RENAMED Requirements` section has `- FROM: X` and no `TO:` line
- **THEN** the view has no rename for `X` and validation reports `openspec-rename-incomplete`

### Requirement: EARS sentences in the view
The OpenSpec profile SHALL give, for each requirement of its structured view, the EARS requirements and diagnostics of the requirement text, parsed with the OpenSpec dialect and the project lexicon.

#### Scenario: Parsed sentences
- **WHEN** a requirement has the text `The store SHALL list files. It SHALL sort them by path.`
- **THEN** the view gives two EARS requirements for it, and the second has the resolved system `store`

### Requirement: Project lexicon
The OpenSpec profile SHALL read a project lexicon from the file `ears.yaml` at the root of the `openspec/` tree when it exists, and a caller SHALL be able to supply a lexicon in code. WHEN the lexicon file is invalid, the profile SHALL report it as a finding and SHALL parse with the OpenSpec dialect alone.

#### Scenario: Lexicon file in the tree
- **WHEN** `openspec/ears.yaml` adds the system noun `Mission Control`
- **THEN** the sentence `Mission Control SHALL publish one version.` parses in the view

#### Scenario: Invalid lexicon file
- **WHEN** `openspec/ears.yaml` is not valid YAML
- **THEN** validation reports a finding for `ears.yaml`, and requirements still parse with the OpenSpec dialect

### Requirement: EARS form check
The OpenSpec profile SHALL report each requirement sentence of a main spec, of an active change or of a native Requirement concept that does not parse as EARS with the active dialects, with the rule `openspec-requirement-not-ears`, the sentence, its line and the parse error. WHEN a change is archived, the profile SHALL not check its sentences, because the change is history.

#### Scenario: Sentence not in EARS form
- **WHEN** a requirement text has the sentence `Fast responses are important.`
- **THEN** validation reports `openspec-requirement-not-ears` for that sentence and its line

### Requirement: Preserve custom schema files
WHEN a caller loads, imports or exports an OpenSpec tree with custom schemas, the OpenSpec profile SHALL retain all files under schemas as assets, including Markdown templates, without changing their content.

#### Scenario: Schema template round trip
- **WHEN** a tree contains schemas/html-design/templates/proposal.md and its schema definition
- **THEN** import and export retain both files byte for byte and do not require concept frontmatter on the template

### Requirement: Preserve OpenSpec dot-files
WHEN a caller loads, imports or exports an OpenSpec tree under OKF v0.3 dot-path exclusion, the OpenSpec profile SHALL opt `.openspec.yaml` files into bundle assets so that change metadata survives round trips.

#### Scenario: Change metadata survives dot-path exclusion
- **WHEN** an OpenSpec tree contains `changes/fix-ids/.openspec.yaml` and a caller runs import and export with default v0.3 options
- **THEN** the imported bundle and exported tree both retain `changes/fix-ids/.openspec.yaml`

### Requirement: OpenSpec classifiers
The OpenSpec profile SHALL give classifiers that name the parts of a specification and of a spec delta: the Purpose section, each delta section with its operation, each requirement with its name, each scenario with its name, and each scenario clause with its keyword and the range of its text.

#### Scenario: Requirement in a delta section
- **WHEN** a spec delta has `## ADDED Requirements`, then `### Requirement: Score floor`, then `#### Scenario: Low score` with the item `- **WHEN** a score is 80`
- **THEN** the view has a part with the facts `type: Delta Section` and `operation: ADDED`, a part with `type: Requirement` and `name: Score floor`, a part with `type: Scenario` and `name: Low score`, a list item part with `type: Clause` and `keyword: WHEN`, and the fact `clause-role: text` about the range of `a score is 80` in that part

#### Scenario: Requirement heading without a name
- **WHEN** a specification has the heading `### Requirement:` with no name
- **THEN** the section has the fact `type: Requirement` and no fact with the key `name`

### Requirement: OpenSpec classifier rules as a pack
The OpenSpec profile SHALL give its classifiers for the Purpose section, the delta sections, the requirements and the scenarios as the classifier rules of one rule pack. The rule pack parser SHALL read the text of that pack with no error.

#### Scenario: Pack of the profile
- **WHEN** a caller parses the classifier pack of the OpenSpec profile
- **THEN** the pack has one classifier rule for each of the four kinds of parts and no rule in code is necessary for them

### Requirement: EARS facts of OpenSpec requirements
The OpenSpec profile SHALL give the EARS classifier, as the requirement text of a requirement part, the text from the end of its heading to the start of its first scenario. The OpenSpec profile SHALL give the EARS classifier the OpenSpec dialect and the project lexicon.

#### Scenario: Sentence before the first scenario
- **WHEN** the requirement `Score floor` has the text `WHEN a score is below the floor, the gate SHALL fail.` and then one scenario
- **THEN** the view has the fact `ears-pattern: event-driven` about the range of that sentence, and no EARS fact about the text of the scenario

### Requirement: Structured content from the resource view
The OpenSpec profile SHALL give the structured content of a specification or a spec delta from its resource view, its text and the dialects of the caller, and SHALL parse the requirement text that the view marks with those dialects.

#### Scenario: Specifications of this repository
- **WHEN** a test makes the structured content of each specification and each spec delta below `openspec/` from its resource view
- **THEN** the structured content matches the recorded expectations for the fixtures and passes every OpenSpec check of this repository

#### Scenario: Two lexicons
- **WHEN** the requirement `Save` has the sentence `The store SHALL save.`, and a test makes the structured content with the OpenSpec dialect and then with the lexicon `systems: [The store]`
- **THEN** the subject of the sentence is `Determined(opener="The", system="store")` in the first result and `Noun("The store")` in the second

#### Scenario: Named difference and an ordinary requirement
- **WHEN** a specification has a `#` line in a fenced code block of its Purpose section and an ordinary requirement later in the file
- **THEN** the structured content from the view keeps both the `#` line in the purpose and the ordinary requirement

#### Scenario: Named difference and a rename
- **WHEN** a spec delta has a `#` line in a fenced code block of its Purpose section and a complete rename in its `RENAMED Requirements` section
- **THEN** the structured content from the view keeps both the `#` line in the purpose and the complete rename

#### Scenario: Renamed requirements
- **WHEN** a spec delta has a `RENAMED Requirements` section with one `FROM:` line and one `TO:` line
- **THEN** the structured content from the view has that rename from the facts `rename-from` and `rename-to`

#### Scenario: Different results for a text that meets the condition
- **WHEN** the structured content from the view differs from the recorded expectation for a fixture that meets the condition
- **THEN** the test fails and names the text

### Requirement: Conditions of the comparison
WHEN each heading line of the line parser is a Markdown heading that is a direct child of the document and the reverse, each clause line of the line parser starts a list item, each other heading in a requirement has a level of 4 or more, or of 5 or more in a scenario, and no heading of level 1 comes after the first heading of level 2, the comparison SHALL count the text as a text that meets its conditions.

#### Scenario: Heading of level 5 in a scenario
- **WHEN** the scenario `Low score` has the heading `##### Note` below its clauses, and the text has no other difference
- **THEN** the comparison counts the text as a text that meets its conditions

#### Scenario: Heading of level 1 in a delta section
- **WHEN** a spec delta has `## ADDED Requirements`, then `# Appendix`, then `### Requirement: Save`
- **THEN** the comparison does not count the text as a text that meets its conditions, and it names the difference `level-one-heading`

### Requirement: Intended differences from the line parser
WHEN a text has a heading line in a code block, a clause line in a code block, a heading line in a list item, a heading with a line of `=` or `-` marks below it, a heading in a requirement or a scenario with its level or a smaller level, or a heading of level 1 after a heading of level 2, the OpenSpec profile SHALL give the structured content from the view by the Markdown structure of the text, and not by the rules of the line parser.

#### Scenario: Comment line in a code block
- **WHEN** the Purpose section of a specification has a fenced code block with the line `# METADATA`
- **THEN** the purpose from the view has that line, because the view reads the line as code

#### Scenario: Clause line in a code block
- **WHEN** the scenario `Low score` has, below its clauses, a fenced code block with the line `- **THEN** this is example code`
- **THEN** the scenario from the view has no outcome with the text `this is example code`

#### Scenario: Heading line in a list item
- **WHEN** the requirement `Score floor` of the section `ADDED Requirements` has a list item with the line `## Notes` after two spaces, and the requirement `Score log` comes after it
- **THEN** the structured content from the view has the two requirements in the delta section with the operation `ADDED`

#### Scenario: Heading with a line of marks below it
- **WHEN** a specification has the line `Purpose`, then a line of `-` marks, and then a paragraph
- **THEN** the structured content from the view has the text of that paragraph as its purpose

#### Scenario: Heading that ends a requirement
- **WHEN** the requirement `Save` has the sentence `The store SHALL save.`, then the heading `### Notes`, the line `Keep this.` and the scenario `Example`
- **THEN** the requirement `Save` from the view has the text `The store SHALL save.` and no scenario, and the line parser gives `Save` the text with `### Notes` and `Keep this.` and the scenario `Example`

#### Scenario: Heading of level 1 after a delta section
- **WHEN** a spec delta has `## ADDED Requirements`, then `# Appendix`, then `### Requirement: Save`
- **THEN** the structured content from the view has no requirement `Save` in the delta section `ADDED`, and the line parser gives `Save` to that delta section

#### Scenario: Heading of level 1 after the Purpose section
- **WHEN** a specification has `## Purpose`, the paragraph `Goals.`, then `# Appendix` and the paragraph `Unrelated.`
- **THEN** the purpose from the view is `Goals.`, and the purpose from the line parser has `Goals.` and `Unrelated.`

### Requirement: Trusted facts of the structured content
The OpenSpec profile SHALL make the structured content of a specification or a spec delta only from the facts that the built-in origin trusts.

#### Scenario: Requirement type from a pack of a bundle
- **WHEN** a classifier rule of a rule pack of the bundle `team-x` gives the type `Requirement` to the section `Notes` of a specification
- **THEN** the structured content has no requirement with the name `Notes`, and the view has the fact with the origin of the bundle layer `team-x`

### Requirement: Default weights of the OpenSpec rules
The OpenSpec profile SHALL give the rule `openspec-requirement-no-shall` the default weight 12, the rule `openspec-requirement-no-scenario` the default weight 8, and each other rule of the OpenSpec checks the default weight zero. The two checks SHALL read the requirements from the projection of the resource view. The profile SHALL declare, as their scored parts, the parts of the requirements that the checks read: of a specification, and of the `ADDED` and `MODIFIED` sections of a spec delta.

#### Scenario: Requirement without a scenario
- **WHEN** a spec of a live change has the requirement `Hide status` with no scenario
- **THEN** the finding of `openspec-requirement-no-scenario` has 8 points and is on the part of `Hide status`

#### Scenario: Requirement without faults
- **WHEN** a spec of a live change has the requirement `Show status` with `SHALL` and one scenario
- **THEN** the two rules select the part of `Show status` and the part has the score 100

#### Scenario: Requirement of a main specification
- **WHEN** the specification `openspec/specs/app/status/spec.md` has the requirement `Show status` with `SHALL` and one scenario
- **THEN** the two rules select the part of `Show status` and the part has the score 100

#### Scenario: Finding in a declared part
- **WHEN** `openspec-requirement-no-shall` reports the requirement `Hide status` on its heading line
- **THEN** the line is the line where the part of `Hide status` starts, and the finding is on that part

#### Scenario: Removed requirement is not a scored part
- **WHEN** a spec delta has the requirement `Hide status` with `SHALL` and no scenario in its section `ADDED Requirements` and the requirement `Old status` in its section `REMOVED Requirements`, and only the two requirement rules are scoring rules
- **THEN** the spec delta has one scored part, the part of `Hide status` with the score 92, and the spec delta has the score 92

#### Scenario: Section that a pack names a requirement
- **WHEN** a classifier rule of a pack that the configuration names gives the fact `type: Requirement` to the section `Notes` of a spec delta
- **THEN** the section `Notes` is not a scored part of the two rules, because the two checks do not read it

#### Scenario: Requirement heading inside a list item
- **WHEN** a specification has the heading `### Requirement: Example` inside a list item, and no scenario for it
- **THEN** neither rule reports `Example`, and the specification has no scored part for it

#### Scenario: Check without a weight
- **WHEN** `openspec-requirement-not-ears` reports a sentence
- **THEN** the finding has zero points

### Requirement: OpenSpec quality rules
The OpenSpec profile SHALL give a rule set `openspec-quality` that reports each OpenSpec document with fewer than three lines of text, each OpenSpec document without a paragraph of prose, each spec delta that has no requirement, no rename and no incomplete rename, and each tasks document without a task. The profile SHALL keep the rule set out of the OpenSpec checks. The rule set SHALL NOT select a document of an archived change.

#### Scenario: Short document
- **WHEN** a document of a live change has fewer than three lines of text
- **THEN** `openspec-document-too-short` reports one finding on the document

#### Scenario: Document without a summary
- **WHEN** a document of a live change has headings and lists and no paragraph of prose
- **THEN** `openspec-document-no-summary` reports one finding on the document

#### Scenario: Spec delta without a requirement
- **WHEN** a spec delta of a live change has only the heading `## ADDED Requirements`
- **THEN** `openspec-spec-no-requirements` reports one finding on the document

#### Scenario: Spec delta with only a rename
- **WHEN** a spec delta of a live change has only a section `RENAMED Requirements` with one complete pair of a `FROM:` line and a `TO:` line
- **THEN** `openspec-spec-no-requirements` reports no finding on the document

#### Scenario: Spec delta with only an incomplete rename
- **WHEN** a spec delta of a live change has only a section `RENAMED Requirements` with a `FROM:` line and no `TO:` line
- **THEN** `openspec-spec-no-requirements` reports no finding on the document, and the OpenSpec check `openspec-rename-incomplete` reports the rename

#### Scenario: Tasks document without a task
- **WHEN** the tasks document of a live change has no checklist item
- **THEN** `openspec-tasks-no-items` reports one finding on the document

#### Scenario: Archived change
- **WHEN** a change is archived
- **THEN** the rules of `openspec-quality` select none of its documents

#### Scenario: Validation without the rule set
- **WHEN** a caller validates an OpenSpec tree with the OpenSpec checks only
- **THEN** the report has no finding of a rule of `openspec-quality`

### Requirement: Weights of the OpenSpec quality rules
The OpenSpec profile SHALL give the rules `openspec-document-too-short`, `openspec-document-no-summary`, `openspec-spec-no-requirements` and `openspec-tasks-no-items` the default weights 15, 8, 25 and 20. The profile SHALL give `openspec-spec-no-requirements` the severity error and each other rule of `openspec-quality` the severity warning.

#### Scenario: Points of a short document
- **WHEN** `openspec-document-too-short` reports a finding and no layer changed its weight
- **THEN** the finding has 15 points and the severity warning

#### Scenario: Error finding of an empty spec delta
- **WHEN** `openspec-spec-no-requirements` reports a finding and no layer changed the rule
- **THEN** the finding has 25 points and the severity error

### Requirement: OpenSpec projection without a line parser
The OpenSpec profile SHALL make its structured view, its checks and its EARS form check only from the resource views of its documents. The library SHALL give no public function that reads a specification, a spec delta or a task list from the lines of its text.

#### Scenario: Public functions of the package
- **WHEN** a caller reads the public interface of `moonrockz/mission-control-knowledge/openspec`
- **THEN** the interface has no function `parse_spec` and no function `parse_tasks`

#### Scenario: Findings of this repository
- **WHEN** a test validates the `openspec/` tree of this repository and the OpenSpec fixtures
- **THEN** the OpenSpec checks report the findings that the test recorded with the line parser before its removal

### Requirement: OpenSpec rename classifier
The OpenSpec profile SHALL give the Rego classifier `openspec-renames` for spec deltas. The classifier SHALL read as a rename line each line of a delta section with the operation `RENAMED` that is outside a code block and has `FROM:` or `TO:` and a requirement name after its spaces, tabs and hyphens. The classifier SHALL compare the operation of a delta section with no letter case, in one rule of its module.

#### Scenario: Operation in lower case
- **WHEN** a spec delta has the heading `## renamed requirements`, and that section has `- FROM: Legacy export` and then `- TO: New export`
- **THEN** the classifier reads the two lines as rename lines

#### Scenario: Rename line in a code block
- **WHEN** a `RENAMED Requirements` section has a fenced code block with the line `- FROM: Legacy export`
- **THEN** the classifier gives no fact about that line

#### Scenario: Line outside a renamed section
- **WHEN** an `ADDED Requirements` section has the line `- FROM: Legacy export`
- **THEN** the classifier gives no fact about that line

### Requirement: Complete renames as facts
WHEN the rename line after a `FROM:` line is a `TO:` line of the same delta section, the classifier `openspec-renames` SHALL give the range of the `FROM:` line the facts `rename-from` and `rename-to` with the two names.

#### Scenario: Complete rename
- **WHEN** a `RENAMED Requirements` section has `- FROM: Legacy export` on line 23 and `- TO: New export` on line 24
- **THEN** the range of line 23 has the facts `rename-from: Legacy export` and `rename-to: New export`, and the range of line 24 has no fact

#### Scenario: Lines without list marks
- **WHEN** a `RENAMED Requirements` section has a paragraph with the lines `FROM: Legacy export` and `TO: New export`
- **THEN** the range of the first line has the facts `rename-from: Legacy export` and `rename-to: New export`

#### Scenario: Pair on two sides of a heading of level 1
- **WHEN** a `RENAMED Requirements` section has `- FROM: Legacy export`, the heading `# Appendix` comes next, and `- TO: New export` comes after that heading
- **THEN** the range of the `FROM:` line has only the fact `rename-from: Legacy export`, and the classifier gives no fact about the `TO:` line

### Requirement: Incomplete renames as facts
WHEN a `FROM:` line is the last rename line of its delta section, or the rename line after it is a `FROM:` line, the classifier `openspec-renames` SHALL give the range of that line only the fact `rename-from`. WHEN a `TO:` line is the first rename line of its delta section, or the rename line before it is a `TO:` line, the classifier SHALL give the range of that line only the fact `rename-to`.

#### Scenario: Two FROM lines and one TO line
- **WHEN** a `RENAMED Requirements` section has `- FROM: Old name` on line 22, `- FROM: Legacy export` on line 23 and `- TO: New export` on line 24
- **THEN** the range of line 22 has only the fact `rename-from: Old name`, and the range of line 23 has the facts `rename-from: Legacy export` and `rename-to: New export`

#### Scenario: TO line without a FROM line
- **WHEN** the first rename line of a `RENAMED Requirements` section is `- TO: New export`
- **THEN** the range of that line has only the fact `rename-to: New export`

### Requirement: Requirement names of rename lines
The classifier `openspec-renames` SHALL take the name of a rename line from the text after `FROM:` or `TO:`, without spaces, tabs and backticks at its start and its end, and without the prefix `### Requirement:` or `Requirement:`. IF that name is empty, THEN the classifier SHALL NOT read that line as a rename line.

#### Scenario: Heading in backticks
- **WHEN** a rename line is ``- FROM: `### Requirement: Legacy export` ``
- **THEN** the name of that line is `Legacy export`

#### Scenario: Line without a name
- **WHEN** a `RENAMED Requirements` section has `- FROM: Legacy export`, then `- FROM:` with no name, then `- TO: New export`
- **THEN** the range of the first line has the facts `rename-from: Legacy export` and `rename-to: New export`

### Requirement: OpenSpec projection of renames
The OpenSpec profile SHALL give one rename for each range of a delta section that has the facts `rename-from` and `rename-to`, with the line of that range. The OpenSpec profile SHALL give one incomplete rename for each range that has only one of the two facts. The OpenSpec profile SHALL give the renames of a delta section in the order of the text.

#### Scenario: Worked example
- **WHEN** a spec delta has `- FROM: Old name` on line 22, `- FROM: Legacy export` on line 23 and `- TO: New export` on line 24 in its `RENAMED Requirements` section
- **THEN** the structured view has the rename of `Legacy export` to `New export` with line 23 and the incomplete rename of `Old name` with line 22, and validation reports `openspec-rename-incomplete` on line 22

### Requirement: OpenSpec task classifier
The OpenSpec profile SHALL give the Rego classifier `openspec-tasks` for task lists. The classifier SHALL read as a task line each line outside a code block that has, after its spaces and tabs, the text `- [` or `* [`, one character, the character `]` and two or more characters. The classifier SHALL count each code point as one character.

#### Scenario: Emoji in the check box
- **WHEN** a task list has the line `- [😀] Write the docs`
- **THEN** the classifier reads that line as a task line, and its range has the fact `task-done: false`

#### Scenario: One emoji after the check box
- **WHEN** a task list has the line `- [ ]😀`
- **THEN** the classifier gives no fact about that line

#### Scenario: Task line in a code block
- **WHEN** a task list has a fenced code block with the line `- [ ] 9.9 Example`
- **THEN** the classifier gives no fact about that line

### Requirement: Done fact of a task line
The classifier `openspec-tasks` SHALL give the range of each task line the fact `task-done`, with the value `true` when the one character of the check box is `x` or `X` and the value `false` when it is not.

#### Scenario: Star and capital letter
- **WHEN** a task list has the line `* [X] 2.1 Add the module`
- **THEN** the range of that line has the fact `task-done: true`

#### Scenario: Mark that is not a letter x
- **WHEN** a task list has the line `- [~] 2.2 Wait for the review`
- **THEN** the range of that line has the fact `task-done: false`

### Requirement: Text of a task line
WHEN the text after the character `]` of a task line has a character that is not a space or a tab, the classifier `openspec-tasks` SHALL give the range of that line the fact `task-text` with that text, without the spaces and the tabs at its start and its end.

#### Scenario: Text with a number
- **WHEN** a task list has the line `* [X] 2.1 Add the module`
- **THEN** the range of that line has the fact `task-text: 2.1 Add the module`

#### Scenario: Task line with only spaces after the mark
- **WHEN** a task list has a line with `- [ ]` and then three spaces
- **THEN** the range of that line has the fact `task-done: false` and no fact with the key `task-text`

### Requirement: OpenSpec projection of tasks
The OpenSpec profile SHALL give one task for each range of a task list that has the fact `task-done`, with its line, its done flag, and its number and its text from the fact `task-text`. The OpenSpec profile SHALL take the first word of that text as the number only when the word is a valid task number and more text follows it. The first word SHALL end at the first space or tab of that text.

#### Scenario: Task with a number
- **WHEN** a task list has the line `- [x] 2.1 Add the module`
- **THEN** the structured view has the task `2.1` with the text `Add the module`, and the task is done

#### Scenario: First word that is not a task number
- **WHEN** a task list has the line `- [ ] 1. Write the docs`
- **THEN** the task has no number and the text `1. Write the docs`

#### Scenario: Tab after the number
- **WHEN** a task list has a line with `- [ ] 1.1`, then one tab, then `Add the module`
- **THEN** the task has the number `1.1` and the text `Add the module`

#### Scenario: Number without a text
- **WHEN** a task list has the line `- [ ] 1.1`
- **THEN** the task has no number and the text `1.1`

### Requirement: OpenSpec projection of task groups
The OpenSpec profile SHALL give one task group for each section of level 2 of a task list, in the order of the outline, with the title of the section as its heading. The OpenSpec profile SHALL put each task into the group of the last section of level 2 that starts before it. WHEN a task is before the first section of level 2, the OpenSpec profile SHALL put that task into one group without a heading at the start of the list.

#### Scenario: Task in a section
- **WHEN** the section `## 2. Server` of a task list has the line `- [x] 2.1 Add the module`
- **THEN** the group `2. Server` has the task `2.1`

#### Scenario: Section without a task
- **WHEN** a task list has the section `## 3. Docs` with no task line
- **THEN** the structured view has the group `3. Docs` with no task

#### Scenario: Task before the first section
- **WHEN** a task list has the line `- [ ] Write the docs` before its first heading of level 2
- **THEN** the first group of the structured view has no heading and has that task

### Requirement: OpenSpec projection of native concepts
The OpenSpec profile SHALL read a native Requirement concept and a native Scenario concept from the resource view of that concept. The OpenSpec profile SHALL give a native Requirement concept the name of its frontmatter field `requirement` and the line of that field. The OpenSpec profile SHALL give, for a native concept, the requirement and the scenarios that it gives for the same text in a specification.

#### Scenario: Import of this repository
- **WHEN** a test imports the `openspec/` tree of this repository into a native bundle
- **THEN** the structured view of the native bundle is equal to the structured view of the tree when the two are compared without their lines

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

### Requirement: OpenSpec projection and the origin of a fact
The OpenSpec profile SHALL make its renames, its tasks and its native concepts only from the facts with the built-in origin and the facts whose origin is the resource itself.

#### Scenario: Task fact of a rule pack
- **WHEN** the classifier `openspec-tasks` gives the range of a task line the fact `task-done: false`, and a Rego classifier of a rule pack of a bundle gives the same range the fact `task-done: true`
- **THEN** the task of that line is not done in the projection

#### Scenario: Rename fact of a rule pack
- **WHEN** a Rego classifier of a rule pack of a bundle gives the fact `rename-from: Old name` about a range of a spec delta that has no rename line
- **THEN** the projection of that spec delta has no rename and no incomplete rename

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

### Requirement: Mockups travel with the change

WHEN a caller loads, imports or exports an OpenSpec change, the OpenSpec profile SHALL preserve files in its `mockups/` directory as assets, including Markdown handoffs, for active and archived changes.

#### Scenario: A handoff links to a local preview

- **WHEN** a change contains a Markdown handoff beside an HTML mockup
- **THEN** import and export keep both files byte for byte with their relative link intact
