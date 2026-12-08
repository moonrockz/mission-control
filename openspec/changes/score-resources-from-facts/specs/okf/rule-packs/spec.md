# Spec Delta

## ADDED Requirements

### Requirement: Rule weight in packs
The library SHALL accept the key `weight` for a pack rule, SHALL read its points value from the text of the YAML value, and SHALL use the weight zero when a rule gives no weight. IF the text of `weight` is not a points value, THEN the parse SHALL raise an error that names the rule and the line.

#### Scenario: Decimal weight
- **WHEN** a pack rule has `weight: 0.5`
- **THEN** the rule has the weight 0.5 as an exact value

#### Scenario: Weight that a floating-point number does not hold
- **WHEN** a pack rule has `weight: 0.1`
- **THEN** the rule has the weight 0.1 as an exact value

#### Scenario: Default weight
- **WHEN** a pack rule has no `weight` key
- **THEN** the rule has the weight zero

#### Scenario: Negative weight
- **WHEN** a pack rule has `weight: -3`
- **THEN** the parse raises an error that names the rule and the line of the key

#### Scenario: Weight with an exponent or with too many decimal places
- **WHEN** a pack with one rule has `weight: 1e0`, and a second pack with one rule has `weight: 100.00000000000000001`
- **THEN** the parse of each pack raises an error that names its rule and the line of the key

#### Scenario: Weight of a rule that selects parts
- **WHEN** a pack rule has `select: { type: Spec Delta, part: { type: Requirement } }`, `parts: { of: { type: Scenario }, min: 0, max: 3 }` and `weight: 0.25`
- **THEN** the parse accepts the rule with the weight 0.25

#### Scenario: Weight does not change the checks of a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement } }`, an embedded Rego check and `weight: 2`
- **THEN** the parse raises the error for a check that cannot read a part, as it does for the same rule without a weight

### Requirement: Rule weight layers
The library SHALL let the policy root set the weight of each rule. A more specific layer SHALL be able to raise the weight of a rule that has a weight above zero at the policy root, and to lower a weight only when the policy root marks the rule as overridable. IF a layer lowers the weight of a rule that is not overridable, or gives a weight to a rule that has the weight zero at the policy root, THEN the library SHALL keep the weight and SHALL report a `rule-override-refused` finding.

#### Scenario: Raised weight in a bundle
- **WHEN** the policy root sets the weight of `decision-needs-owner` to 8 and a bundle layer sets it to 12
- **THEN** the merged weight for that bundle is 12

#### Scenario: Lowered weight refused
- **WHEN** the policy root sets the weight of `decision-needs-owner` to 8 without marking the rule overridable, and a bundle layer sets it to 2
- **THEN** the merged weight is 8 and the merge reports a `rule-override-refused` finding that names the bundle and the rule

#### Scenario: Weight from zero refused
- **WHEN** the policy root gives `decision-needs-owner` no weight, and a bundle layer sets its weight to 5
- **THEN** the merged weight is zero, the rule is not a scoring rule, and the merge reports a `rule-override-refused` finding that names the bundle and the rule

#### Scenario: Weighted rule of a bundle pack
- **WHEN** a pack of the bundle layer of the bundle `design` defines the rule `step-needs-owner` with `weight: 5`
- **THEN** the rule runs for that bundle with the weight zero, each finding of the rule has zero points, and the merge reports a `rule-override-refused` finding

#### Scenario: Lowered weight of an overridable rule
- **WHEN** the policy root marks `decision-needs-owner` as overridable and a bundle layer sets its weight to zero
- **THEN** the merged weight for that bundle is zero and the rule is not a scoring rule for that bundle

### Requirement: Rule weight in merge results
The library SHALL return from a merge the default weight and the effective weight of each rule, and the layer that set the effective weight. The same layers SHALL always give the same weights.

#### Scenario: Layer that set a weight
- **WHEN** a pack gives `requirement-scenario-limit` the weight 0.25 and the policy root sets the weight 0.5
- **THEN** the merge gives the rule the default weight 0.25, the effective weight 0.5 and the policy root as the layer that set the weight

### Requirement: Merge order of rules
The library SHALL order the rules of a merge as follows: the rules of the merge itself, the rules of the built-in rule sets, the rules of the sources of the policy root, and then the rules of the sources of each more specific layer. The library SHALL keep the order of the sources of a layer and the order of the rules of a source.

#### Scenario: Two packs of one bundle layer
- **WHEN** the bundle layer of the bundle `design` names the packs `dates.yaml` and `iso-dates.yaml` in that order
- **THEN** each rule of `dates.yaml` is earlier in the merge order than each rule of `iso-dates.yaml`, and each rule of the policy root is earlier than the rules of the two packs

### Requirement: Rule replacement permit
The policy root SHALL have the permit to replace each rule. A more specific layer SHALL have the permit only for a rule that the policy root marks as overridable or that the same layer defines, and never for a rule of the merge itself. IF a rule replaces an active rule that is earlier in the merge order, and its layer does not have the permit, THEN the library SHALL keep the named rule active, SHALL run the new rule, and SHALL report a `rule-override-refused` finding that names both rules.

#### Scenario: Replacement of a rule that is not overridable
- **WHEN** the policy root defines `decision-needs-owner` without the overridable mark, and a bundle pack defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the two rules run for that bundle, the merge result gives no replaced rule for `design-decision-needs-owner`, and the merge reports a `rule-override-refused` finding that names both rules

#### Scenario: Replacement by the policy root
- **WHEN** a pack of the configuration defines `design-decision-needs-owner` with `replaces: decision-needs-owner`, and no layer marks `decision-needs-owner` as overridable
- **THEN** only `design-decision-needs-owner` runs

#### Scenario: Replacement of a rule of the same layer
- **WHEN** the first pack of the bundle `design` defines `decision-needs-date`, the second pack of that bundle defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the policy root does not mark `decision-needs-date` as overridable
- **THEN** only `decision-needs-iso-date` runs for that bundle, and the merge reports no `rule-override-refused` finding and no `rule-pack-invalid` finding

#### Scenario: Replacement of a rule of the merge by a bundle
- **WHEN** a bundle pack defines `team-refusals` with `replaces: rule-override-refused`
- **THEN** the merge still reports each refused change as a `rule-override-refused` finding, `team-refusals` runs, and the merge reports a `rule-override-refused` finding that names `team-refusals` and `rule-override-refused`

#### Scenario: Replacement of a rule of the merge by the policy root
- **WHEN** a pack of the configuration defines `team-disabled-report` with `replaces: rule-disabled`
- **THEN** the merge reports no `rule-disabled` finding, as when the configuration turns `rule-disabled` off, and `team-disabled-report` runs

#### Scenario: Replaced scoring rule that is overridable
- **WHEN** the policy root marks `requirement-scenario-limit`, which has the weight 0.5, as overridable, and a bundle pack defines `team-scenario-limit` with `replaces: requirement-scenario-limit` and `weight: 2`
- **THEN** only `team-scenario-limit` runs for that bundle, and it has the weight zero

### Requirement: Profile definitions that a rule counts
WHERE a rule does not have the permit for the facts of lower layers, the library SHALL give its checks only the profile definitions of the layers that the rule trusts, such as the vocabulary of the fields, and only the documents, the derived metadata and the links that those definitions give. WHERE a rule has the permit, the library SHALL give its checks the profile definitions, the documents and the links of each layer of the rule plan.

#### Scenario: Bundle vocabulary and a rule of the policy root
- **WHEN** the configuration gives `frontmatter-unknown-key` the weight 8, `guide.md` of the bundle `team-x` has the key `audience`, and a pack of the bundle layer of `team-x` has only a vocabulary that defines `audience`
- **THEN** the rule reports `audience` on `guide.md`, and `guide.md` has the score 92

#### Scenario: Bundle vocabulary and a rule with the permit
- **WHEN** the same workspace has the policy root that names `frontmatter-unknown-key` in its list of rules that trust the facts of lower layers
- **THEN** the rule reports no finding on `guide.md`, and `guide.md` has the score 100

#### Scenario: Rule of a bundle layer and the vocabulary of its layer
- **WHEN** a pack of the bundle layer of `team-x` has a vocabulary that defines `audience` and a rule that requires the field `audience`, and `guide.md` of `team-x` has no field `audience`
- **THEN** the rule reports the missing field on `guide.md`

#### Scenario: Document type that a bundle profile derives
- **WHEN** the bundle layer of `team-x` names a profile that derives the type `Spec Delta` for `notes/spec.md`, the policy root names no such profile, and a pack rule of the policy root with the weight 8 selects `type: Spec Delta` and requires the field `owner`
- **THEN** the rule does not select `notes/spec.md`, reports no finding on it, and takes no points from it

## MODIFIED Requirements

### Requirement: Rule replacement
WHEN a pack rule has `replaces: RULE`, the named rule is an active rule that is earlier in the merge order, and the layer of the pack has the permit to replace it, the library SHALL turn off the named rule and SHALL run the new rule in its place. IF no active rule that is earlier in the merge order has that name, THEN the library SHALL report a `rule-pack-invalid` finding that names both rules.

#### Scenario: Replace an inherited rule
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a bundle pack defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** only `design-decision-needs-owner` runs for that bundle

#### Scenario: Target that is later in the merge order
- **WHEN** the first pack of the bundle `design` defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the second pack of that bundle defines `decision-needs-date`
- **THEN** the two rules run for that bundle, and the merge reports a `rule-pack-invalid` finding that names both rules

### Requirement: Rule layers
The library SHALL merge rule layers in order from the policy root to the most specific layer. A more specific layer SHALL be able to add a rule and raise a severity. A more specific layer SHALL be able to lower a severity or turn off a rule only when the policy root marks the rule as overridable, and to replace a rule only when the policy root marks the rule as overridable or the same layer defines the rule.

#### Scenario: Lowered severity refused
- **WHEN** the policy root sets `decision-needs-owner` to `error` without marking it overridable, and a more specific layer sets it to `warn`
- **THEN** the merged severity is `error` and the merge reports a `rule-override-refused` finding
