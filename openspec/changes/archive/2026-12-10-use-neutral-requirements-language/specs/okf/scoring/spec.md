# Spec Delta

## MODIFIED Requirements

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
