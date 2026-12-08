# Spec Delta

## MODIFIED Requirements

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable`, `trust_lower_facts` and `weight`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key

#### Scenario: Weight of a rule
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the value `0.5`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.5

### Requirement: Bundle rules
WHEN the frontmatter of the root `index.md` of a bundle has the key `x-mission-control`, the command SHALL read its `use`, `severity`, `disable` and `weight` keys as the bundle layer for that bundle only. The command SHALL resolve a rule pack path in the bundle layer from the bundle root. IF the real path of a rule pack or a policy file that the bundle layer names is outside the bundle root, THEN the command SHALL NOT read the file and SHALL report a finding that names the path.

#### Scenario: Pack in the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [.rules/decisions.yaml] }`
- **THEN** the command runs the rules of that pack for the bundle `design` and not for other bundles

#### Scenario: Pack outside the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [../shared/rules.yaml] }`, or names a symbolic link to a file outside the bundle root
- **THEN** the command reads no content of that file and reports a finding that names the path

#### Scenario: Weight in the bundle
- **WHEN** the configuration gives `decision-needs-owner` the weight 8, and the root `index.md` of the bundle `design` has `x-mission-control: { weight: { decision-needs-owner: 12 } }`
- **THEN** the weight of `decision-needs-owner` is 12 for the bundle `design` and 8 for each other bundle

### Requirement: Stricter-only layers
WHEN the bundle layer or the command-line layer adds a rule or raises a severity, the command SHALL apply the change. WHEN such a layer lowers a severity or turns off a rule that the policy root does not mark as overridable, or replaces a rule that the policy root does not mark as overridable and that the same layer does not define, the command SHALL refuse the change, SHALL keep the rule as the policy root sets it, and SHALL report a `rule-override-refused` finding.

#### Scenario: Raise a severity in a bundle
- **WHEN** a bundle layer sets `concept-missing-title` to `error` and the policy root sets it to `warn`
- **THEN** the effective severity for that bundle is `error`

#### Scenario: Refused disable
- **WHEN** the policy root defines `decision-needs-owner` without `overridable: true` and a bundle layer disables it
- **THEN** the rule still runs for that bundle and the report contains a `rule-override-refused` finding that names the bundle and the rule

#### Scenario: Refused replacement
- **WHEN** the policy root defines `decision-needs-owner` without `overridable: true`, and a pack of a bundle layer defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the two rules run for that bundle and the report contains a `rule-override-refused` finding that names the bundle and the two rules

#### Scenario: Replacement of a rule of the same layer
- **WHEN** the bundle layer of the bundle `design` names two packs, the first pack defines `decision-needs-date`, the second pack defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the policy root does not mark `decision-needs-date` as overridable
- **THEN** only `decision-needs-iso-date` runs for that bundle, and the report contains no `rule-override-refused` finding

## ADDED Requirements

### Requirement: Rule weight settings
The command SHALL read each entry of a `weight` key as a rule name with a points value, and SHALL accept the value as a text or as a number. The command SHALL read a number through the shortest plain decimal text that gives the same number. IF an entry has a name that is not a rule name or a value that is not a points value, THEN the command SHALL report a finding that names the key and its file and SHALL leave the weight of that rule as it is.

#### Scenario: Weight as a text
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the text value `"0.125"`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.125

#### Scenario: Weight as a number
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the number `0.1`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.1 as an exact value

#### Scenario: Weight above the limit
- **WHEN** the project file has `kb.weight` with the entry `decision-needs-owner` and the value `250`
- **THEN** the command reports a finding that names `kb.weight` and the project file, and the weight of `decision-needs-owner` does not change

#### Scenario: Number with seven decimal places
- **WHEN** the project file has `kb.weight` with the entry `decision-needs-owner` and the number `0.1234567`
- **THEN** the command reports a finding that names `kb.weight` and the project file, and the weight of `decision-needs-owner` does not change

#### Scenario: Digits that a number does not keep
- **WHEN** the project file has `kb.weight` with one entry that has the number `100.00000000000000001` and one entry that has the text `"100.00000000000000001"`
- **THEN** the first entry gives the weight 100, because the number is equal to 100, and the command reports a finding for the second entry
