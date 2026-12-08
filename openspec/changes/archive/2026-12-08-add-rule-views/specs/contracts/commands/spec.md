# Spec Delta

## ADDED Requirements

### Requirement: Rule plan commands
The contracts SHALL give one typed definition of the command `read_rule_plan`, of its request with a workspace and a scope, and of its reply: the plan with the scope, the bundles, the policies, the rules with their steps and findings, the gate policy, the problems and whether the reply is complete, or a result that says that the plan is larger than the reply limit. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Rule plan reply round-trip
- **WHEN** the server encodes a reply with three policies, a rule with a refused replacement, a rule with two findings, a problem and an incomplete result, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Suite that ran in part
- **WHEN** the server encodes a policy whose tests have one passed test and one test that did not run because of the limit, and the UI decodes it
- **THEN** the decoded tests have 1 passed test and 1 test that did not run with the reason of the limit

#### Scenario: Policy that is too large on the wire
- **WHEN** the server encodes `rules/huge.yaml` in the state too large with the size 262145 and the limit 262144, and the UI decodes it
- **THEN** the decoded policy has the path, the size and the limit, and has no check, no tests and no digest

#### Scenario: Policy that is unreadable on the wire
- **WHEN** the server encodes `rules/missing.yaml` in the state unreadable with a reason, and the UI decodes it
- **THEN** the decoded policy has the path and the reason, and has no check, no tests and no digest

#### Scenario: Plan that is too large on the wire
- **WHEN** the server encodes the result that the plan is too large, with the limit 8388608, the size 9300000, 40 policies and 40 rules, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Request for each scope
- **WHEN** a caller encodes a request with the scope of the policy root and a request with the scope of the bundle with the source ID `urn:mc:src:design-3f9a12c0`
- **THEN** the scopes are `"PolicyRoot"` and `{"Bundle":{"source":"urn:mc:src:design-3f9a12c0"}}`, and each request decodes to the value that the caller encoded

### Requirement: Rule plan values on the wire
The contracts SHALL write each weight and each points value of a rule plan reply as a JSON string in plain notation, with the limits of the scorecard values. IF a reply has a weight or a points value out of those limits, a severity, a state, a layer, a policy kind, a subject or a step that is not known, or a negative number of findings, THEN the decode SHALL fail with a validation error.

#### Scenario: Weight as text
- **WHEN** the server encodes a rule with the default weight 0.25 and the effective weight 0.5
- **THEN** the JSON of the rule has `"default_weight":"0.25"` and `"weight":"0.5"`

#### Scenario: Weight out of range refused on decode
- **WHEN** a caller decodes a rule with the weight text `120`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Step that is not known
- **WHEN** a caller decodes a step with the change `Rename`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Refused change on the wire
- **WHEN** the server encodes a step of the bundle layer of `design` with a refused lower severity of a rule that is not overridable
- **THEN** the JSON of the step names the layer as `{"BundleLayer":{"label":"design"}}` and the result as `{"Refused":"NotOverridable"}`

#### Scenario: Rule that names itself on the wire
- **WHEN** the server encodes the step of `self-check` with its replacement of itself, and the UI decodes it
- **THEN** the JSON of the result is `{"NotApplied":"TargetIsSelf"}`, and the decoded step is equal to the step that the server had

### Requirement: Rule plan references on the wire
IF a rule names a policy key that is not in the reply, two policies have the same key, or a policy names a bundle that is not in the bundles of the reply, THEN the decode SHALL fail with a validation error. IF the number of findings of a rule is not the smaller of its finding count and 50 in a reply that omits no findings, or is larger than that number in a reply that omits findings, THEN the decode SHALL fail with a validation error.

#### Scenario: Policy key that is not in the reply
- **WHEN** a caller decodes a reply with one policy whose key is `root:rules/decisions.yaml`, and a rule whose policy key is `root:rules/other.yaml`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Finding counts
- **WHEN** a caller decodes replies that omit no findings, one of them with omitted tests, with a rule whose finding count is 0, 50 and 51, with 0, 50 and 50 findings
- **THEN** each reply decodes

#### Scenario: Finding count lower than the findings
- **WHEN** a caller decodes a reply that omits no findings, with a rule whose finding count is 0 and which has one finding
- **THEN** JSON decoding fails with a validation error

#### Scenario: Findings that are missing
- **WHEN** a caller decodes a reply that omits tests and no findings, with a rule whose finding count is 51 and which has 49 findings
- **THEN** JSON decoding fails with a validation error

#### Scenario: Findings that the size limit omits
- **WHEN** a caller decodes a reply that omits findings, with a rule whose finding count is 51 and which has 49 findings
- **THEN** the reply decodes

#### Scenario: Bundle of a policy that is not in the reply
- **WHEN** a caller decodes a reply whose policy `okf-v0.2` names the bundle `urn:mc:src:old-00000001` in its plans, and the bundles of the reply do not have that ID
- **THEN** JSON decoding fails with a validation error

### Requirement: Rule finding subjects on the wire
The contracts SHALL write the subject of a rule finding as a document with its path relative to the workspace, a policy file with its path, a configuration file with its path, or a different subject with a label, and SHALL write the line of a finding as an optional field for each kind of subject.

#### Scenario: Subjects and lines round-trip
- **WHEN** the server encodes a finding of a document with no line, a finding of the pack `rules/team-design.yaml` on line 3 and a finding of `mission-control.toml`, and the UI decodes them
- **THEN** the decoded findings are equal to the values that the server had, and only the finding of the pack has a line
