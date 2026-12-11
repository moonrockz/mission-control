# Spec Delta

## MODIFIED Requirements

### Requirement: Part selectors of a rule
WHERE the selector of a pack rule has the key `part` with a mapping of facts, the library SHALL select, in each document that matches the other keys of the selector, each part that has every one of those facts among the facts that the rule counts. Each finding of the rule SHALL have the path of the document and the key of the part.

#### Scenario: Requirements of spec deltas
- **WHEN** a rule has `select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }` and a proposed requirements specification has two parts of the type `Requirement`
- **THEN** the rule has two targets in that document, one for each requirement

#### Scenario: Current requirements specification and a selector with a baseline
- **WHEN** a rule has `select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }` and a current requirements specification has two parts of the type `Requirement`
- **THEN** the rule has no target in that document

#### Scenario: Two parts on one line
- **WHEN** a rule selects a list and its first list item, which start on one line, and reports each of them
- **THEN** the two findings have the same line and different part keys

#### Scenario: Part with a selector in a named scheme
- **WHEN** a provider gives a part with the scheme `office.selector/1`, and a rule that selects that part reports it
- **THEN** the finding has the path of the document and the key of the part, and it has no line

#### Scenario: Part key with a text value
- **WHEN** a rule has `select: { part: intro }`
- **THEN** the library matches `part` as a frontmatter field, as it did before this change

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
- **WHEN** a pack rule has `select: { type: Requirements Specification, part: { type: Requirement } }`, `parts: { of: { type: Scenario }, min: 0, max: 3 }` and `weight: 0.25`
- **THEN** the parse accepts the rule with the weight 0.25

#### Scenario: Weight does not change the checks of a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement } }`, an embedded Rego check and `weight: 2`
- **THEN** the parse raises the error for a check that cannot read a part, as it does for the same rule without a weight

### Requirement: Selector and check text in merge results
The library SHALL return from a merge, for each pack rule, the text of its selector and of its check in the YAML flow form with the keys in a fixed order, and, for each rule of a profile or of a standalone Rego policy, a text that names the kind of its check. The library SHALL give the same texts for two pack rules with the same selector and check.

#### Scenario: Pack rule with a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement }, type: Requirements Specification }` and `parts: { of: { type: Scenario }, min: 0, max: 3 }`
- **THEN** the selector text is `{ type: Requirements Specification, part: { type: Requirement } }`, and the check text names the check `parts` with its keys `of`, `min` and `max`

#### Scenario: Rule of a standalone Rego policy
- **WHEN** a standalone Rego policy `policies/review.rego` defines the rule `review-open-question`
- **THEN** the check text names a Rego rule of `policies/review.rego`, and the rule has no selector text
