# Spec Delta

## ADDED Requirements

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
The OpenSpec profile SHALL give the structured content of a specification or a spec delta from its resource view, its text and the dialects of the caller, and SHALL parse the requirement text that the view marks with those dialects. WHEN a text meets the conditions of the comparison, the structured content from the view SHALL be equal to the structured content that the profile gives from the lines of the text with the same dialects.

#### Scenario: Specifications of this repository
- **WHEN** a test makes the structured content of each specification and each spec delta below `openspec/` in the two ways
- **THEN** the two results are equal for each text that meets the condition, and the test lists each text that does not meet it, with the name of its difference

#### Scenario: Two lexicons
- **WHEN** the requirement `Save` has the sentence `The store SHALL save.`, and a test makes the structured content with the OpenSpec dialect and then with the lexicon `systems: [The store]`
- **THEN** the subject of the sentence is `Determined(opener="The", system="store")` in the first result and `Noun("The store")` in the second, and each result is equal to the result from the lines with the same dialects

#### Scenario: Named difference and an ordinary requirement
- **WHEN** a specification has a `#` line in a fenced code block of its Purpose section and an ordinary requirement later in the file, and the projection drops that requirement
- **THEN** the test fails and names the text

#### Scenario: Named difference and a rename
- **WHEN** a spec delta has a `#` line in a fenced code block of its Purpose section and a complete rename in its `RENAMED Requirements` section, and the projection drops that rename
- **THEN** the test fails and names the text

#### Scenario: Renamed requirements
- **WHEN** a spec delta has a `RENAMED Requirements` section with one `FROM:` line and one `TO:` line
- **THEN** the structured content from the view has the same rename as the structured content from the lines

#### Scenario: Different results for a text that meets the condition
- **WHEN** the two results are different for a text that meets the condition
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
