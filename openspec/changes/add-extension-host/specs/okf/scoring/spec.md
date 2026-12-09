# Spec Delta

## ADDED Requirements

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
