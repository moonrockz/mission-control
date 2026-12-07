# Spec Delta

## MODIFIED Requirements

### Requirement: Rule selectors
The library SHALL select the documents for a pack rule by the facts about each document, with the keys `type`, `status`, `tag` and `bundle`, and SHALL match each other key as a frontmatter field or a derived field. A document SHALL match a selector only when it matches every key. A rule without a selector SHALL apply to every concept.

#### Scenario: Two keys
- **WHEN** a rule has `select: { type: Decision, status: accepted }`
- **THEN** the rule applies to accepted decisions only

#### Scenario: Pack from before this change
- **WHEN** a caller validates a fixture with a pack that has no `classify` key and no `part` key
- **THEN** the pack selects the same documents and gives the same findings as before this change

## ADDED Requirements

### Requirement: Part selectors of a rule
WHERE the selector of a pack rule has the key `part` with a mapping of facts, the library SHALL select, in each document that matches the other keys of the selector, each part that has every one of those facts among the facts that the rule trusts. Each finding of the rule SHALL have the path of the document and the line where the part starts.

#### Scenario: Requirements of spec deltas
- **WHEN** a rule has `select: { type: Spec Delta, part: { type: Requirement } }` and a spec delta has two parts of the type `Requirement`
- **THEN** the rule has two targets in that document, one for each requirement

#### Scenario: Part key with a text value
- **WHEN** a rule has `select: { part: intro }`
- **THEN** the library matches `part` as a frontmatter field, as it did before this change

### Requirement: Required parts check
WHEN a pack rule has `parts: { of: FACTS, min: N, max: M }`, the library SHALL count, for each target of the rule, the parts inside the target that have every one of the facts among the facts that the rule trusts, and SHALL report each target whose count is less than the minimum or more than the maximum. The minimum SHALL default to 1 and the maximum SHALL default to no limit.

#### Scenario: Requirement without a scenario
- **WHEN** a rule has `select: { part: { type: Requirement } }` and `parts: { of: { type: Scenario } }`, and the requirement `Score floor` on line 12 has no scenario
- **THEN** the rule reports one finding for that document on line 12 that names `Score floor`

#### Scenario: Document target
- **WHEN** a rule has `select: { type: Runbook }` and `parts: { of: { type: Step }, max: 9 }`, and a runbook has ten parts of the type `Step`
- **THEN** the rule reports one finding for that runbook

### Requirement: Checks of a rule with a part selector
IF a pack rule has a part selector and a check that cannot read a part, THEN the parse SHALL raise a typed error that names the rule and the check. The check `parts` SHALL read a part and SHALL read a document.

#### Scenario: Unique check on parts
- **WHEN** a rule has `select: { part: { type: Requirement } }` and `unique: title`
- **THEN** the parse raises an error that names the rule and `unique`

### Requirement: Trusted facts of a rule
The library SHALL count a fact for the selector and for the check of a rule only when the rule trusts the fact. A rule SHALL trust a fact of the resource itself, a fact of built-in code, a fact of the layer that defines the rule, and a fact of each layer above that layer. The order of the layers SHALL be the policy root, then the bundle layer of a bundle, then the command line.

#### Scenario: Classifier of a bundle and a rule of the configuration
- **WHEN** a pack of the configuration has the rule `requirement-needs-scenario` with `select: { part: { type: Requirement } }` and `parts: { of: { type: Scenario } }`, a classifier rule of the bundle `team-x` gives the type `Scenario` to each list in a requirement, and the requirement `Score floor` of `team-x` has a list and no scenario
- **THEN** the rule reports one finding for `Score floor`

#### Scenario: Rule of the same bundle
- **WHEN** a pack of the bundle `team-x` has a classifier rule that gives the type `Step` to a section, and a rule with `parts: { of: { type: Step } }`
- **THEN** the rule counts each section that the classifier rule named

#### Scenario: Rule of a bundle and a fact of the configuration
- **WHEN** a classifier rule of the configuration gives the type `Step` to a section, and a pack of the bundle `team-x` has a rule with `parts: { of: { type: Step } }`
- **THEN** the rule of the bundle counts that section

#### Scenario: Rule on the command line
- **WHEN** a user gives a pack with the rule `runbook-needs-step` on the command line, and a classifier rule of the bundle `team-x` gives the type `Step` to a section
- **THEN** the rule counts that section

#### Scenario: Type of a document from its frontmatter
- **WHEN** a pack of the configuration, a pack of a bundle and a pack on the command line each have a rule with `select: { type: Decision }`
- **THEN** each of the three rules selects each document whose frontmatter has `type: Decision`

### Requirement: Trusted facts permit of a rule
WHERE a pack rule has `trust-lower-facts: true`, or the policy root names the rule in its list of rules that trust the facts of lower layers, the rule SHALL also trust each fact of each layer below the layer that defines the rule. The library SHALL read the key `trust-lower-facts` in a pack of each layer. IF the key has a value that is not `true` or `false`, THEN the parse SHALL raise a typed error that names the rule and the key.

#### Scenario: Permit in a pack of the configuration
- **WHEN** the rule `requirement-needs-scenario` in a pack of the configuration has `trust-lower-facts: true`, and a classifier rule of the bundle `team-x` gives the type `Scenario` to the one list of the requirement `Score floor`
- **THEN** the rule reports no finding for `Score floor`

#### Scenario: Permit by the name of the rule
- **WHEN** the policy root names `requirement-needs-scenario` in its list of rules that trust the facts of lower layers, and the pack of the rule does not have the key
- **THEN** the rule counts the facts of the bundle `team-x`

#### Scenario: Permit of a bundle opens only its own rule
- **WHEN** a pack of the bundle `team-x` has a rule with `trust-lower-facts: true`, and the rule `requirement-needs-scenario` of the configuration has no permit
- **THEN** the rule of the bundle also counts the facts of the command line, and the rule of the configuration does not count the facts of `team-x`

#### Scenario: Value that is not a truth value
- **WHEN** a pack rule has `trust-lower-facts: sometimes`
- **THEN** the parse raises an error that names the rule and `trust-lower-facts`

### Requirement: Trusted facts note in a finding
IF the check `parts` reports a target, and more parts in the target have the facts of the check only with facts that the rule does not trust, THEN the finding SHALL name the number of those parts and the origins of those facts.

#### Scenario: List that a bundle named
- **WHEN** the rule `requirement-needs-scenario` of the configuration reports the requirement `Score floor`, and a classifier rule of the bundle `team-x` gave the type `Scenario` to one list of that requirement
- **THEN** the finding says that 1 more part has the facts from the bundle `team-x`, and that the rule does not trust them

### Requirement: Trusted facts in merge results
The library SHALL return from a merge, for each active rule, the layer that defines the rule and whether the rule has the permit for the facts of lower layers.

#### Scenario: Rule with the permit of the policy root
- **WHEN** a caller merges a policy root that has a pack with `requirement-needs-scenario` and that names the rule in its list of rules that trust the facts of lower layers
- **THEN** the merge gives the rule with the policy root as its layer and with the permit
