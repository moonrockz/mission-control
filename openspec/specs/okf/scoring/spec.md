# okf/scoring Specification

## Purpose

Give each resource, each scored part of a resource and each container of resources a score and a grade, from the findings of the weighted rules of a rule plan, with a rubric that says how each score was made. The library does this without I/O, so the server, the CLI and a test get the same scores on each target.

A running example, which the scenarios use. The spec `spec.md` has three requirements. The rule `openspec-requirement-no-scenario` has the weight 8, and the team rule `requirement-scenario-limit` has the weight 0.5.

```text
spec.md
  Requirement: Show status       100
  Requirement: Hide status        92    -8    openspec-requirement-no-scenario
  Requirement: Refresh status   99.5    -0.5  requirement-scenario-limit
  resource: mean of 100, 92 and 99.5 = 97.17, no finding on the resource itself, grade A

change add-status
  proposal.md 85, design.md 100, spec.md 97.17, tasks.md 100
  container: mean = 95.54, lowest member 85, 4 scored members, grade A
```

## Requirements

### Requirement: Points values
The library SHALL accept a points value only when its text has one or more digits and then, optionally, a decimal point with one to six digits, and its value is 100 or less. IF a text is not such a text, THEN the library SHALL raise a typed error that names the text. The library SHALL give equal values for two texts of one number.

#### Scenario: Decimal points
- **WHEN** a caller makes points from the texts `8`, `0.5`, `0.125` and `0.000001`
- **THEN** the library accepts each text and keeps its exact value

#### Scenario: Refused texts
- **WHEN** a caller makes points from the texts `-1`, `1e2`, `101`, `0.1234567`, `.5`, `5.` and the empty text
- **THEN** the library raises a typed error for each text

#### Scenario: Two texts of one number
- **WHEN** a caller makes points from the texts `0.50` and `0.5`
- **THEN** the two values are equal, and the library writes each of them as `0.5`

#### Scenario: Text with too many digits
- **WHEN** a caller makes points from a text of 10000001 digits `0`
- **THEN** the library raises the typed error of a points value, and not an error of the decimal arithmetic

### Requirement: Scoring rules
The library SHALL treat each active rule of a rule plan that has a weight of more than zero as a scoring rule, and SHALL give one function of the rule plan that gives these rules. The library SHALL give each finding of a scoring rule whose subject is a resource the weight of that rule as its points, or the points that its check gave WHEN these are lower than the weight, and SHALL give each other finding zero points.

#### Scenario: Rule without a weight
- **WHEN** a rule plan has the rule `concept-missing-title` with the weight zero and that rule reports a finding
- **THEN** the finding has zero points and the rule selects no target for a score

#### Scenario: Two findings of one rule
- **WHEN** a rule in profile code with the weight 0.5 reports two findings on one part
- **THEN** each finding has 0.5 points and the part loses 1 point

#### Scenario: Rule with a weight that the configuration turns off
- **WHEN** the configuration gives `decision-needs-owner` the weight 8 and turns the rule off
- **THEN** the function of the rule plan does not give `decision-needs-owner`, and the rubric does not list it

#### Scenario: Points of an extension check
- **WHEN** the rule `release-note-fix-has-ticket` has the weight 8 and an extension check, and the check reports one finding with 2 points and one finding with no points on two parts
- **THEN** the first finding has 2 points and its part has the score 98, and the second finding has 8 points and its part has the score 92

#### Scenario: Points above the weight
- **WHEN** the bundle layer of `design` sets the weight of `release-note-fix-has-ticket` to 4, and the extension check reports a finding with 8 points on a part of a document of `design`
- **THEN** the finding has 4 points

#### Scenario: Points of a rule without a weight
- **WHEN** the rule `release-note-fix-has-ticket` has the weight zero, and its extension check reports a finding with 8 points
- **THEN** the finding has zero points and the rule selects no target for a score

### Requirement: Targets of a scoring rule
The library SHALL record in each validation run, for each scoring rule and each resource, the selection that validation used: no selection, the resource, or one or more parts. The library SHALL take the selected targets of a scoring rule for a score first from that record. WHEN a rule without a part selector applies to a resource, the library SHALL record the resource. WHEN a rule with a part selector selects no part of a resource, the library SHALL record no selection.

#### Scenario: Rule that selects requirement parts
- **WHEN** the rule `openspec-requirement-no-scenario` selects the requirement parts of `spec.md` of the running example
- **THEN** the rule has three selected targets, one for each requirement

#### Scenario: Rule without selected parts
- **WHEN** a rule from a profile declares no scored part and its rule set applies to `proposal.md`
- **THEN** the rule has `proposal.md` as its one selected target

#### Scenario: Selection that depends on the default status of a bundle
- **WHEN** a pack rule of the policy root with the weight 5 selects `status: stable` and reports no finding, a concept has no status, and its bundle first has the default status `stable` and then has no default status
- **THEN** the concept has the score 100 in the first case and no score in the second case, with the same view and the same text

### Requirement: Part selection of a scoring rule
The library SHALL take the selected parts of a pack rule from the key `part` of its selector. The library SHALL take the selection of a rule in profile code from the function that the rule declares, which gives for each resource no selection, the resource, or one or more parts. The library SHALL give no selected part to a pack rule without the key `part` and to a standalone Rego policy.

#### Scenario: Pack rule with a part selector
- **WHEN** the pack rule `requirement-scenario-limit` has `select: { type: Requirements Specification, part: { type: Requirement } }`, the check `parts: { of: { type: Scenario }, min: 0, max: 3 }` and a weight
- **THEN** the rule has the three requirement parts of `spec.md` as its selected targets

#### Scenario: Rule in profile code
- **WHEN** a rule in profile code declares a function that gives the parts with the fact `type: Requirement` of a proposed requirements specification, and no part of a different document
- **THEN** the rule has the three requirement parts of `spec.md` as its selected targets, and no part of `proposal.md`

#### Scenario: Dictionary rule on a document that the audit did not read
- **WHEN** the Prose Term Audit did not read `notes.md`, and the function of `dictionary-deprecated-synonym` gives no selection for it
- **THEN** the rule does not select `notes.md`, and `notes.md` gets no score from that rule

#### Scenario: Pack rule with a Rego check
- **WHEN** a pack rule has `select: { type: Runbook }`, an embedded Rego check and the weight 2, and the rule reports one finding with a line in a runbook
- **THEN** the runbook is the one selected target of the rule in that resource, and the finding takes 2 points from the resource and from no part

### Requirement: Scoring parts from trusted facts
The library SHALL select the scored parts of each scoring rule with only the facts that the rule counts: the facts that the layer of the rule trusts, and each fact when the rule has the permit for the facts of lower layers. The library SHALL use, for the scored parts of a rule, the facts that validation uses for the selector and the check of that rule.

#### Scenario: Sections that a bundle names requirements
- **WHEN** a classifier of the bundle layer gives the fact `type: Requirement` to each section of `spec.md` of the running example
- **THEN** the rule `openspec-requirement-no-scenario` of the policy root has the three requirements as its scored parts, and the resource has the score 97.17

#### Scenario: Lists that a bundle names scenarios
- **WHEN** a classifier of the bundle layer gives the fact `type: Scenario` to each list, `Hide status` has a list and no scenario, the configuration turns off `openspec-requirement-no-scenario`, and a pack rule of the policy root has `select: { type: Requirements Specification, part: { type: Requirement } }`, `parts: { of: { type: Scenario } }` and the weight 8
- **THEN** the pack rule reports `Hide status`, and the part of `Hide status` stays a scored part with the score 92

#### Scenario: Fact of the policy root
- **WHEN** a classifier of a pack that the configuration names gives the fact `type: Step` to the list items of a runbook, and a scoring rule of the same pack selects the parts with that fact
- **THEN** each such list item is a scored part of the rule

#### Scenario: Rule with the permit for the facts of lower layers
- **WHEN** a pack rule of the policy root has `select: { type: Runbook, part: { type: Step } }`, a weight and the permit for the facts of lower layers, and only a classifier of the bundle layer gives the fact `type: Step` to the list items of a runbook
- **THEN** each such list item is a target of the rule in validation and a scored part of the rule, and a finding of the rule on such a list item takes its points from that part

#### Scenario: Same rule without the permit
- **WHEN** the same pack rule of the policy root does not have the permit, and only a classifier of the bundle layer gives the fact `type: Step`
- **THEN** the rule has no target in the runbook in validation, validation records no selection of the rule for the runbook, and with no finding and no other scoring rule the runbook has no score

### Requirement: Findings on targets
The library SHALL attribute each finding of a scoring rule to the selected part of that rule whose key the finding has. IF the finding has no such key, THEN the library SHALL attribute it to the innermost selected part of that rule that has its line, and else to the resource. IF a finding of a scoring rule is on a resource that the record does not select for that rule, THEN the library SHALL add that resource to the targets of the rule after it reads the record.

#### Scenario: Finding with a line in a requirement
- **WHEN** `openspec-requirement-no-scenario` reports a finding on the heading line of `Hide status`
- **THEN** the finding is on the part of `Hide status` and not on the resource

#### Scenario: Finding without a line
- **WHEN** a scoring rule reports a finding for `proposal.md` with no line and no part
- **THEN** the finding is on the resource `proposal.md`

#### Scenario: Two selected parts that start on one line
- **WHEN** a scoring rule with the weight 80 selects a list and its first list item, which start on one line, and reports one finding with the key of each part
- **THEN** each of the two parts has the score 20, and the mean of the two parts is 20

#### Scenario: Finding on a part without a line
- **WHEN** a scoring rule reports a finding with the key of a part whose selector is a value in a named scheme
- **THEN** the finding is on that part

#### Scenario: Finding on a resource that the rule did not select
- **WHEN** a pack rule with the weight 8, the selector `type: Decision` and an embedded Rego check reports a finding on `guide.md`, and no other scoring rule selects `guide.md`
- **THEN** `guide.md` has the score 92, and the Decision that the rule selected has the score 100

#### Scenario: Line after the end of the text
- **WHEN** a scoring rule reports a finding with no part key on line 99 of a document of three lines
- **THEN** the finding is on the resource

### Requirement: Score of a part
The library SHALL give each part that at least one scoring rule selects a score of 100 minus the sum of the points of the findings on that part. IF the result is less than zero, THEN the library SHALL give the part the score zero.

#### Scenario: Requirement with one finding
- **WHEN** the part of `Hide status` has one finding with 8 points
- **THEN** the part has the score 92

#### Scenario: Part with more points than the base
- **WHEN** a part has findings with 130 points in total
- **THEN** the part has the score 0

#### Scenario: Part that no scoring rule selects
- **WHEN** no scoring rule selects the part of the heading `Purpose`
- **THEN** the part is not a scored part and is not in the mean of its resource

### Requirement: Score of a resource
WHEN a resource has a scored part, the library SHALL give the resource the mean of the scores of its scored parts, rounded to two decimal places, minus the points of the findings on the resource itself. WHEN a resource has no scored part and a scoring rule selects the resource, the library SHALL give the resource 100 minus the points of the findings on the resource itself. IF a result is less than zero, THEN the library SHALL give the score zero.

#### Scenario: Mean of three parts
- **WHEN** the scored parts of `spec.md` have the scores 100, 92 and 99.5 and the resource itself has no finding
- **THEN** the resource has the score 97.17

#### Scenario: Size does not change the score
- **WHEN** a spec has nine requirement parts and each part has one finding with 8 points
- **THEN** the resource has the score 92, as a spec with one such requirement has

#### Scenario: Resource with no scored part
- **WHEN** a scoring rule with the weight 15 selects `proposal.md`, reports one finding on it, and no scoring rule selects a part of `proposal.md`
- **THEN** the resource has the score 85

#### Scenario: Finding on the resource itself
- **WHEN** the mean of the scored parts of a resource is 97.17 and the resource itself has one finding with 0.125 points
- **THEN** the resource has the score 97.045

### Requirement: Containment facts
The library SHALL define the containment fact of a resource as a fact about the full resource with the key `member-of`, whose value is the identifier of the container. The library SHALL hold the fact with the classification vocabulary of the resource views, as one statement with the predicate `urn:mc:fact:member-of` and a plain literal. The library SHALL give the fact the origin of built-in code.

#### Scenario: Statement of a containment fact
- **WHEN** a caller makes the containment fact of the container `urn:mc:intent:add-status-5f0c9a1b` for the view of `proposal.md`
- **THEN** the classification has one statement whose subject is the IRI of the resource, whose predicate is `urn:mc:fact:member-of` and whose literal is `urn:mc:intent:add-status-5f0c9a1b`

### Requirement: Members of a container
The library SHALL take the resources that are members of a container from the containment facts of the resource views that have the origin of built-in code: a resource SHALL be a member of each container whose identifier is the value of such a fact of that resource. The library SHALL accept a resource and a container as a member of a container.

#### Scenario: Documents of a change
- **WHEN** the views of `proposal.md`, `design.md`, `spec.md` and `tasks.md` each have a containment fact with the identifier of the change `add-status`
- **THEN** the container `add-status` has these four resources as its members

#### Scenario: Resource without a containment fact
- **WHEN** the view of a Knowledge Base document has no containment fact
- **THEN** the document is a member of no container

#### Scenario: Frontmatter field with the key of the fact
- **WHEN** a document that is not in a live intent item has the frontmatter field `member-of` with the identifier of the change `add-status`
- **THEN** the document is not a member of the container `add-status`, and the score of that container does not change

#### Scenario: Containers as members
- **WHEN** a caller gives the scorecards of two containers, with the scores 95.54 and 80, as the members of a third container
- **THEN** the third container has the score 87.77 and two scored members

### Requirement: Score of a container
WHEN a container has a scored member, the library SHALL give the container the mean of the scores of its scored members, rounded to two decimal places, minus the points of the findings on the container itself. WHEN a container has no scored member and a scoring rule selects the container, the library SHALL give the container 100 minus the points of the findings on the container itself. IF a result is less than zero, THEN the library SHALL give the score zero.

#### Scenario: Mean of four members
- **WHEN** the members of `add-status` have the scores 85, 100, 97.17 and 100 and the container itself has no finding
- **THEN** the container has the score 95.54

#### Scenario: Mean is not cut to an integer
- **WHEN** a container has two members with the scores 100 and 89
- **THEN** the container has the score 94.5

### Requirement: Rounding of a mean
The library SHALL round each mean to two decimal places in one operation, from the exact sum of the scores and their number, with a tie away from zero. The library SHALL NOT round the result of a subtraction of points.

#### Scenario: Mean exactly between two results
- **WHEN** the scored parts of a resource have the scores 100 and 94.25
- **THEN** the mean 97.125 gives the score 97.13

#### Scenario: Mean just below a tie
- **WHEN** the library computes the mean of thirty values of 90 and one value that is `1e-60` less than 89.845
- **THEN** the mean is 89.99, and the grade of that score is B

#### Scenario: Subtraction after a mean
- **WHEN** the mean of the scored parts of a resource is 97.17 and the resource itself has one finding with 0.125 points
- **THEN** the score is 97.045 and has three decimal places

### Requirement: Targets without a score
IF no scoring rule selects a target and the target has no scored part and no scored member, THEN the library SHALL give the target no score. The library SHALL leave each target that has no score out of each mean.

#### Scenario: Document that no rule scores
- **WHEN** no scoring rule selects a Knowledge Base document or a part of it
- **THEN** the document has no score and does not have the score 100

#### Scenario: Container with one unscored member
- **WHEN** a container has one member with the score 80 and one member with no score
- **THEN** the container has the score 80 and one scored member

#### Scenario: Container with no members
- **WHEN** a container has no member and no scoring rule selects the container
- **THEN** the container has no score

### Requirement: Grades
The library SHALL give each score a grade from the grade bands of the rubric, and SHALL compare the exact score with the bands. The library SHALL use the bands A from 90, B from 80, C from 70, D from 60, and F below 60.

#### Scenario: Score just below a band
- **WHEN** a target has the score 89.99
- **THEN** the grade is B

#### Scenario: Score at the start of a band
- **WHEN** a target has the score 90
- **THEN** the grade is A

### Requirement: Lowest score and count
The library SHALL give in the scorecard of a resource the lowest score of its scored parts and the number of its scored parts. The library SHALL give in the scorecard of a container the lowest score of its scored members and the number of its scored members.

#### Scenario: Lowest member of a change
- **WHEN** the members of `add-status` have the scores 85, 100, 97.17 and 100
- **THEN** the scorecard of the container names `proposal.md` with the score 85 as the lowest member and has four scored members

### Requirement: Error findings in a scorecard
The library SHALL give in each scorecard the number of the findings with the severity error on the target, on its parts and on its members, plus the number of the rule problems of that scorecard. The library SHALL count a finding with zero points in that number. The library SHALL count an error finding of a rule of the merge itself, such as `rego-classifier-failed`, in the number of its resource, and SHALL give it no points and no target, whatever its weight.

#### Scenario: Error finding of a rule without a weight
- **WHEN** a member of a container has one error finding of a rule with the weight zero
- **THEN** the scorecard of the member and the scorecard of the container each have one error finding

#### Scenario: Rule problem and an error finding
- **WHEN** a scorecard has one error finding on a part and one rule problem
- **THEN** the scorecard has two error findings

#### Scenario: Failed classifier with a weight
- **WHEN** the configuration gives `rego-classifier-failed` the weight 8, a Rego classifier of a pack of the bundle layer of `team-x` fails on `guide.md`, and a scoring rule of the policy root selects `guide.md` and reports no finding
- **THEN** `guide.md` has the score 100 and one error finding, and the rubric does not list `rego-classifier-failed`

### Requirement: Rule problems in a scorecard
IF a scoring rule reports a finding whose subject is not a resource, THEN the library SHALL give it no points and SHALL put one rule problem, with the rule, the subject and the message, in each scorecard that it makes with the plan of that rule. The library SHALL keep one rule problem for each pair of a rule and a subject, and SHALL give a container each rule problem of its members one time. The library SHALL make no rule problem for a finding of a rule of the merge itself.

#### Scenario: Rego rule that reaches its step limit
- **WHEN** the standalone Rego rule `runbook-has-owner` has the weight 5, and its evaluation reaches its step limit and reports one error finding on its policy file
- **THEN** no target loses points, and the scorecard of each document of that rule plan has one rule problem that names `runbook-has-owner` and its policy file

#### Scenario: Message with no path
- **WHEN** a standalone Rego rule with the weight 5 and the severity warning reports a message with no path
- **THEN** no target loses points, and the scorecard has one rule problem for the rule, which it counts as one error finding

#### Scenario: Ten findings of one rule on one policy file
- **WHEN** an embedded Rego check of a pack rule with a weight fails for each of ten documents, and each failure is a finding on the pack
- **THEN** the scorecard has one rule problem for that rule and that pack

#### Scenario: Same rule problem in four members
- **WHEN** the scorecards of the four documents of `add-status` each have the same rule problem, and no target has an error finding
- **THEN** the scorecard of the container has one rule problem and one error finding

#### Scenario: Rule without a weight
- **WHEN** a rule with the weight zero reports a finding on its policy file
- **THEN** the scorecard has no rule problem

#### Scenario: Weight on a refusal of the merge
- **WHEN** the configuration gives `rule-override-refused` the weight 1, and the merge refuses one change of a bundle layer
- **THEN** the finding of the refusal has zero points, and no scorecard has a rule problem

### Requirement: Sources of the policy root that did not load
IF a rule pack or a standalone Rego policy that the policy root names is absent, cannot be read, does not parse or does not compile, THEN the library SHALL record the file in the rule plan, and SHALL put one rule problem, which names the file and the reason and names no rule, in each scorecard that it makes with that plan.

#### Scenario: Rego policy that does not compile
- **WHEN** the standalone Rego policy `rules/runbooks.rego` that the configuration names does not compile, and no document has a finding
- **THEN** each scorecard of that plan has one rule problem that names `rules/runbooks.rego` and the compile error and names no rule, and has one error finding

#### Scenario: Failed root source in a container with no member
- **WHEN** the plan has that problem, and the library scores a container with no member and the problems of the plan
- **THEN** the container has no score, one rule problem and one error finding

#### Scenario: Pack of a bundle layer that does not parse
- **WHEN** a rule pack that a bundle layer names does not parse
- **THEN** no scorecard has a rule problem for that pack, and validation reports `rule-pack-invalid` for it

### Requirement: Fingerprint and lines in a scorecard
The library SHALL give in the scorecard of a resource the fingerprint of the text that it scored. The library SHALL give the line where a scored part starts only for a part whose selector is a range of text. IF the text that a caller gives is not the text of the resource view, THEN the library SHALL raise a typed error and SHALL make no scorecard.

#### Scenario: Line of a requirement
- **WHEN** the part of `Hide status` starts on line 14 of the text of `spec.md`
- **THEN** the entry of that part has the line 14, and the scorecard has the fingerprint of that text

#### Scenario: Part with a selector in a named scheme
- **WHEN** a scoring rule selects a part whose selector is a value in a named scheme
- **THEN** the entry of that part has no line, and a finding with a line is not on that part

#### Scenario: Text of a different revision
- **WHEN** a caller gives the view of one text of a document and a different text of that document
- **THEN** the library raises a typed error

### Requirement: Rubric
The library SHALL make a rubric from a rule plan. The rubric SHALL have the base score 100, the grade bands, the text of the formula for a part, a resource and a container, and each scoring rule with its weight, its default weight, its source, the layer that defines the rule and the layer that set the weight.

#### Scenario: Weight that the configuration raised
- **WHEN** a pack defines `requirement-scenario-limit` with the weight 0.25 and the configuration sets the weight 0.5
- **THEN** the rubric lists the rule with the weight 0.5, the default weight 0.25, the pack as its source and the configuration as the layer that set the weight

#### Scenario: Rule without a weight is not in the rubric
- **WHEN** a rule plan has a rule with the weight zero
- **THEN** the rubric does not list the rule

### Requirement: Rubric digest
The library SHALL make a digest of each rubric from the base score, the grade bands, the formula and the name and the weight of each scoring rule in the order of the rule names. Each scorecard SHALL name the digest of the rubric that made its score.

#### Scenario: Same rules in another order
- **WHEN** two rule plans have the same scoring rules with the same weights and define them in a different order
- **THEN** the two rubrics have the same digest

#### Scenario: Changed weight
- **WHEN** the weight of one scoring rule changes from 8 to 12
- **THEN** the rubric has a different digest

#### Scenario: Changed selector with the same name and weight
- **WHEN** one scoring rule gets a different selector and keeps its name and its weight
- **THEN** the rubric has the same digest

### Requirement: Same scores on each target
The library SHALL compute each score with exact decimal arithmetic and without I/O. IF a decimal operation of a score raises an error, THEN the library SHALL raise a typed scoring error that names the target, and SHALL make no scorecard for that target. The library SHALL give the same scorecards for the same rule plan, resource views, texts, findings and selections on the wasm, wasm-gc, js and native targets.

#### Scenario: Mean with a repeating fraction
- **WHEN** a caller scores three parts with the scores 100, 92 and 99.5 on each of the four targets
- **THEN** each target gives the score 97.17

#### Scenario: Many findings with the largest points
- **WHEN** a caller scores a part that has 1000000 findings of a rule with the weight 100
- **THEN** the part has the score 0, and the library raises no error

### Requirement: Extensions of a rule plan that did not load
IF a rule plan uses an extension that is unavailable or that no declaration names, THEN the library SHALL put one rule problem, which names the extension and the reason and names no rule, in each scorecard that it makes with that plan. The library SHALL give the `extension-unavailable` finding no points.

#### Scenario: Extension without a permit
- **WHEN** a rule plan uses `team-notes`, `team-notes` is unavailable because it has no permit, and no document has a finding of a scoring rule
- **THEN** each scorecard of that plan has one rule problem that names `team-notes` and the reason and names no rule, and has one error finding

#### Scenario: Weight on the finding of the merge
- **WHEN** the configuration gives `extension-unavailable` the weight 8, and a rule plan uses an extension that is unavailable
- **THEN** the finding has zero points, no target loses points, and the rubric does not list `extension-unavailable`

#### Scenario: Container with no member
- **WHEN** the plan has that problem, and the library scores a container with no member and the problems of the plan
- **THEN** the container has no score, one rule problem and one error finding

### Requirement: Extension that the host stopped in a scorecard
IF a report has an `extension-stopped` finding, THEN the library SHALL put one rule problem, which names the extension and the reason of the stop and names no rule, in each scorecard that it makes with that report and its rule plan. The library SHALL give the `extension-stopped` finding no points.

#### Scenario: Scoring rule that stopped after sixty documents
- **WHEN** the call port of the scoring rule `release-note-fix-has-ticket` reaches the limit for its total time after 60 documents of 200
- **THEN** each scorecard of that plan has one rule problem that names the extension and the total time, and no target of the other 140 documents loses points for that rule
