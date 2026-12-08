# Spec Delta

## ADDED Requirements

### Requirement: Rule plan commands
The contracts SHALL give one typed definition of the command `read_rule_plan`, of its request with a workspace and a scope, and of its reply with the scope, the policies of the workspace, the rules of the plan with their steps and findings, the gate policy and the problems. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Rule plan reply round-trip
- **WHEN** the server encodes a reply with three policies, a rule with a refused replacement, a rule with two findings and a problem, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Request for each scope
- **WHEN** a caller encodes a request with the scope of the policy root and a request with the scope of the bundle `design`
- **THEN** the scopes are `"PolicyRoot"` and `{"Bundle":{"root":"design"}}`, and each request decodes to the value that the caller encoded

### Requirement: Rule plan values on the wire
The contracts SHALL write each weight and each points value of a rule plan reply as a JSON string in plain notation, with the limits of the scorecard values. IF a reply has a weight or a points value out of those limits, a severity, a state, a layer, a policy kind or a step that is not known, or a negative number of findings, THEN the decode SHALL fail with a validation error.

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
