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
The OpenSpec profile SHALL give the Rego classifier `openspec-renames` for spec deltas. The classifier SHALL read as a rename line each line of a delta section with the operation `RENAMED` that is outside a code block and has `FROM:` or `TO:` and a requirement name after its spaces, tabs and hyphens. WHEN the rename line after a `FROM:` line is a `TO:` line, the classifier SHALL give the range of the `FROM:` line the facts `rename-from` and `rename-to` with the two names.

#### Scenario: Complete rename
- **WHEN** a `RENAMED Requirements` section has `- FROM: Legacy export` on line 23 and `- TO: New export` on line 24
- **THEN** the range of line 23 has the facts `rename-from: Legacy export` and `rename-to: New export`, and the range of line 24 has no fact

#### Scenario: Lines without list marks
- **WHEN** a `RENAMED Requirements` section has a paragraph with the lines `FROM: Legacy export` and `TO: New export`
- **THEN** the range of the first line has the facts `rename-from: Legacy export` and `rename-to: New export`

#### Scenario: Rename line in a code block
- **WHEN** a `RENAMED Requirements` section has a fenced code block with the line `- FROM: Legacy export`
- **THEN** the classifier gives no fact about that line

#### Scenario: Line outside a renamed section
- **WHEN** an `ADDED Requirements` section has the line `- FROM: Legacy export`
- **THEN** the classifier gives no fact about that line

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
The OpenSpec profile SHALL give the Rego classifier `openspec-tasks` for task lists. The classifier SHALL read as a task line each line outside a code block that has, after its spaces and tabs, the text `- [` or `* [`, one character, the character `]` and two or more characters. The classifier SHALL give the range of each task line the fact `task-done`, with the value `true` when the one character is `x` or `X` and the value `false` when it is not.

#### Scenario: Star and capital letter
- **WHEN** a task list has the line `* [X] 2.1 Add the module`
- **THEN** the range of that line has the fact `task-done: true`

#### Scenario: Mark that is not a letter x
- **WHEN** a task list has the line `- [~] 2.2 Wait for the review`
- **THEN** the range of that line has the fact `task-done: false`

#### Scenario: Task line in a code block
- **WHEN** a task list has a fenced code block with the line `- [ ] 9.9 Example`
- **THEN** the classifier gives no fact about that line

### Requirement: Text of a task line
WHEN the text after the character `]` of a task line has a character that is not a space or a tab, the classifier `openspec-tasks` SHALL give the range of that line the fact `task-text` with that text, without the spaces and the tabs at its start and its end.

#### Scenario: Text with a number
- **WHEN** a task list has the line `* [X] 2.1 Add the module`
- **THEN** the range of that line has the fact `task-text: 2.1 Add the module`

#### Scenario: Task line with only spaces after the mark
- **WHEN** a task list has a line with `- [ ]` and then three spaces
- **THEN** the range of that line has the fact `task-done: false` and no fact with the key `task-text`

### Requirement: OpenSpec projection of tasks
The OpenSpec profile SHALL give one task for each range of a task list that has the fact `task-done`, with its line, its done flag, and its number and its text from the fact `task-text`. The OpenSpec profile SHALL take the first word of that text as the number only when the word is a valid task number and more text follows it.

#### Scenario: Task with a number
- **WHEN** a task list has the line `- [x] 2.1 Add the module`
- **THEN** the structured view has the task `2.1` with the text `Add the module`, and the task is done

#### Scenario: First word that is not a task number
- **WHEN** a task list has the line `- [ ] 1. Write the docs`
- **THEN** the task has no number and the text `1. Write the docs`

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
The OpenSpec profile SHALL read a native Requirement concept and a native Scenario concept from the resource view of that concept, with the name from its frontmatter. The OpenSpec profile SHALL give, for a native concept, the requirement and the scenarios that it gives for the same text in a specification.

#### Scenario: Import of this repository
- **WHEN** a test imports the `openspec/` tree of this repository into a native bundle
- **THEN** the structured view of the native bundle is equal to the structured view of the tree when the two are compared without their lines

### Requirement: OpenSpec projection and the origin of a fact
The OpenSpec profile SHALL make its renames, its tasks and its native concepts only from the facts with the built-in origin and the facts whose origin is the resource itself.

#### Scenario: Task fact of a rule pack
- **WHEN** the classifier `openspec-tasks` gives the range of a task line the fact `task-done: false`, and a Rego classifier of a rule pack of a bundle gives the same range the fact `task-done: true`
- **THEN** the task of that line is not done in the projection

#### Scenario: Rename fact of a rule pack
- **WHEN** a Rego classifier of a rule pack of a bundle gives the fact `rename-from: Old name` about a range of a spec delta that has no rename line
- **THEN** the projection of that spec delta has no rename and no incomplete rename
