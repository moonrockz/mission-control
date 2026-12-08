# Spec Delta

## ADDED Requirements

### Requirement: Rule plan commands
The contracts SHALL give one typed definition of the command `read_rule_plan`, of its request with a workspace and a scope, and of its reply with the scope, the bundles of the workspace tree, the policies of the workspace, the rules of the plan with their steps and findings, the gate policy, the problems and whether the reply is complete. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Rule plan reply round-trip
- **WHEN** the server encodes a reply with three policies, a rule with a refused replacement, a rule with two findings, a problem and an incomplete result, and the UI decodes it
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

### Requirement: Rule plan references on the wire
IF a rule of a rule plan reply names a policy key that is not the key of a policy of the reply, or two policies of the reply have the same key, THEN the decode SHALL fail with a validation error. IF the number of findings of a rule in a complete reply is not the smaller of its finding count and 50, or is larger than that number in an incomplete reply, THEN the decode SHALL fail with a validation error.

#### Scenario: Policy key that is not in the reply
- **WHEN** a caller decodes a reply with one policy whose key is `root:rules/decisions.yaml`, and a rule whose policy key is `root:rules/other.yaml`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Finding counts
- **WHEN** a caller decodes complete replies with a rule whose finding count is 0, 50 and 51, with 0, 50 and 50 findings
- **THEN** each reply decodes

#### Scenario: Finding count lower than the findings
- **WHEN** a caller decodes a complete reply with a rule whose finding count is 0 and which has one finding
- **THEN** JSON decoding fails with a validation error

#### Scenario: Findings that are missing
- **WHEN** a caller decodes a complete reply with a rule whose finding count is 51 and which has 49 findings
- **THEN** JSON decoding fails with a validation error

### Requirement: Rule finding subjects on the wire
The contracts SHALL write the subject of a rule finding as a document with its path relative to the workspace, a policy file with its path, a configuration file with its path, or a different subject with a label, and SHALL write the line of a finding as an optional field for each kind of subject.

#### Scenario: Subjects and lines round-trip
- **WHEN** the server encodes a finding of a document with no line, a finding of the pack `rules/team-design.yaml` on line 3 and a finding of `mission-control.toml`, and the UI decodes them
- **THEN** the decoded findings are equal to the values that the server had, and only the finding of the pack has a line
