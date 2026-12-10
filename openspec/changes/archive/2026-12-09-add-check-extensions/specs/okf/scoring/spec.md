# Spec Delta

## MODIFIED Requirements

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
