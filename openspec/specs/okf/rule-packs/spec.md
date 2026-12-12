# okf/rule-packs Specification

## Purpose
Let users define OKF validation rules as data in a YAML rule pack, without MoonBit code, and let the library merge rules from several layers so that a more specific layer can only make the rules stricter, unless the policy root allows more. The library does this without I/O, so the CLI, the web UI and the desktop shell can all use the same packs.

```yaml
pack: team-decisions
vocabulary:
  - { key: owner, description: The team that owns the decision }
rules:
  - name: decision-needs-owner
    severity: error
    select: { type: Decision }
    require: { fields: [owner, status] }
  - name: unique-decision-titles
    select: { type: Decision }
    unique: title
tests:
  - fixture: fixtures/missing-owner
    expect:
      - { rule: decision-needs-owner, path: /decisions/0001.md }
```

## Requirements

### Requirement: Rule pack parsing
The library SHALL parse the YAML text of a rule pack into a rule pack value with a pack name, vocabulary keys, rules and test cases. IF the text breaks a rule of the format, THEN the library SHALL raise a typed error that names the broken rule and the line.

#### Scenario: Valid pack
- **WHEN** a caller parses the example pack of this capability
- **THEN** the pack has the name `team-decisions`, one vocabulary key, two rules and one test case

#### Scenario: Unknown key in a rule
- **WHEN** a rule of the pack has the key `requires` instead of `require`
- **THEN** the parse raises an error that names `requires` and its line

### Requirement: Rule names in packs
The library SHALL accept a rule name in a pack only when it is not empty, is in kebab case, and is not the name of another rule in the same pack.

#### Scenario: Duplicate name
- **WHEN** a pack defines two rules with the name `decision-needs-owner`
- **THEN** the parse raises an error that names the rule and the line of the second definition

### Requirement: Rule severity in packs
The library SHALL accept the severities `error`, `warn` and `info` for a pack rule, and SHALL use `warn` when a rule gives no severity.

#### Scenario: Default severity
- **WHEN** a pack rule has no `severity` key
- **THEN** the rule has the severity warning

### Requirement: Rule selectors
The library SHALL select the documents for a pack rule with the keys `type`, `status`, `tag` and `bundle`, and SHALL match each other key as a frontmatter field or a derived field. A document SHALL match a selector only when it matches every key. A rule without a selector SHALL apply to every concept.

#### Scenario: Two keys
- **WHEN** a rule has `select: { type: Decision, status: accepted }`
- **THEN** the rule applies to accepted decisions only

#### Scenario: Pack from before this change
- **WHEN** a caller validates a fixture with a pack that has no `classify` key and no `part` key
- **THEN** the pack selects the same documents and gives the same findings as before this change

### Requirement: One check for each rule
The library SHALL accept exactly one check for each pack rule. IF a rule has no check or more than one check, THEN the parse SHALL raise an error that names the rule.

#### Scenario: Two checks
- **WHEN** a rule has both a `require` key and a `unique` key
- **THEN** the parse raises an error that names the rule

### Requirement: Required fields check
WHEN a pack rule has `require: { fields: [...] }`, the library SHALL report each selected document that has no value or an empty value for a listed field, with one finding for each missing field.

#### Scenario: Missing owner
- **WHEN** a selected decision has `status` but no `owner`
- **THEN** the rule reports one finding for that document that names `owner`

### Requirement: Allowed values check
WHEN a pack rule has `field` and `one-of`, the library SHALL report each selected document whose field has a value that is not in the list. The library SHALL compare the values without letter case.

#### Scenario: Unknown status
- **WHEN** a rule has `field: status` and `one-of: [proposed, accepted]`, and a selected decision has `status: rejected`
- **THEN** the rule reports a finding that names `rejected` and the allowed values

### Requirement: Required links check
WHEN a pack rule has `links: { to: SELECTOR, min: N, max: M }`, the library SHALL count, for each selected document, the distinct documents that match the selector and that the document links to in the graph, and SHALL report each document whose count is less than the minimum or more than the maximum. The minimum SHALL default to 1 and the maximum SHALL default to no limit.

#### Scenario: Accepted decision without an intent
- **WHEN** a rule has `links: { to: { type: Intent } }` and a selected decision links to no intent
- **THEN** the rule reports a finding for that decision

### Requirement: Unique values check
WHEN a pack rule has `unique: FIELD`, the library SHALL report each selected document whose value of the field is also the value of another selected document, and SHALL name the other documents in the finding.

#### Scenario: Two decisions with one title
- **WHEN** two selected decisions have the title `Use YAML`
- **THEN** the rule reports a finding for each of the two decisions

### Requirement: Required sections check
WHEN a pack rule has `section: HEADING`, the library SHALL report each selected document that has no heading with that text.

#### Scenario: Missing consequences section
- **WHEN** a rule has `section: Consequences` and a selected decision has no heading `Consequences`
- **THEN** the rule reports a finding for that decision

### Requirement: Pack as profile
The library SHALL turn a parsed rule pack into a profile with the pack name, the vocabulary keys of the pack and one rule set with the rules of the pack, so that validation runs a pack like any other profile.

#### Scenario: Vocabulary key is known
- **WHEN** a pack defines the vocabulary key `owner` and a caller validates with that pack
- **THEN** validation reports no `frontmatter-unknown-key` finding for `owner`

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

### Requirement: Merge results
The library SHALL return from a merge the active rules with their effective severities, the layer that set each severity, the rule that each rule replaces, and the findings for each refused or disabled rule. The same layers SHALL always give the same result.

#### Scenario: Deterministic merge
- **WHEN** a caller merges the same layers two times
- **THEN** both merges give the same rules in the same order and the same findings

### Requirement: Invalid packs in validation
WHEN validation uses a rule pack that the library cannot parse, the library SHALL report a `rule-pack-invalid` error with the pack path and the line, SHALL use no rule of that pack, and SHALL keep the rules of the other packs and profiles.

#### Scenario: One invalid pack of two
- **WHEN** a caller validates with a valid pack and an invalid pack
- **THEN** the report contains a `rule-pack-invalid` error for the invalid pack and the findings of the valid pack

### Requirement: Rule pack test cases
The library SHALL parse each test case of a pack into a fixture path relative to the pack and a list of expected findings, each with a rule name, a bundle path and an optional line. The library SHALL compare expected and actual findings and SHALL give the missing and the unexpected findings.

#### Scenario: Missing finding
- **WHEN** a test case expects a finding that the fixture does not give
- **THEN** the comparison lists that finding as missing

### Requirement: Document keys of a selector
The library SHALL match the key `status` of a selector with the effective status of a document, which has the status default of its bundle. The library SHALL match the key `bundle` with the label of the bundle of the document, and SHALL match a value without a qualifier also with the name of that bundle. The library SHALL compare the values of the keys of a selector without letter case.

#### Scenario: Status from the default of the bundle
- **WHEN** a rule has `select: { status: stable }`, and a concept has no `status` field in a bundle whose status default is `stable`
- **THEN** the rule applies to that concept

#### Scenario: Bundle without a status default
- **WHEN** a rule has `select: { status: stable }`, and a concept has no `status` field in a bundle that has no status default
- **THEN** the rule does not apply to that concept

#### Scenario: Bundle name without a qualifier
- **WHEN** a rule has `select: { bundle: api }`, and the bundles `design/api` and `ops/api` each have one concept
- **THEN** the rule applies to the two concepts

#### Scenario: Bundle label with a qualifier
- **WHEN** a rule has `select: { bundle: design/api }`, and the bundles `design/api` and `ops/api` each have one concept
- **THEN** the rule applies only to the concept of `design/api`

### Requirement: Document selection by facts
WHERE a fact that a rule counts is about the full resource of a document, is not from the metadata of that document, and has the key and the value of a key of the selector of the rule, the document SHALL also match that key. A fact from the metadata of a document SHALL add no match. IF no classifier and no caller gives a fact about the full resource of a document, THEN the selector SHALL match that document only by its metadata, its effective status and its bundle.

#### Scenario: Fact of a classifier of a profile
- **WHEN** a classifier of a profile gives the fact `tag: reviewed` about the full resource of a concept whose frontmatter does not have that tag, and a rule has `select: { tag: reviewed }`
- **THEN** the rule applies to that concept

#### Scenario: Frontmatter field with the name of a selector key
- **WHEN** a concept of the bundle `ops` has the frontmatter field `bundle: design`, and a rule has `select: { bundle: design }`
- **THEN** the rule does not apply to that concept

#### Scenario: Derived field and a fact of the caller
- **WHEN** a profile derives the field `bundle: design` for a concept of the bundle `ops`, the caller gives the fact `bundle: design` about its full resource with the built-in origin, and a rule has `select: { bundle: design }`
- **THEN** the rule applies to that concept, and it does not apply to that concept in a run without the fact of the caller

#### Scenario: Fact of a lower layer
- **WHEN** a classifier with the origin of the bundle layer of `team-x` gives the fact `tag: reviewed` about the full resource of a concept, and a rule of the configuration without the permit has `select: { tag: reviewed }`
- **THEN** the rule does not apply to that concept

#### Scenario: Packs of this repository
- **WHEN** a caller validates each pack fixture with no classifier that gives a fact about a full resource
- **THEN** each selector selects the documents that it selected before this change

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

### Requirement: Required parts check
WHEN a pack rule has `parts: { of: FACTS, min: N, max: M }`, the library SHALL count, for each target of the rule, the parts inside the target that have every one of the facts among the facts that the rule counts, and SHALL report each target whose count is less than the minimum or more than the maximum. The minimum SHALL default to 1 and the maximum SHALL default to no limit.

#### Scenario: Requirement without a scenario
- **WHEN** a rule has `select: { part: { type: Requirement } }` and `parts: { of: { type: Scenario } }`, and the requirement `Score floor` on line 12 has no scenario
- **THEN** the rule reports one finding for that document on line 12 that names `Score floor`

#### Scenario: Document target
- **WHEN** a rule has `select: { type: Runbook }` and `parts: { of: { type: Step }, max: 9 }`, and a runbook has ten parts of the type `Step`
- **THEN** the rule reports one finding for that runbook

### Requirement: Checks of a rule with a part selector
IF a pack rule has a part selector and a check that cannot read a part, THEN the parse SHALL raise a typed error that names the rule and the check. The check `parts` SHALL read a part and SHALL read a document. The check `extension` SHALL read a part and SHALL read a document.

#### Scenario: Unique check on parts
- **WHEN** a rule has `select: { part: { type: Requirement } }` and `unique: title`
- **THEN** the parse raises an error that names the rule and `unique`

#### Scenario: Extension check on parts
- **WHEN** a rule has `select: { type: Release Note, part: { type: Fix } }` and `extension: team-checks`
- **THEN** the pack parses, and each part of the type `Fix` in a release note is a target of the rule

### Requirement: Trusted facts of a rule
The library SHALL give each rule one set of facts that the rule counts, and SHALL read each fact for the selector and for each check of the rule only from that set. A rule without the permit SHALL count a fact only with an origin that the layer of the rule trusts: the resource itself, built-in code, the layer that defines the rule, and each layer above that layer. The order of the layers SHALL be the policy root, then the bundle layer of a bundle, then the command line.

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

#### Scenario: Fact with two origins
- **WHEN** a classifier rule of the configuration and a classifier rule of the bundle `team-x` each give the type `Scenario` to one list of the requirement `Score floor`
- **THEN** the rule `requirement-needs-scenario` of the configuration counts that list

### Requirement: Other inputs of a rule
The selector and each check of a pack rule SHALL keep the inputs that they read before this change: the document, its bundle with its status default, and the link graph of the bundle. The check `links` SHALL match its key `to` with the metadata, the effective status and the bundle of each destination document, and SHALL read no fact for that key.

#### Scenario: Link to a document whose type changes
- **WHEN** a rule has `links: { to: { type: Intent }, min: 1 }`, and the type of the one linked document changes from `Intent` to `Note` with no change to the source document
- **THEN** the rule reports the source document after the change and not before it

### Requirement: Classifiers of a lower layer and a rule without the permit
IF a rule does not have the permit, THEN the library SHALL give the same selected targets, the same pass or fail result for each target and the same severity for each finding of the rule with and without each classifier of a layer below the layer that defines the rule.

#### Scenario: Two runs of a rule of the configuration
- **WHEN** a caller validates the bundle `team-x` one time with its classifier rule `each-list-is-a-scenario` and one time without it, and the rule `requirement-needs-scenario` of the configuration has no permit
- **THEN** the rule selects the same requirements and reports `Score floor` with the same severity in the two runs

### Requirement: Trusted facts permit of a rule
WHERE a pack rule has `trust-lower-facts: true`, or the policy root names the rule in its list of rules that trust the facts of lower layers, the rule SHALL count each fact of the view, in its selector and in each of its checks. The library SHALL read the key `trust-lower-facts` in a pack of each layer. IF the key has a value that is not `true` or `false`, THEN the parse SHALL raise a typed error that names the rule and the key.

#### Scenario: Permit in a pack of the configuration
- **WHEN** the rule `requirement-needs-scenario` in a pack of the configuration has `trust-lower-facts: true`, and a classifier rule of the bundle `team-x` gives the type `Scenario` to the one list of the requirement `Score floor`
- **THEN** the rule reports no finding for `Score floor`

#### Scenario: Selector and check with the permit
- **WHEN** the rule `requirement-needs-scenario` of the configuration has the permit, and classifier rules of the bundle `team-x` give the type `Requirement` to the section `Notes` and the type `Scenario` to a list in that section
- **THEN** the rule selects the section `Notes` and counts that list, so it reports no finding for `Notes`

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
IF the check `parts` reports a target, and more parts in the target have the facts of the check only with facts that the rule does not count, THEN the finding SHALL name the number of those parts and the origins of those facts. The library SHALL make this note after the check gives its result, and the note SHALL change no result of the rule.

#### Scenario: List that a bundle named
- **WHEN** the rule `requirement-needs-scenario` of the configuration reports the requirement `Score floor`, and a classifier rule of the bundle `team-x` gave the type `Scenario` to one list of that requirement
- **THEN** the finding says that 1 more part has the facts from the bundle `team-x`, and that the rule does not trust them

#### Scenario: Same finding without the classifier rule
- **WHEN** the same rule reports `Score floor`, and the bundle `team-x` has no classifier rule
- **THEN** the finding has the same target and the same severity, and it has no note

### Requirement: Trusted facts in merge results
The library SHALL return from a merge, for each active rule, the layer that defines the rule and whether the rule has the permit for the facts of lower layers.

#### Scenario: Rule with the permit of the policy root
- **WHEN** a caller merges a policy root that has a pack with `requirement-needs-scenario` and that names the rule in its list of rules that trust the facts of lower layers
- **THEN** the merge gives the rule with the policy root as its layer and with the permit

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

### Requirement: Pack vocabulary that a rule counts
WHERE a rule does not have the permit for the facts of lower layers, the library SHALL give its checks the vocabulary of a rule pack or a standalone Rego policy only from the layers that the rule trusts. The library SHALL give each rule the vocabulary, the documents, the derived metadata and the links of each profile of the product that a layer of the plan names, as product code, with the origin `BuiltIn` for its facts.

#### Scenario: Bundle vocabulary and a rule of the policy root
- **WHEN** the configuration gives `frontmatter-unknown-key` the weight 8, `guide.md` of the bundle `team-x` has the key `audience`, and a pack of the bundle layer of `team-x` has only a vocabulary that defines `audience`
- **THEN** the rule reports `audience` on `guide.md`, and `guide.md` has the score 92

#### Scenario: Bundle vocabulary and a rule with the permit
- **WHEN** the same workspace has the policy root that names `frontmatter-unknown-key` in its list of rules that trust the facts of lower layers
- **THEN** the rule reports no finding on `guide.md`, and `guide.md` has the score 100

#### Scenario: Rule of a bundle layer and the vocabulary of its layer
- **WHEN** a pack of the bundle layer of `team-x` has a vocabulary that defines `audience` and a rule that requires the field `audience`, and `guide.md` of `team-x` has no field `audience`
- **THEN** the rule reports the missing field on `guide.md`

#### Scenario: Profile of the product that a bundle names
- **WHEN** the bundle layer of `team-x` has `use: [openspec]`, the configuration does not name `openspec`, a pack rule of the policy root with the weight 8 selects `type: Change` and requires the field `owner`, and `changes/add-status/proposal.md` of `team-x` has no field `owner`
- **THEN** the rule selects that proposal and reports the missing field, and the proposal loses 8 points

### Requirement: Layer steps in merge results
The library SHALL return from a merge, for each rule, each change that the policy root and each more specific layer asked for that rule, in layer order, with its source and its result. The changes SHALL be a severity, a weight, turning the rule off, the overridable mark, the lower-facts permit, and a replacement. The source SHALL be a setting with its file and key, a command-line option, a rule definition, or a default of a built-in policy. The same layers SHALL always give the same steps.

#### Scenario: Refused lower severity
- **WHEN** the policy root sets `decision-needs-owner` to `error` without the overridable mark, and the bundle layer of `design` sets it to `warn`
- **THEN** the merge result gives the rule a step of the policy root with the severity error, applied, and a step of the bundle layer of `design` with the severity warning, refused because the rule is not overridable

#### Scenario: Weight of the policy root
- **WHEN** a pack gives `requirement-scenario-limit` the weight 0.25 and the policy root sets the weight 0.5 in `kb.weight` of `mission-control.toml`
- **THEN** the merge result gives the rule a step of the policy root with the weight 0.5, applied, with the setting `kb.weight` of `mission-control.toml` as its source

#### Scenario: Settings of two configuration files
- **WHEN** `mission-control.toml` sets the severity of `link-broken` to `error`, and `mission-control.yaml` beside it turns off `frontmatter-unknown-key`
- **THEN** the step of the policy root of `link-broken` has the setting `kb.severity` of `mission-control.toml` as its source, and that of `frontmatter-unknown-key` has the setting `kb.disable` of `mission-control.yaml`

#### Scenario: Option of the command line
- **WHEN** `kb validate` runs with `--severity link-broken=error`, and the policy root marks `link-broken` as overridable
- **THEN** the step of the command-line layer of `link-broken` has the severity error, applied, with the option `--severity` as its source

#### Scenario: Rule that no layer changes
- **WHEN** no layer asks a change for `openspec-requirement-no-scenario` of the `openspec` profile, and no rule definition or built-in default gives it a mark
- **THEN** the merge result gives the rule no step with a change

#### Scenario: Overridable mark of a pack and of a built-in set
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the key `overridable: true`, and the built-in rule set `advisory` marks its rule `link-broken` as overridable
- **THEN** the step of the policy root of `requirement-scenario-limit` has the mark with the rule definition of `rules/decisions.yaml` as its source, and that of `link-broken` has the mark with the default of `advisory` as its source

#### Scenario: Change of a rule that is not active
- **WHEN** the policy root turns off `frontmatter-unknown-key` and marks it as overridable, and the bundle layer of `design` turns it off
- **THEN** the step of the bundle layer of `design` of that rule has the change turn off, not applied because the rule is not active

### Requirement: Replacement steps in merge results
The library SHALL give a replacement in the merge result of the rule that asks for it, and of the named rule when the plan has a different rule with that name, with the layer of the request and its result. IF the merge refuses a replacement for a permit, THEN the step SHALL give the reason: the rule is not overridable, or it is a rule of the merge itself. IF the named rule is absent, is itself, is later in the merge order or is not active, THEN the step SHALL say that it is not applied and why.

#### Scenario: Refused replacement
- **WHEN** the policy root does not mark `openspec-requirement-no-shall` as overridable, and a pack of the bundle layer of `design` defines `design-requirement-wording` with `replaces: openspec-requirement-no-shall`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, refused because the rule is not overridable

#### Scenario: Applied replacement
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a pack of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, applied

#### Scenario: Replacement of a rule of the same layer
- **WHEN** the first pack of the bundle `design` defines `decision-needs-date`, and the second pack defines `decision-needs-iso-date` with `replaces: decision-needs-date`
- **THEN** the merge result gives each of the two rules a step of the bundle layer of `design` with the replacement, applied

#### Scenario: Target that does not exist
- **WHEN** a pack of the bundle layer of `design` defines `design-check` with `replaces: no-such-rule`
- **THEN** the merge result gives `design-check` a step with the replacement, not applied because no rule has that name, and gives no step to a rule `no-such-rule`

#### Scenario: Target that is later in the merge order
- **WHEN** the first pack of the bundle `design` defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the second pack defines `decision-needs-date`
- **THEN** the merge result gives each of the two rules a step with the replacement, not applied because the named rule is later in the merge order

#### Scenario: Target that is not active
- **WHEN** the policy root turns off `frontmatter-unknown-key`, and a pack of the bundle layer of `design` defines `design-keys` with `replaces: frontmatter-unknown-key`
- **THEN** the merge result gives each of the two rules a step with the replacement, not applied because the named rule is not active

#### Scenario: Rule that names itself
- **WHEN** a pack of the bundle layer of `design` defines `self-check` with `replaces: self-check`
- **THEN** `self-check` stays active, and the merge result gives it one step of the bundle layer of `design` with one replacement of `self-check`, not applied because the rule names itself

### Requirement: Weight of a rule of the merge
IF a layer asks a weight for a rule of the merge itself, THEN the library SHALL refuse that change with the reason that a rule of the merge takes no points, and the rule SHALL keep the weight zero.

#### Scenario: Weight for a failed classifier
- **WHEN** `kb.weight` of `mission-control.toml` gives `rego-classifier-failed` the weight 5
- **THEN** the merge result gives `rego-classifier-failed` the effective weight 0 and a step of the policy root with the weight 5, refused because a rule of the merge takes no points

### Requirement: Merge problems in merge results
WHEN the merge refuses a rule definition because a rule with that name is already defined, or a layer asks a change for a name that no rule has, the library SHALL return a typed merge problem with the rule name, the source and the kind of the problem, in addition to its issue.

#### Scenario: Duplicate definition
- **WHEN** `rules/team-design.yaml` of the bundle layer of `design` defines `decision-needs-owner`, which `rules/decisions.yaml` of the policy root defines
- **THEN** the merge result has one planned rule `decision-needs-owner` from `rules/decisions.yaml`, and a merge problem of the kind duplicate definition that names the rule and `rules/team-design.yaml`

#### Scenario: Setting for an unknown rule
- **WHEN** the bundle layer of `design` sets the severity of `no-such-rule`
- **THEN** the merge result has a merge problem of the kind unknown rule that names `no-such-rule` and the settings of the bundle layer of `design`

### Requirement: Counted facts in merge results
The library SHALL return from a merge, for each planned rule, the kind of facts that it counts: the facts that the layer of the rule trusts, each fact for a rule with the permit, the `classifier-problem` facts of each origin that is not the resource for `rego-classifier-failed`, or the decisions of the merge for each other rule of the merge itself.

#### Scenario: Rule with the permit of a pack
- **WHEN** a pack of the policy root gives `requirement-needs-scenario` the key `trust-lower-facts: true`
- **THEN** the merge result says that the rule counts each fact

#### Scenario: Rule of the merge
- **WHEN** a caller merges any policy root
- **THEN** the merge result says that `rego-classifier-failed` counts the `classifier-problem` facts of each origin that is not the resource, and that `rule-disabled` counts the decisions of the merge

### Requirement: Selector and check text in merge results
The library SHALL return from a merge, for each pack rule, the text of its selector and of its check in the YAML flow form with the keys in a fixed order, and, for each rule of a profile or of a standalone Rego policy, a text that names the kind of its check. The library SHALL give the same texts for two pack rules with the same selector and check.

#### Scenario: Pack rule with a part selector
- **WHEN** a pack rule has `select: { part: { type: Requirement }, type: Requirements Specification }` and `parts: { of: { type: Scenario }, min: 0, max: 3 }`
- **THEN** the selector text is `{ type: Requirements Specification, part: { type: Requirement } }`, and the check text names the check `parts` with its keys `of`, `min` and `max`

#### Scenario: Rule of a standalone Rego policy
- **WHEN** a standalone Rego policy `policies/review.rego` defines the rule `review-open-question`
- **THEN** the check text names a Rego rule of `policies/review.rego`, and the rule has no selector text

### Requirement: Extensions that a rule plan uses
The library SHALL take, for a merge, a source of extensions from the caller, and SHALL record in the rule plan each extension that the plan uses, with the answer of the source for its name. The library SHALL give the recorded extensions in the order of their names.

#### Scenario: One extension that is loaded and one that is not
- **WHEN** a caller merges a rule plan that uses `team-notes` and `team-score`, with a source in which `team-notes` is loaded and `team-score` is unavailable because the program has no host
- **THEN** the rule plan records `team-notes` as loaded and `team-score` as unavailable with that reason, in this order

#### Scenario: Source without extensions
- **WHEN** a caller merges a rule plan with no source of extensions, and no rule source names an extension
- **THEN** the rule plan records no extension, and the plan is equal to the plan of the same merge before this capability had extensions

### Requirement: Call ports of a rule plan
The library SHALL ask the source for one call port for each pair of an extension and a rule layer that uses that extension in a rule plan. The library SHALL use a call port only for the calls of its rule layer in its rule plan.

#### Scenario: Policy root and a bundle use one extension
- **WHEN** a rule pack of the policy root and a rule pack of the bundle `design` each name `team-facts`, the guest counts its calls in its memory, and the library makes three calls for the pack of the bundle and then one call for the pack of the policy root
- **THEN** the guest of the call for the policy root counts one call

#### Scenario: Two rule plans
- **WHEN** a caller merges two rule plans that each use `team-facts` in the policy root, with one source
- **THEN** the library asks the source two times, and the calls of the second plan do not go through the call port of the first plan

#### Scenario: Extension that no rule layer uses
- **WHEN** the source has the declaration of `team-score`, and no rule layer of the plan uses it
- **THEN** the library asks the source no question about `team-score`

### Requirement: Scope of the extension calls of a rule plan
The library SHALL take, for a merge, an optional scope, which is a list of bundles. WHERE a rule plan has a scope, the library SHALL call an extension only for a document of a bundle of the scope. WHERE a rule plan has no scope, the library SHALL call an extension for each document that its rule or its classifier rule applies to.

#### Scenario: Knowledge of five bundles
- **WHEN** a caller validates a knowledge of five bundles one time for each bundle, each time with a rule plan whose scope is that bundle, and a rule of the policy root names an extension and selects one document of the bundle `ops`
- **THEN** the library calls the extension one time for that document, in the validation of the rule plan of `ops`

#### Scenario: Plan without a scope
- **WHEN** a caller validates a knowledge of two bundles with one rule plan without a scope, and a rule of the policy root names an extension and selects one document of each bundle
- **THEN** the library calls the extension two times

### Requirement: Extension of a rule plan that is unavailable
IF a rule plan uses an extension that is unavailable or that no declaration names, THEN the library SHALL report one `extension-unavailable` finding with the severity error on the configuration, which names the extension and the reason, SHALL use no result of that extension, and SHALL keep each other rule, classifier and structure provider of the plan. The library SHALL treat `extension-unavailable` as a rule of the merge itself.

#### Scenario: Program without a host
- **WHEN** a rule plan uses `team-notes`, and `team-notes` is unavailable because the program has no host
- **THEN** validation reports one `extension-unavailable` error finding that names `team-notes` and says that the program has no host, and reports each finding of each other rule

#### Scenario: Extension without a declaration
- **WHEN** a rule plan uses `team-links`, and no declaration names `team-links`
- **THEN** validation reports one `extension-unavailable` error finding that names `team-links` and says that no declaration names it

#### Scenario: One finding for many documents
- **WHEN** a rule plan uses an unavailable extension for 200 documents
- **THEN** validation reports one `extension-unavailable` finding for that extension, and not one for each document

### Requirement: Extension that the host stopped
WHEN a call of an extension ends with the stop cause, the library SHALL use no result of that call and SHALL report no finding for it. WHEN the rules of a rule plan ran, the library SHALL report one `extension-stopped` finding with the severity error on the configuration for each stopped call port of the plan, which names the extension, the rule layer and the reason. The library SHALL treat `extension-stopped` as a rule of the merge itself.

#### Scenario: Stop after four failed calls
- **WHEN** a rule of the policy root names `team-checks` and selects 500 documents, and the call reaches the instruction limit for each of the first four documents
- **THEN** the report has the finding of each of the four failed calls and one `extension-stopped` finding that names `team-checks`, the policy root and the failed calls, and it has no finding for a call of the other 496 documents

#### Scenario: Stop for the total time
- **WHEN** a call port reaches the limit for its total time after 60 documents of 200
- **THEN** the report has one `extension-stopped` finding that names the extension and the total time, and the findings that the extension gave for the first 60 documents

#### Scenario: Port that is not stopped
- **WHEN** three calls of a call port end with a limit and each other call gives a reply
- **THEN** the report has no `extension-stopped` finding

### Requirement: Line of a finding on a part
A finding of a rule with a part selector SHALL have the line where its part starts WHEN the part has a range of text, or a line of that part WHEN an extension check gives that line. A finding of such a rule SHALL have no line WHEN its part has a selector in a named scheme.

#### Scenario: Line where a requirement starts
- **WHEN** a rule with the check `parts` reports the requirement `Score floor`, whose part starts on line 12 and ends on line 20
- **THEN** the finding has the line 12

#### Scenario: Line that an extension check gives
- **WHEN** an extension check gives a finding object with `"part": "0.0"` and `"line": 8`, and the part `0.0` has the lines 6 to 9
- **THEN** the finding has the part `0.0` and the line 8

#### Scenario: Line outside the part
- **WHEN** an extension check gives a finding object with `"part": "0.0"` and `"line": 12`, and the part `0.0` has the lines 6 to 9
- **THEN** the rule reports no finding of that reply

### Requirement: Extensions in a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL run the rules and the classifier rules of the pack on the fixture with the source of extensions that the caller gives, with the rules at their default severities and weights. The library SHALL give the comparison of the test case the findings of each rule of the pack, also the findings of its extension checks.

#### Scenario: Extension check that gives the expected finding
- **WHEN** the pack `rules/notes.yaml` has the rule `release-note-fix-has-ticket` with `extension: team-checks`, a test case expects one finding of that rule on `/releases/1.4.md`, and the source gives a call port of `team-checks` that gives that finding
- **THEN** the comparison has no missing and no unexpected finding, and the test case passes

#### Scenario: Pack that names no extension
- **WHEN** a caller runs a test case of a pack that names no extension, with a source of extensions and without one
- **THEN** the two runs give equal outcomes, and the library asks the source no question

### Requirement: Call ports of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL ask the source for new call ports for that test case, one for each extension that the admitted pack names. The library SHALL use no call port of a test case for a different test case.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-checks` gives in each reply one finding whose message is the number of its earlier requests, and a pack has two test cases, each with one release note
- **THEN** the finding of each test case has the message `0`, in each order of the two test cases

#### Scenario: Source that counts its questions
- **WHEN** a pack names `team-facts` and `team-checks`, and a caller runs its two test cases with a source that counts its questions
- **THEN** the source gets four questions, two for each test case

### Requirement: Order of the calls of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL make the calls of the extension classifiers and of the extension checks in the order of a validation with a rule plan of the capabilities `okf/extension-classifiers` and `okf/extension-checks`. WHEN a caller runs the same test case two times with equal fixtures, the library SHALL make equal requests in the same order.

#### Scenario: Two runs
- **WHEN** a caller runs a test case with the release notes `1.3`, `1.4` and `1.5` two times, with a test double that records each request
- **THEN** the two records are equal, and the requests of each record have the order of the paths of the release notes

### Requirement: Rego classifier limits of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension with host limits of Rego classifiers, the library SHALL apply those limits to each Rego classifier of the pack in that test case.

#### Scenario: Limit of steps of a classifier
- **WHEN** a pack names `team-checks` and has a Rego classifier that needs 5000 steps, and a caller runs its test case with a limit of 1000 steps for each classifier
- **THEN** the test case has a fault whose message names the classifier and the limit of steps, and it does not pass

### Requirement: Extension fault in a rule pack test case
IF an extension that a rule pack test case uses is unavailable or has no declaration, a call of an extension fails or gives a reply that is not valid, a classifier of the pack fails, the host stops a call port, or the rule plan refuses the pack, THEN the library SHALL give the test case one fault for each cause, with a message that names the cause, and SHALL NOT give it the result passed.

#### Scenario: Program without a host
- **WHEN** a test case of `rules/notes.yaml` expects no finding, and `team-checks` is unavailable because the program has no host
- **THEN** the test case has one fault with the message ``the extension `team-checks` is unavailable: the program has no extension host``, and it does not pass

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture reaches the instruction limit
- **THEN** the test case has one fault whose message names `/releases/1.5.md`, `team-checks` and the instruction limit, and it does not pass

#### Scenario: Pack that the rule plan refuses
- **WHEN** a pack has 65 rules with an extension check, and a test case of the pack expects no finding
- **THEN** the test case has one fault with the message of `rule-pack-invalid` that names the limit of 64 extension checks, the source gets no question, and the test case does not pass

#### Scenario: Fault and a missing finding
- **WHEN** `team-checks` is unavailable, and the test case expects one finding of `release-note-fix-has-ticket`
- **THEN** the outcome has the fault and lists that finding as missing

### Requirement: Number of the faults of a rule pack test case
WHERE a rule pack test case has more than 8 faults, the library SHALL give the first 8 faults in the order of the findings of the run and the number of the other faults.

#### Scenario: Guest error for twenty documents
- **WHEN** the guest of `team-checks` reports an error for each of the 20 release notes of a fixture
- **THEN** the test case has the faults of the first 8 release notes in the order of their paths and the number 12 of the other faults
