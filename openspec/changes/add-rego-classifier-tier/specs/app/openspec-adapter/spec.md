# Spec Delta

## ADDED Requirements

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
IF the resource view of an OpenSpec document has a fact with the key `classifier-problem` about the full resource, and the origin of that fact is not the resource itself, THEN the OpenSpec adapter SHALL record one diagnostic of the kind `ParseProblem` for the document, with the value of the fact as its message. The OpenSpec adapter SHALL record that diagnostic with no test of the trust of a rule layer.

#### Scenario: Rename classifier that fails
- **WHEN** the classifier `openspec-renames` fails for a spec delta that has the requirement `Score floor`
- **THEN** the document has the requirement delta `Score floor`, and the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Frontmatter field with the key
- **WHEN** a main specification has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the document has no `ParseProblem` diagnostic
