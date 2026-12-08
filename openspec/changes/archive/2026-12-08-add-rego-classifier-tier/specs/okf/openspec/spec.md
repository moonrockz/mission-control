# Spec Delta

## ADDED Requirements

### Requirement: OpenSpec projection without a line parser
The OpenSpec profile SHALL make its structured view, its checks and its EARS form check only from the resource views of its documents. The library SHALL give no public function that reads a specification, a spec delta or a task list from the lines of its text.

#### Scenario: Public functions of the package
- **WHEN** a caller reads the public interface of `moonrockz/okf/openspec`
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
- **WHEN** a test makes the structured view of a native bundle that has one Specification, one Requirement concept and two Scenario concepts in separate files, one of them without the field `scenario`
- **THEN** the structured view is equal to the view that the test recorded with the line parser before its removal

### Requirement: OpenSpec projection and the origin of a fact
The OpenSpec profile SHALL make its renames, its tasks and its native concepts only from the facts with the built-in origin and the facts whose origin is the resource itself.

#### Scenario: Task fact of a rule pack
- **WHEN** the classifier `openspec-tasks` gives the range of a task line the fact `task-done: false`, and a Rego classifier of a rule pack of a bundle gives the same range the fact `task-done: true`
- **THEN** the task of that line is not done in the projection

#### Scenario: Rename fact of a rule pack
- **WHEN** a Rego classifier of a rule pack of a bundle gives the fact `rename-from: Old name` about a range of a spec delta that has no rename line
- **THEN** the projection of that spec delta has no rename and no incomplete rename

## MODIFIED Requirements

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
