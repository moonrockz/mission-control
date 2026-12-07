# Spec Delta

## REMOVED Requirements

### Requirement: Open-closed DocumentScorer pipeline
**Reason**: Scores come from the weighted rules of the rule plan of the workspace, for each resource kind that has a view. The trait `DocumentScorer` and its three implementations read only OpenSpec documents and kept their points in code.
**Migration**: Write a rule in a rule pack, in Rego or in a profile, and give it a weight in the pack or in the `kb.weight` setting. The rule set `openspec-quality`, the weights of `openspec-requirement-no-shall` and `openspec-requirement-no-scenario`, and the dictionary hygiene rules give the findings of the three scorers.

## ADDED Requirements

### Requirement: Gate input from the scorecard
WHEN the server evaluates the gates of a live intent item, the server SHALL give the policy the exact score of the item, the lowest score of its scored members, the number of its scored members and the number of its error findings.

#### Scenario: Decimal score just below the floor
- **WHEN** a workspace configures `min_scorecard = 95` and an intent item scores 94.99
- **THEN** the Rego scorecard floor gate fails

#### Scenario: Input of the worked example
- **WHEN** the live change `add-status` has the score 95.54, the lowest member score 85, four scored members and one error finding
- **THEN** the policy input has `score` 95.54, `lowest_member_score` 85, `member_count` 4 and `error_findings` 1

### Requirement: Default gate policy for error findings and unscored items
The default policy SHALL fail the gates of an item that has an error finding. WHEN an item has no score, the default policy SHALL pass the scorecard floor gate with the detail `no score`.

#### Scenario: Error finding fails the gates
- **WHEN** an intent item scores 95.54 with `min_scorecard = 95` and one of its documents has one error finding
- **THEN** the scorecard floor gate passes, the error findings gate fails, and `evaluate_workspace_sdlc` reports `gates_passed = false`

#### Scenario: Item without a score
- **WHEN** no scoring rule selects a document of an intent item or a part of such a document
- **THEN** the item has no score and the scorecard floor gate passes with the detail `no score`

### Requirement: Rule plan of a workspace
The server SHALL make the rule plan for each bundle of a workspace from the `kb` section of the configuration and from the bundle layer of that bundle, with the same merge as `kb validate`. The server SHALL add the rule set `openspec-quality` and the dictionary hygiene rules to the policy root.

#### Scenario: Weight from the project configuration
- **WHEN** the project configuration of a workspace has `kb.weight` with the entry `openspec-requirement-no-scenario` and the value `20`
- **THEN** a finding of that rule in the workspace has 20 points

#### Scenario: Rule that the configuration turns off
- **WHEN** the project configuration has `kb.disable` with `openspec-document-too-short`
- **THEN** the rule reports no finding and is not in the rubric

#### Scenario: Weighted rule of a bundle layer
- **WHEN** a pack of the bundle layer of a Knowledge Base bundle defines a rule with a weight, and the configuration gives that rule no weight
- **THEN** a finding of that rule has zero points, the rule is not in the rubric, and the reply of `read_scorecard` for a document of that bundle names the refused weight in its problems

#### Scenario: Refused change of a bundle
- **WHEN** a bundle layer lowers the weight of a rule that the configuration does not mark as overridable
- **THEN** the weight stays as the configuration sets it, and the reply of `read_scorecard` for a document of that bundle names the refused change in its problems

### Requirement: Classifier rules of the workspace in the server
The server SHALL make each resource view with the classifiers of the rule plan of the bundle of the document, which are the classifiers of the built-in profiles and the classifier rules of the packs of the workspace. The server SHALL use the same view of a document for the reply of `read_resource_view` and for the score of that document.

#### Scenario: Team classifier and team scoring rule
- **WHEN** a pack that the configuration of the workspace names has a classifier rule that gives the fact `type: Step` to the list items of a runbook, and a weighted rule with `select: { type: Runbook, part: { type: Step } }`
- **THEN** the reply of `read_resource_view` for a runbook has the fact `type: Step` on each such part, and the scorecard of that runbook has one scored part for each such part

#### Scenario: Workspace without a pack
- **WHEN** the configuration of a workspace names no pack
- **THEN** the views have the facts of the built-in profiles only, as before this change

### Requirement: Containment facts of live intent items
The server SHALL state, for each document of a live intent item, one containment fact on the view of that document, with the identifier of the item as its value. The server SHALL state no containment fact for a document of an archived change. The server SHALL give the scoring library the views, and the library SHALL take the members of each item from these facts.

#### Scenario: Document of a live change
- **WHEN** a client invokes `read_resource_view` for `proposal.md` of the live change `add-status`
- **THEN** the reply has a fact about the full resource with the key `member-of` and the identifier of the item `add-status` as its value

#### Scenario: Document of an archived change
- **WHEN** a client invokes `read_resource_view` for a document of an archived change
- **THEN** the reply has no fact with the key `member-of`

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
WHEN a client invokes `read_scorecard` for a document, a live intent item or the workspace, the server SHALL return the scorecard of that target with its entries, its findings with their points, and the rubric of its rule plan. The command SHALL write nothing and SHALL make no binding for a resource. IF the target is not in the workspace, THEN the server SHALL refuse the command with a message that names the target.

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
WHILE the inspector shows the `Scoring` tab, the UI SHALL show the grade of the open document on the tab label, and SHALL show no grade there for a document that has no score. WHEN a user selects the `Scoring` tab, the UI SHALL keep that tab selected when the user opens another document in the same perspective, until the page is closed.

#### Scenario: Tab label shows the grade of the open document
- **WHEN** `spec.md` of the change `add-status` has the score 97.17 and the grade A, and a user opens it in Review
- **THEN** the label of the `Scoring` tab shows `A`

#### Scenario: Tab label of a document without a score
- **WHEN** a user opens a Knowledge Base document that no scoring rule selects
- **THEN** the label of the `Scoring` tab shows no grade

#### Scenario: Selected Scoring tab stays selected for the next document
- **WHEN** a user selects the `Scoring` tab while reading `docs/guide.md` and then follows a link to `docs/setup.md` in the Knowledge Base reader
- **THEN** the inspector shows the `Scoring` tab of `docs/setup.md`

### Requirement: Finding and part links in the Scoring tab
WHEN a user activates a finding that has a line, or a scored part, in the `Scoring` tab of an in-workspace document, the UI SHALL select the `Source` mode of the reader, SHALL move the Source view to that line, and SHALL keep the `Scoring` tab selected. The UI SHALL show a finding without a line as text with no control. The UI SHALL show no highlight and no pin in the document for a finding.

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

#### Scenario: No mark for a finding in the document
- **WHEN** a user reads `spec.md` of the change `add-status` in Preview mode, and `Hide status` has a finding
- **THEN** the rendered document has no highlight and no pin for the finding, and a click on the mark of a comment thread still selects the `Comments` tab

### Requirement: Rubric in the Scoring tab
The UI SHALL show the rubric at the end of the `Scoring` tab, with the formula for a part, a document and a container, the grade bands, and each scoring rule with its weight, its source and the layer that set the weight. The UI SHALL show the rubric also when the target has no score.

#### Scenario: Weight that a layer changed
- **WHEN** the rubric has `requirement-scenario-limit` with the weight 0.5, the default weight 0.25 and the configuration as the layer that set the weight
- **THEN** the tab shows the rule with `0.5`, its pack, and the words that the configuration changed the weight from `0.25`

#### Scenario: Rubric of an unscored document
- **WHEN** the open document has no score
- **THEN** the tab shows the words `No score`, a sentence that no scoring rule selects the document, and the rubric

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
