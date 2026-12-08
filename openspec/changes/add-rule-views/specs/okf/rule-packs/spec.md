# Spec Delta

## ADDED Requirements

### Requirement: Layer steps in merge results
The library SHALL return from a merge, for each rule, each change that the policy root and each more specific layer asked for that rule, in layer order, with the result of each change: applied, or refused with its reason. The changes SHALL be a severity, a weight, turning the rule off, the overridable mark, the permit for the facts of lower layers, and a replacement. The same layers SHALL always give the same steps.

#### Scenario: Refused lower severity
- **WHEN** the policy root sets `decision-needs-owner` to `error` without the overridable mark, and the bundle layer of `design` sets it to `warn`
- **THEN** the merge result gives the rule a step of the policy root with the severity error, applied, and a step of the bundle layer of `design` with the severity warning, refused because the rule is not overridable

#### Scenario: Weight of the policy root
- **WHEN** a pack gives `requirement-scenario-limit` the weight 0.25 and the policy root sets the weight 0.5
- **THEN** the merge result gives the rule a step of the policy root with the weight 0.5, applied

#### Scenario: Rule that no layer changes
- **WHEN** no layer asks a change for `concept-missing-title`
- **THEN** the merge result gives the rule no step with a change

### Requirement: Replacement steps in merge results
The library SHALL give a replacement in the merge result of the rule that asks for it and of the rule that it names, with the layer of the request and its result. IF the merge refuses a replacement, THEN the step SHALL give the reason: the rule is not overridable, or the rule is a rule of the merge itself.

#### Scenario: Refused replacement
- **WHEN** the policy root does not mark `openspec-requirement-no-shall` as overridable, and a pack of the bundle layer of `design` defines `design-requirement-wording` with `replaces: openspec-requirement-no-shall`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, refused because the rule is not overridable

#### Scenario: Applied replacement
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a pack of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, applied

### Requirement: Selector and check text in merge results
The library SHALL return from a merge, for each pack rule, the text of its selector and of its check in the YAML flow form with the keys in a fixed order, and, for each rule of a profile or of a standalone Rego policy, a text that names the kind of its check. The library SHALL give the same texts for two pack rules with the same selector and check.

#### Scenario: Pack rule with a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement }, type: Spec Delta }` and `parts: { of: { type: Scenario }, min: 0, max: 3 }`
- **THEN** the selector text is `{ type: Spec Delta, part: { type: Requirement } }`, and the check text names the check `parts` with its keys `of`, `min` and `max`

#### Scenario: Rule of a standalone Rego policy
- **WHEN** a standalone Rego policy `policies/review.rego` defines the rule `review-open-question`
- **THEN** the check text names a Rego rule of `policies/review.rego`, and the rule has no selector text
