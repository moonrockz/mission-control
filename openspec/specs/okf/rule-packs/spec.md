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
The library SHALL select the documents for a pack rule with the keys `type`, `status`, `tag` and `bundle`, and SHALL match each other key as a frontmatter field. A document SHALL match a selector only when it matches every key. A rule without a selector SHALL apply to every concept.

#### Scenario: Two keys
- **WHEN** a rule has `select: { type: Decision, status: accepted }`
- **THEN** the rule applies to accepted decisions only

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
WHEN a pack rule has `replaces: RULE`, the library SHALL turn off the named rule in the layers below the pack and SHALL run the new rule in its place. IF no rule in a layer below has that name, THEN the library SHALL report a `rule-pack-invalid` finding that names both rules.

#### Scenario: Replace an inherited rule
- **WHEN** a bundle pack defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** only `design-decision-needs-owner` runs for that bundle

### Requirement: Rule layers
The library SHALL merge rule layers in order from the policy root to the most specific layer. A more specific layer SHALL be able to add a rule, raise a severity and replace a rule. A more specific layer SHALL be able to lower a severity or turn off a rule only when the policy root marks the rule as overridable.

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
