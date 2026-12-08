# app/scorecards-and-sdlc Specification

## Purpose
Score workspace resources, live intent items, and workspaces from rule-plan validation findings and resource view facts via `moonrockz/okf/scoring`, evaluate SDLC transition gates via `moonrockz/rego`, persist workspace workflow settings, and display live scorecards, rubrics, and gates in the web UI.

## Requirements

### Requirement: Live Rego policy gate evaluation
WHEN a client invokes `evaluate_workspace_sdlc` for a workspace, the server SHALL evaluate each live intent item against a Rego v1 policy via `moonrockz/rego` using the workspace's configured scorecard floor and SHALL return typed gate checks and overall rollup score and grade.

#### Scenario: Item below scorecard floor fails Rego gate
- **WHEN** a workspace configures `min_scorecard = 95` and an intent item scores 80
- **THEN** `evaluate_workspace_sdlc` reports `gates_passed = false` with the Rego scorecard floor gate failing

### Requirement: Persistent workspace workflow configuration
WHEN a client invokes `save_workspace_workflow` with a valid preset, scorecard floor (0 to 100), and security gate flag, the server SHALL persist `.mission-control/workflow.toml` inside the workspace root and SHALL return the re-evaluated `WorkspaceSdlc`.

#### Scenario: Out-of-range scorecard floor refused
- **WHEN** a client invokes `save_workspace_workflow` with `min_scorecard = 150`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

### Requirement: Live scorecards and workflow persistence in web UI
WHEN a workspace returns live SDLC evaluations from `evaluate_workspace_sdlc`, the UI SHALL display live scores, grades, and Rego gate statuses across Plan, Build, Review, and the top bar, and SHALL persist Settings workflow changes via `save_workspace_workflow`.

#### Scenario: Workflow floor change persists across page reload
- **WHEN** a user updates the Verify Gate minimum scorecard in Settings for a live workspace and reloads the page
- **THEN** the saved `.mission-control/workflow.toml` floor remains active and re-evaluates the Rego gates

### Requirement: Gate input from the scorecard
WHEN the server evaluates the gates of a live intent item, the server SHALL give the policy the exact score of the item, the lowest score of its scored members, the number of its scored members, the number of its error findings and the number of its rule problems.

#### Scenario: Decimal score just below the floor
- **WHEN** a workspace configures `min_scorecard = 95` and an intent item scores 94.99
- **THEN** the Rego scorecard floor gate fails

#### Scenario: Input of the worked example
- **WHEN** the live change `add-status` has the score 95.54, the lowest member score 85, four scored members, one error finding and no rule problem
- **THEN** the policy input has `score` 95.54, `lowest_member_score` 85, `member_count` 4, `error_findings` 1 and `rule_problems` 0

### Requirement: Default gate policy for error findings and unscored items
The default policy SHALL fail the gates of an item that has an error finding. WHEN an item has no score, the default policy SHALL pass the scorecard floor gate with the detail `no score`.

#### Scenario: Error finding fails the gates
- **WHEN** an intent item scores 95.54 with `min_scorecard = 95` and one of its documents has one error finding
- **THEN** the scorecard floor gate passes, the error findings gate fails, and `evaluate_workspace_sdlc` reports `gates_passed = false`

#### Scenario: Item without a score
- **WHEN** no scoring rule selects a document of an intent item or a part of such a document
- **THEN** the item has no score and the scorecard floor gate passes with the detail `no score`

#### Scenario: Spec delta with only a rename
- **WHEN** the one spec delta of a live change has only one complete rename, and no document of the change has a finding with the severity error
- **THEN** the item has no error finding, and the error findings gate passes

### Requirement: Rule problems in the replies of the server
WHEN a rule plan of the workspace has a rule problem, the server SHALL give the rule problem in the reply of `read_scorecard` for each target of that plan, and SHALL count it one time in the error findings of each live intent item that has a document of that plan.

#### Scenario: Rego rule that reaches its step limit
- **WHEN** a standalone Rego rule that the configuration names has the weight 5 and reaches its step limit for the OpenSpec tree, and the live change `add-status` has no other finding
- **THEN** `evaluate_workspace_sdlc` gives the item one error finding and one rule problem, the error findings gate fails, and the reply of `read_scorecard` for the item names the rule and its policy file one time

#### Scenario: Message with no path
- **WHEN** a standalone Rego rule that the configuration names has the weight 5 and reports a message with no path
- **THEN** no document loses points for that message, each live intent item of that plan has one rule problem, and the error findings gate of each such item fails

#### Scenario: Policy file of the policy root that does not compile
- **WHEN** the standalone Rego policy that the configuration names does not compile, and the live change `add-status` has no finding
- **THEN** the item has one rule problem that names the policy file, the error findings gate fails, and the gate detail names one rule problem

### Requirement: Rule plan when the configuration does not load
IF a configuration file in the workspace root cannot be read, is refused by the read of a policy file, or does not parse, THEN the server SHALL make each rule plan of the workspace without the settings of the configuration, from the sources that it always adds and the bundle layers, and SHALL put one rule problem that names the file in each scorecard of the workspace.

#### Scenario: Configuration that does not parse
- **WHEN** the project file `.mission-control/mission-control.toml` has a TOML syntax error, and the live change `add-status` has no finding
- **THEN** the scorecards use the plan of the sources that the server always adds, each scorecard has one rule problem that names that file, and the error findings gate of `add-status` fails

#### Scenario: Configuration that does not parse in a workspace with no live item
- **WHEN** the project file has a TOML syntax error, the workspace has only archived changes, and a client invokes `read_scorecard` for the workspace
- **THEN** the reply has no score, one rule problem that names that file, and one error finding

#### Scenario: Configuration that does not parse and a live item with no document
- **WHEN** the project file has a TOML syntax error, and the live change `add-status` has no document that the intent adapter reads
- **THEN** the item has no score, one rule problem that names that file and one error finding, and its error findings gate fails

### Requirement: Reads of the policy files of a rule plan
The server SHALL read each configuration file, rule pack and standalone Rego policy of a rule plan with a read that checks, before it reads the content, that the real path is in the workspace root, or in the bundle root for a file that a bundle layer names, that the file is a regular file of at most 2 MiB. The server SHALL read the configuration only from the committed project files in the workspace root, and not from the local override file, a user file, a system file or the environment.

#### Scenario: Pack that is a link out of the workspace
- **WHEN** the configuration names `rules/team.yaml`, which is a symbolic link to a file outside the workspace
- **THEN** the server reads no content of that file, and each scorecard of the plan has a rule problem that names `rules/team.yaml`

#### Scenario: Pack that is not a regular file
- **WHEN** the configuration names `rules/team.yaml`, and that path is a folder
- **THEN** the server reads no content, and each scorecard of the plan has a rule problem that names `rules/team.yaml`

#### Scenario: Policy file larger than the limit
- **WHEN** the configuration names a standalone Rego policy of 3 MiB
- **THEN** the server reads no content of that file, and each scorecard of the plan has a rule problem that names the file and the limit

#### Scenario: Bundle pack outside its bundle
- **WHEN** the bundle layer of the bundle `design` names `../shared/rules.yaml`, which is in the workspace and outside the bundle root
- **THEN** the server reads no content of that file, validation reports `rule-pack-invalid` for it, and no scorecard has a rule problem for it

#### Scenario: User configuration file
- **WHEN** the user configuration file of the person who runs the server sets `kb.weight` for `decision-needs-owner`, and the project files do not
- **THEN** the rule plan of the server does not have that weight

#### Scenario: Variable of the environment
- **WHEN** a variable of the environment of the server process with the prefix `MISSION_CONTROL__KB__` sets a `kb` setting, and the project files do not
- **THEN** the rule plan of the server does not have that setting

#### Scenario: Weight in the local override file
- **WHEN** `mission-control.toml` gives `openspec-requirement-no-scenario` the weight 8, and `mission-control.local.toml` next to it gives the rule the weight 20
- **THEN** the rule plan that `kb validate` makes has the weight 20, a finding of that rule in a scorecard of the server has 8 points, and the rubric shows the rule with `8`

### Requirement: Bundle layer that cannot be read
IF the root `index.md` of a bundle cannot be read, is refused by the read of a document, or has a bundle layer that does not decode, THEN the server SHALL make the plan of that bundle without its bundle layer, SHALL put no rule problem in a scorecard for it, and SHALL give in each reply for a document of that bundle a problem that names the index and the reason.

#### Scenario: Bundle index larger than the limit
- **WHEN** the root `index.md` of the bundle `design` is larger than 2 MiB, and a client invokes `read_scorecard` for a document of `design`
- **THEN** the reply uses the plan of the policy root, has no rule problem for the index, and has a problem that names `design/index.md` and the limit, and `mission-control kb validate design` reports the same problem

### Requirement: Scoring errors in the replies of the server
IF the scoring core raises a scoring error for a target or for a member of it, THEN the server SHALL refuse `read_scorecard` and `evaluate_workspace_sdlc` with the message of the error and SHALL return no score. IF this occurs in `save_workspace_workflow`, THEN the server SHALL keep the saved settings and SHALL refuse the reply with a message that says that the settings are saved and the scores are not available.

#### Scenario: Late scoring error in a container
- **WHEN** a test makes the scoring core raise a scoring error for the third of the four documents of `add-status`, and a client invokes `read_scorecard` for the item
- **THEN** the server refuses the command with the message of the error, and the reply has no score of the item and no score of a document

#### Scenario: Late scoring error in a save
- **WHEN** the same error occurs when a client invokes `save_workspace_workflow`
- **THEN** the settings are saved, and the reply is a refusal that says so and has no `WorkspaceSdlc` value

### Requirement: Rule plan of a workspace
The server SHALL make the rule plan for each bundle of a workspace from the `kb` section of the configuration and from the bundle layer of that bundle, with the same merge as `kb validate`. The server SHALL add the `openspec` profile, the rule set `openspec-quality` and the dictionary hygiene rules to the sources of the policy root, each only when the configuration does not name that source.

#### Scenario: Weight from the project configuration
- **WHEN** the project configuration of a workspace has `kb.weight` with the entry `openspec-requirement-no-scenario` and the value `20`
- **THEN** a finding of that rule in the workspace has 20 points

#### Scenario: Rule that the configuration turns off
- **WHEN** the project configuration has `kb.disable` with `openspec-document-too-short`
- **THEN** the rule reports no finding and is not in the rubric

#### Scenario: Configuration that names the OpenSpec profile
- **WHEN** the project configuration has `kb.use = ["openspec", "./rules/decisions.yaml"]`
- **THEN** the rule plan has each rule of the `openspec` profile one time, and the merge reports no finding for a rule that is defined two times

#### Scenario: Weighted rule of a bundle layer
- **WHEN** a pack of the bundle layer of a Knowledge Base bundle defines a rule with a weight, and the configuration gives that rule no weight
- **THEN** a finding of that rule has zero points, the rule is not in the rubric, and the reply of `read_scorecard` for a document of that bundle names the refused weight in its problems

#### Scenario: Refused change of a bundle
- **WHEN** a bundle layer lowers the weight of a rule that the configuration does not mark as overridable
- **THEN** the weight stays as the configuration sets it, and the reply of `read_scorecard` for a document of that bundle names the refused change in its problems

### Requirement: Rule plan of a document outside each bundle
WHEN a document of the workspace tree is in no bundle, the server SHALL make the resource view and the scorecard of that document with the rule plan of the policy root and with no more specific layer.

#### Scenario: Markdown file outside each bundle
- **WHEN** a client invokes `read_resource_view` and `read_scorecard` for `notes/todo.md`, which is in the workspace tree and in no bundle, and no scoring rule of the policy root selects that document
- **THEN** the view has the facts of the classifiers of the plan of the policy root, and the scorecard has no score and the rubric of that plan

### Requirement: Classifier rules of the workspace in the server
The server SHALL make each resource view with each classifier of the rule plan of the bundle of the document, which includes the classifiers of the built-in profiles and the classifier rules of the packs of the workspace. The server SHALL use the same view of a document for the reply of `read_resource_view` and for the score of that document, and SHALL make the view of each document one time in a request.

#### Scenario: Team classifier and team scoring rule
- **WHEN** a pack that the configuration of the workspace names has a classifier rule that gives the fact `type: Step` to the list items of a runbook, and a weighted rule with `select: { type: Runbook, part: { type: Step } }`
- **THEN** the reply of `read_resource_view` for a runbook has the fact `type: Step` on each such part, the scorecard of that runbook has one scored part for each such part, and `mission-control kb validate` gives that rule the same parts as its targets

#### Scenario: Fact of a team pack only
- **WHEN** a pack that the configuration names gives the fact `type: Step` to a list item of `docs/runbook.md`, and no other classifier gives that fact
- **THEN** the reply of `read_resource_view` gives the fact with the origin of the policy root, and without the built-in origin

#### Scenario: Fact of a team pack and of built-in code
- **WHEN** a pack that the configuration names gives the fact `type: Purpose` to the section `Purpose` of `docs/guide.md`, and the built-in classifier of the server gives the same fact
- **THEN** the reply of `read_resource_view` gives the fact one time, with the built-in origin and with the origin of the policy root

#### Scenario: Fact of a pack of a bundle layer
- **WHEN** a pack of the bundle layer of the bundle `team-x` gives the fact `type: Step` to a section of a document of that bundle, and no other classifier gives that fact
- **THEN** the reply of `read_resource_view` gives the fact with the origin of the bundle layer of `team-x` only

#### Scenario: One view for each document of a request
- **WHEN** a client invokes `evaluate_workspace_sdlc` for a workspace with a classifier rule that counts its evaluations
- **THEN** the classifier runs one time for each document, and the intent adapter and the scoring use the same views

#### Scenario: Workspace without a pack
- **WHEN** the configuration of a workspace names no pack, and no bundle layer names a pack
- **THEN** each view has the facts of the metadata of its document, the facts of the built-in classifiers and, for a document of a live intent item, the containment fact of the server, and no fact from a pack

### Requirement: Containment facts of live intent items
The server SHALL find the live intent item of each document from the path of the document, before the server makes a resource view. The server SHALL state, for each document of a live intent item, one containment fact on the view of that document, with the identifier of the item as its value and with the built-in origin. The server SHALL state no containment fact for a document of an archived change.

#### Scenario: Document of a live change
- **WHEN** a client invokes `read_resource_view` for `proposal.md` of the live change `add-status`
- **THEN** the reply has a fact about the full resource with the key `member-of`, the identifier of the item `add-status` as its value, and the built-in origin

#### Scenario: Document of an archived change
- **WHEN** a client invokes `read_resource_view` for a document of an archived change
- **THEN** the reply has no fact with the key `member-of` that has the built-in origin

#### Scenario: Archived document with the frontmatter field
- **WHEN** a document of an archived change has the frontmatter field `member-of` with the identifier of the live change `add-status`
- **THEN** the reply of `read_resource_view` has that fact with the origin of the resource itself only, and the document is not a member of `add-status`

#### Scenario: Live item without a document
- **WHEN** a live intent item has no document
- **THEN** no containment fact names the item, and the item has no member and no score

### Requirement: Dictionary hygiene rules
The server SHALL report each open Prose Term Audit finding as a finding of the rule `dictionary-deprecated-synonym` or of the rule `dictionary-synonym-normalization` on the document of the audit finding. The server SHALL give the two rules the severity warning and the default weights 15 and 8.

#### Scenario: Deprecated synonym in a proposal
- **WHEN** the Prose Term Audit has one finding of the kind deprecated synonym for `proposal.md` and no other rule reports that document
- **THEN** `proposal.md` has one finding of `dictionary-deprecated-synonym` with 15 points and the score 85

### Requirement: Scores of live intent items
WHEN a client invokes `evaluate_workspace_sdlc`, the server SHALL give each live intent item the score of a container whose members are the documents that a containment fact puts in the item, and SHALL give the workspace the score of a container whose members are the live intent items. The server SHALL NOT count an archived change as a member of the workspace.

#### Scenario: Change with four documents
- **WHEN** the documents of the live change `add-status` have the scores 85, 100, 97.17 and 100
- **THEN** the item has the score 95.54, the grade A, the lowest member score 85 and four scored members

#### Scenario: Workspace with no live item
- **WHEN** a workspace has only archived changes
- **THEN** the rollup of the workspace has no score

### Requirement: Scorecard of one target
WHEN a client invokes `read_scorecard` for a document, a live intent item or the workspace, the server SHALL return the scorecard of that target with its entries, its findings with their points, its rule problems, and the rubric of its rule plan. The command SHALL write nothing and SHALL make no binding for a resource. IF the target is not in the workspace, THEN the server SHALL refuse the command with a message that names the target.

#### Scenario: Scorecard of a spec
- **WHEN** a client invokes `read_scorecard` for `spec.md` of the change `add-status`
- **THEN** the reply has the score 97.17, the grade A, three entries with the scores 100, 92 and 99.5, the two findings with 8 and 0.5 points, and the rubric

#### Scenario: Knowledge Base document without a scoring rule
- **WHEN** a client invokes `read_scorecard` for a Knowledge Base document that no scoring rule selects
- **THEN** the reply has no score, the findings of the document with zero points, and the rubric

#### Scenario: Document outside the workspace
- **WHEN** a client invokes `read_scorecard` with a path that leaves the workspace root
- **THEN** the server refuses the command and no file is read

#### Scenario: No write for a read
- **WHEN** a client invokes `read_scorecard` for a document that has no binding
- **THEN** `.mission-control/resources.jsonl` does not change

### Requirement: Fingerprint and lines of a document scorecard
The server SHALL give, in the reply of `read_scorecard` for a document, the fingerprint that `read_document_text` gives for the same content of the file. The server SHALL give the file line where a scored part starts only for a part that has a range of text, and SHALL give the file line of a finding only when the finding has a line.

#### Scenario: Text and scorecard of one file
- **WHEN** a client invokes `read_document_text` and `read_scorecard` for one file that does not change between the two commands
- **THEN** the two replies have equal fingerprints

#### Scenario: Scored part without a range of text
- **WHEN** a scoring rule selects a part whose selector is a value in a named scheme
- **THEN** the entry of that part in the reply of `read_scorecard` has a score and no line

#### Scenario: Scorecard of an item
- **WHEN** a client invokes `read_scorecard` for a live intent item
- **THEN** the reply has no fingerprint

### Requirement: Scoring inspector tab in the Knowledge Base reader and Review
WHILE a user views a document in the Knowledge Base reader or Review, the UI SHALL show a `Scoring` inspector tab after the `Comments` tab, with the score and the grade of the document, each scored part with its score, the lowest part, and each finding with its rule, its severity, its message and its points. WHILE viewing a mounted document outside the workspace, the tab SHALL state that a score is not available and SHALL show no scorecard.

#### Scenario: Scoring tab of a spec delta in Review
- **WHEN** a user opens `spec.md` of the change `add-status` in Review and selects the `Scoring` inspector tab
- **THEN** the tab shows `A` with the score, the three requirements with their scores, `Hide status` as the lowest part, and the findings `-8 openspec-requirement-no-scenario` and `-0.5 requirement-scenario-limit`, and the `Metadata` tab keeps its card with the gates

#### Scenario: Scoring tab is after the Comments tab of a main specification
- **WHEN** a user opens a main specification such as `openspec/specs/contracts/commands/spec.md` in Review
- **THEN** the inspector shows the tabs `Metadata`, `Comments` and `Scoring` in that order

#### Scenario: Scoring tab is after the Comments tab of the Knowledge Base reader
- **WHEN** a user opens an in-workspace document in the Knowledge Base reader for the first time after the page opens
- **THEN** the inspector shows the tabs `Links`, `Comments` and `Scoring` in that order, with `Links` selected

#### Scenario: Mounted document outside workspace tree shows unavailable notice
- **WHEN** a user opens a document from a mount outside the workspace tree in the Knowledge Base reader and selects the `Scoring` tab
- **THEN** the `Scoring` tab states that a score is not available for the document, and the UI does not call `read_scorecard`

#### Scenario: Refused scorecard is visible in the Scoring tab
- **WHEN** the server refuses `read_scorecard` for the open document
- **THEN** the `Scoring` tab shows the message of the server and no score

### Requirement: Scoring tab badge and kept tab selection
WHILE the inspector shows the `Scoring` tab, the UI SHALL show no grade badge on the tab label, and SHALL read the scorecard of an open in-workspace document only when the `Scoring` tab is selected. WHEN a user selects the `Scoring` tab, the UI SHALL keep that tab selected when the user opens another document in the same perspective, until the page is closed.

#### Scenario: Scorecard is not read while another inspector tab is selected
- **WHEN** a user opens `spec.md` of the change `add-status` in Review while the `Metadata` tab is selected
- **THEN** the UI does not call `read_scorecard`, and the label of the `Scoring` tab shows no grade badge

#### Scenario: Scorecard is read when the Scoring tab is selected
- **WHEN** a user selects the `Scoring` tab while viewing `spec.md` of the change `add-status`
- **THEN** the UI calls `read_scorecard` for that document and shows the scorecard in the `Scoring` tab, and the tab label shows no grade badge

#### Scenario: Selected Scoring tab stays selected for the next document
- **WHEN** a user selects the `Scoring` tab while reading `docs/guide.md` and then follows a link to `docs/setup.md` in the Knowledge Base reader
- **THEN** the inspector shows the `Scoring` tab of `docs/setup.md` and calls `read_scorecard` for `docs/setup.md`

### Requirement: Rule problems in the Scoring tab
WHEN the scorecard of the open target has a rule problem, the UI SHALL show in the `Scoring` tab, before the scored parts, the number of rule problems and each rule problem one time with the name of its rule when it has one, its subject and its message, and SHALL state that the score is not complete.

#### Scenario: Rego rule that did not run
- **WHEN** the scorecard of the open document has one rule problem for the rule `runbook-has-owner` and the policy file `rules/runbooks.rego`
- **THEN** the `Scoring` tab shows, before the scored parts, one line with `runbook-has-owner`, `rules/runbooks.rego` and the message, and the words that the score is not complete

#### Scenario: Policy file that did not load
- **WHEN** the scorecard of the open document has one rule problem for the policy file `rules/runbooks.rego` with no rule
- **THEN** the `Scoring` tab shows one line with `rules/runbooks.rego` and the message, and does not say that a rule did not run

### Requirement: Finding and part links in the Scoring tab
WHEN a user activates a finding that has a line, or a scored part that has a line, in the `Scoring` tab of an in-workspace document, the UI SHALL select the `Source` mode of the reader, SHALL move the Source view to that line, and SHALL keep the `Scoring` tab selected. The UI SHALL show a finding or a part without a line as text with no control. The UI SHALL show no highlight and no pin in the document for a finding.

#### Scenario: Finding on a requirement
- **WHEN** a user reads `spec.md` of the change `add-status` in Review's Structured mode and activates, in the `Scoring` tab, the finding of `openspec-requirement-no-scenario` on line 14
- **THEN** the reader shows Source mode with line 14 in view, and the inspector keeps the `Scoring` tab

#### Scenario: Scored part
- **WHEN** a user activates the part `Requirement: Refresh status` in the `Scoring` tab
- **THEN** the reader shows Source mode with the heading line of that requirement in view

#### Scenario: Line that the Source view of a long document skips
- **WHEN** a user activates a finding on a line that the Source view of a long document does not show
- **THEN** the Source view shows that line and the lines around it

#### Scenario: Finding without a line
- **WHEN** the finding of `dictionary-deprecated-synonym` for `proposal.md` has no line
- **THEN** the `Scoring` tab shows the finding as text with no control

#### Scenario: Scored part without a line
- **WHEN** the entry of a scored part has no line, because the part has no range of text
- **THEN** the `Scoring` tab shows the part with its score as text with no control

#### Scenario: No mark for a finding in the document
- **WHEN** a user reads `spec.md` of the change `add-status` in Preview mode, and `Hide status` has a finding
- **THEN** the rendered document has no highlight and no pin for the finding, and a click on the mark of a comment thread still selects the `Comments` tab

### Requirement: Line after the end of the text
IF the line of a finding or of a scored part is after the last line of the text of the reader, THEN the UI SHALL show the finding or the part as text with no control, with its points and its line.

#### Scenario: Finding on line 99 of a document of three lines
- **WHEN** the `Scoring` tab of a document of three lines has a finding on line 99, and the scorecard and the text have equal fingerprints
- **THEN** the tab shows the finding with its points and the line 99 as text with no control

### Requirement: Scorecard and text of one fingerprint
The UI SHALL make a finding or a scored part of the `Scoring` tab a control only while the fingerprint of the scorecard is equal to the fingerprint of the text of the reader. IF the two fingerprints are different, THEN the UI SHALL show each finding and each part as text with no control and SHALL load the text and the scorecard again one time. IF the two are different after that load, THEN the UI SHALL show a notice that the document changed.

#### Scenario: Paragraph that a user adds after the scorecard was read
- **WHEN** the UI has the scorecard of a document, a user adds a paragraph before the requirement `Hide status` in the file, and the reader loads the new text
- **THEN** the `Scoring` tab shows no control for the finding on `Hide status`, the UI reads the scorecard again, and the finding of the new scorecard goes to the heading line of `Hide status` in the new text

#### Scenario: Text of the reader is not loaded
- **WHEN** the UI has the scorecard of a document and the reader has no text of that document
- **THEN** the `Scoring` tab shows each finding and each part as text with no control

#### Scenario: Fingerprints that stay different
- **WHEN** the text and the scorecard have different fingerprints also after the UI loaded them again
- **THEN** the `Scoring` tab shows the scorecard with no control and a notice that the document changed

### Requirement: Rubric in the Scoring tab
The UI SHALL show the rubric at the end of the `Scoring` tab, with the formula for a part, a document and a container, the grade bands, and each scoring rule with its weight, its source and the layer that set the weight. The UI SHALL show the rubric also when the target has no score. The UI SHALL state in the rubric that the score uses only the committed project configuration files, and not the local override file or a personal setting.

#### Scenario: Weight that a layer changed
- **WHEN** the rubric has `requirement-scenario-limit` with the weight 0.5, the default weight 0.25 and the configuration as the layer that set the weight
- **THEN** the tab shows the rule with `0.5`, its pack, and the words that the configuration changed the weight from `0.25`

#### Scenario: Rubric of an unscored document
- **WHEN** the open document has no score
- **THEN** the tab shows the words `No score`, a sentence that no scoring rule selects the document, and the rubric

#### Scenario: Personal setting that the score does not use
- **WHEN** the user file of a person has `kb.disable` with `openspec-requirement-no-scenario`, the person runs `mission-control kb validate openspec`, and the person opens `spec.md` of the change `add-status` in the `Scoring` tab
- **THEN** `kb validate` reports no finding of that rule, the tab shows the finding `-8 openspec-requirement-no-scenario`, and the rubric shows the rule with `8` and the sentence that the score uses only the committed project configuration files

### Requirement: Container in the Scoring tab
WHEN the open document is a member of a live intent item, the UI SHALL show in the `Scoring` tab the score and the grade of the item and SHALL let the user open the scorecard of the item. The UI SHALL show in the scorecard of an item each member with its score, the lowest member and the number of scored members.

#### Scenario: From a document to its change
- **WHEN** a user activates the line of the change `add-status` in the `Scoring` tab of `spec.md`
- **THEN** the tab shows the four documents of the change with their scores, `proposal.md` as the lowest member and the count of four scored members

### Requirement: Shown scores
The UI SHALL show each score outside the `Scoring` tab cut to one decimal place and SHALL NOT round a score up. The UI SHALL show each score in the `Scoring` tab as the exact decimal text that the server gives. The UI SHALL show the grade that the server gives. The UI SHALL NOT compute a score or a grade.

#### Scenario: Score that would round up
- **WHEN** a live intent item has the score 89.99 and the grade B
- **THEN** its badge on the `Plan` board shows `B` and `89.9`, and its scorecard in the `Scoring` tab shows `B` and `89.99`

#### Scenario: Whole score
- **WHEN** a document has the score 92
- **THEN** the `Scoring` tab and each badge of that document show `92`

#### Scenario: Score with two decimal places
- **WHEN** a live intent item has the score 97.17
- **THEN** its badge on the `Plan` board shows `97.1`, and its scorecard in the `Scoring` tab shows `97.17`

### Requirement: Unscored targets in the UI
WHEN a target has no score, the UI SHALL show the words `No score` in place of a score and a grade, in the `Scoring` tab and in each badge of that target.

#### Scenario: Item without a score on the Plan board
- **WHEN** a live intent item has no score
- **THEN** its card on the `Plan` board shows `No score` and no grade letter

### Requirement: Reply that the UI cannot decode
IF the UI cannot decode the reply of `evaluate_workspace_sdlc`, of `save_workspace_workflow` or of `read_scorecard`, THEN the UI SHALL show a notice that names the command and that says to load the page again. The UI SHALL NOT state in that notice that a save failed.

#### Scenario: Evaluation reply in a different form
- **WHEN** the UI gets a reply of `evaluate_workspace_sdlc` that it cannot decode, because the server is of a different release
- **THEN** the UI shows a notice that names `evaluate_workspace_sdlc` and says to load the page again

#### Scenario: Save reply in a different form
- **WHEN** the server saves the workflow settings, and the UI cannot decode the reply of `save_workspace_workflow`
- **THEN** the UI shows a notice that says to load the page again, and the notice does not say that the settings were not saved
