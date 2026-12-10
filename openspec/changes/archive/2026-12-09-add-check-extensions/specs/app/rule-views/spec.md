# Spec Delta

## MODIFIED Requirements

### Requirement: Findings now of a rule
The server SHALL give for each rule the number of its findings in the scope now and the first 50 of them, ordered by path, line and message, each with its subject, its optional line, its scope of evaluation, its severity, its message and its points. The server SHALL group findings by the policy that defines the rule and the name of the rule. The findings of the policy root SHALL be those of each bundle of the workspace tree and of each document in no bundle.

#### Scenario: Findings of a weighted rule
- **WHEN** `requirement-scenario-limit` has the weight 0.5 and reports four requirements in `openspec/specs/okf/rule-packs/spec.md`
- **THEN** the reply gives the rule the number 4 and four findings, each with a document subject with that path, the line of its requirement and 0.5 points

#### Scenario: More findings than the limit
- **WHEN** `openspec-requirement-not-ears` reports 120 findings in the workspace
- **THEN** the reply gives the rule the number 120 and the first 50 findings in the order of path, line and message

#### Scenario: Rule without a weight
- **WHEN** `link-broken` has no weight and reports one finding
- **THEN** the finding has 0 points and the severity error

#### Scenario: Finding without a document
- **WHEN** the rule `review-open-question` of `policies/review.rego` reaches its step limit
- **THEN** the finding of that rule has a policy file subject with `policies/review.rego`, no line and 0 points

#### Scenario: Pack error on a line
- **WHEN** `rules/team-design.yaml` has a parse error on line 3
- **THEN** the finding of `rule-pack-invalid` has a policy file subject with `rules/team-design.yaml` and the line 3

#### Scenario: Finding of a bundle in the policy root
- **WHEN** the bundle layer of `design` raises the weight of `requirement-scenario-limit` to 2, and the rule reports one requirement in the bundle `design`
- **THEN** in the reply of the policy root, that finding has the bundle `design` as its scope of evaluation and 2 points

#### Scenario: Points of a finding of an extension check
- **WHEN** `release-note-fix-has-ticket` has the weight 8, and its extension check reports one finding with 2 points and one finding with no points
- **THEN** the reply gives the first finding 2 points and the second finding 8 points, which are the points of these findings in the scorecard of the document
