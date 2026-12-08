# Spec Delta

## ADDED Requirements

### Requirement: Layer steps in merge results
The library SHALL return from a merge, for each rule, each change that the policy root and each more specific layer asked for that rule, in layer order, with its source and its result. The changes SHALL be a severity, a weight, turning the rule off, the overridable mark, the lower-facts permit, and a replacement. The source SHALL be a setting with its file and key, a command-line option, a rule definition, or a default of a built-in policy. The same layers SHALL always give the same steps.

#### Scenario: Refused lower severity
- **WHEN** the policy root sets `decision-needs-owner` to `error` without the overridable mark, and the bundle layer of `design` sets it to `warn`
- **THEN** the merge result gives the rule a step of the policy root with the severity error, applied, and a step of the bundle layer of `design` with the severity warning, refused because the rule is not overridable

#### Scenario: Weight of the policy root
- **WHEN** a pack gives `requirement-scenario-limit` the weight 0.25 and the policy root sets the weight 0.5 in `kb.weight` of `mission-control.toml`
- **THEN** the merge result gives the rule a step of the policy root with the weight 0.5, applied, with the setting `kb.weight` of `mission-control.toml` as its source

#### Scenario: Settings of two configuration files
- **WHEN** `mission-control.toml` sets the severity of `link-broken` to `error`, and `mission-control.yaml` beside it turns off `frontmatter-unknown-key`
- **THEN** the step of the policy root of `link-broken` has the setting `kb.severity` of `mission-control.toml` as its source, and that of `frontmatter-unknown-key` has the setting `kb.disable` of `mission-control.yaml`

#### Scenario: Option of the command line
- **WHEN** `kb validate` runs with `--severity link-broken=error`, and the policy root marks `link-broken` as overridable
- **THEN** the step of the command-line layer of `link-broken` has the severity error, applied, with the option `--severity` as its source

#### Scenario: Rule that no layer changes
- **WHEN** no layer asks a change for `openspec-requirement-no-scenario` of the `openspec` profile, and no rule definition or built-in default gives it a mark
- **THEN** the merge result gives the rule no step with a change

#### Scenario: Overridable mark of a pack and of a built-in set
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the key `overridable: true`, and the built-in rule set `advisory` marks its rule `link-broken` as overridable
- **THEN** the step of the policy root of `requirement-scenario-limit` has the mark with the rule definition of `rules/decisions.yaml` as its source, and that of `link-broken` has the mark with the default of `advisory` as its source

#### Scenario: Change of a rule that is not active
- **WHEN** the policy root turns off `frontmatter-unknown-key` and marks it as overridable, and the bundle layer of `design` turns it off
- **THEN** the step of the bundle layer of `design` of that rule has the change turn off, not applied because the rule is not active

### Requirement: Replacement steps in merge results
The library SHALL give a replacement in the merge result of the rule that asks for it, and of the named rule when the plan has a different rule with that name, with the layer of the request and its result. IF the merge refuses a replacement for a permit, THEN the step SHALL give the reason: the rule is not overridable, or it is a rule of the merge itself. IF the named rule is absent, is itself, is later in the merge order or is not active, THEN the step SHALL say that it is not applied and why.

#### Scenario: Refused replacement
- **WHEN** the policy root does not mark `openspec-requirement-no-shall` as overridable, and a pack of the bundle layer of `design` defines `design-requirement-wording` with `replaces: openspec-requirement-no-shall`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, refused because the rule is not overridable

#### Scenario: Applied replacement
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a pack of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, applied

#### Scenario: Replacement of a rule of the same layer
- **WHEN** the first pack of the bundle `design` defines `decision-needs-date`, and the second pack defines `decision-needs-iso-date` with `replaces: decision-needs-date`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, applied

#### Scenario: Target that does not exist
- **WHEN** a pack of the bundle layer of `design` defines `design-check` with `replaces: no-such-rule`
- **THEN** the merge result gives `design-check` a step with the replacement, not applied because no rule has that name, and gives no step to a rule `no-such-rule`

#### Scenario: Target that is later in the merge order
- **WHEN** the first pack of the bundle `design` defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the second pack defines `decision-needs-date`
- **THEN** the merge result gives each of the two rules a step with the replacement, not applied because the named rule is later in the merge order

#### Scenario: Target that is not active
- **WHEN** the policy root turns off `frontmatter-unknown-key`, and a pack of the bundle layer of `design` defines `design-keys` with `replaces: frontmatter-unknown-key`
- **THEN** the merge result gives each of the two rules a step with the replacement, not applied because the named rule is not active

#### Scenario: Rule that names itself
- **WHEN** a pack of the bundle layer of `design` defines `self-check` with `replaces: self-check`
- **THEN** `self-check` stays active, and the merge result gives it one step of the bundle layer of `design` with one replacement of `self-check`, not applied because the rule names itself

### Requirement: Weight of a rule of the merge
IF a layer asks a weight for a rule of the merge itself, THEN the library SHALL refuse that change with the reason that a rule of the merge takes no points, and the rule SHALL keep the weight zero.

#### Scenario: Weight for a failed classifier
- **WHEN** `kb.weight` of `mission-control.toml` gives `rego-classifier-failed` the weight 5
- **THEN** the merge result gives `rego-classifier-failed` the effective weight 0 and a step of the policy root with the weight 5, refused because a rule of the merge takes no points

### Requirement: Merge problems in merge results
WHEN the merge refuses a rule definition because a rule with that name is already defined, or a layer asks a change for a name that no rule has, the library SHALL return a typed merge problem with the rule name, the source and the kind of the problem, in addition to its issue.

#### Scenario: Duplicate definition
- **WHEN** `rules/team-design.yaml` of the bundle layer of `design` defines `decision-needs-owner`, which `rules/decisions.yaml` of the policy root defines
- **THEN** the merge result has one planned rule `decision-needs-owner` from `rules/decisions.yaml`, and a merge problem of the kind duplicate definition that names the rule and `rules/team-design.yaml`

#### Scenario: Setting for an unknown rule
- **WHEN** the bundle layer of `design` sets the severity of `no-such-rule`
- **THEN** the merge result has a merge problem of the kind unknown rule that names `no-such-rule` and the settings of the bundle layer of `design`

### Requirement: Counted facts in merge results
The library SHALL return from a merge, for each planned rule, the kind of facts that it counts: the facts that the layer of the rule trusts, each fact for a rule with the permit, the `classifier-problem` facts of each origin that is not the resource for `rego-classifier-failed`, or the decisions of the merge for each other rule of the merge itself.

#### Scenario: Rule with the permit of a pack
- **WHEN** a pack of the policy root gives `requirement-needs-scenario` the key `trust-lower-facts: true`
- **THEN** the merge result says that the rule counts each fact

#### Scenario: Rule of the merge
- **WHEN** a caller merges any policy root
- **THEN** the merge result says that `rego-classifier-failed` counts the `classifier-problem` facts of each origin that is not the resource, and that `rule-disabled` counts the decisions of the merge

### Requirement: Selector and check text in merge results
The library SHALL return from a merge, for each pack rule, the text of its selector and of its check in the YAML flow form with the keys in a fixed order, and, for each rule of a profile or of a standalone Rego policy, a text that names the kind of its check. The library SHALL give the same texts for two pack rules with the same selector and check.

#### Scenario: Pack rule with a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement }, type: Spec Delta }` and `parts: { of: { type: Scenario }, min: 0, max: 3 }`
- **THEN** the selector text is `{ type: Spec Delta, part: { type: Requirement } }`, and the check text names the check `parts` with its keys `of`, `min` and `max`

#### Scenario: Rule of a standalone Rego policy
- **WHEN** a standalone Rego policy `policies/review.rego` defines the rule `review-open-question`
- **THEN** the check text names a Rego rule of `policies/review.rego`, and the rule has no selector text
