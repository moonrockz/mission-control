## MODIFIED Requirements

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable`, `trust_lower_facts`, `weight`, `scope`, `exclude` and `extensions`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key

#### Scenario: Weight of a rule
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the value `0.5`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.5

#### Scenario: Extensions key is a known key
- **WHEN** the project file has the table `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"`
- **THEN** the command reports no finding about an unknown key

### Requirement: Bundle rules
WHEN the frontmatter of the root `index.md` of a bundle has the key `x-mission-control`, the command SHALL read its `use`, `severity`, `disable`, `scope` and `weight` keys as the bundle layer for that bundle only. The command SHALL resolve a rule pack path in the bundle layer from the bundle root. IF the real path of a rule pack or a policy file that the bundle layer names is outside the bundle root, THEN the command SHALL NOT read the file and SHALL report a finding that names the path.

#### Scenario: Pack in the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [.rules/decisions.yaml] }`
- **THEN** the command runs the rules of that pack for the bundle `design` and not for other bundles

#### Scenario: Pack outside the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [../shared/rules.yaml] }`, or names a symbolic link to a file outside the bundle root
- **THEN** the command reads no content of that file and reports a finding that names the path

#### Scenario: Weight in the bundle
- **WHEN** the configuration gives `decision-needs-owner` the weight 8, and the root `index.md` of the bundle `design` has `x-mission-control: { weight: { decision-needs-owner: 12 } }`
- **THEN** the weight of `decision-needs-owner` is 12 for the bundle `design` and 8 for each other bundle

## ADDED Requirements

### Requirement: Rule scope settings
The command SHALL accept a list of shared exclusions in `kb.exclude` and optional lists `targets` and `exclude` under `kb.scope.<rule>` in TOML and YAML. The command SHALL merge each list as a unit and retain its origin. IF a selector is invalid, THEN the command SHALL identify the file and key and retain the previous valid entry.

#### Scenario: Invalid tree
- **WHEN** a project sets a target of `tree:../other`
- **THEN** the command reports the invalid target and keeps the inherited selection

### Requirement: Bundle scope permits
IF a bundle sets scope for an inherited rule without the policy root permit `overridable`, THEN the command SHALL report `rule-override-refused` and retain the inherited scope. WHEN the permit exists or the rule is new in that bundle, the command SHALL apply supplied lists only in that bundle and retain shared exclusions.

#### Scenario: Exclude required checks
- **WHEN** an unpermitted bundle adds an exclusion for a required rule
- **THEN** the rule still checks that file and the plan shows the refusal

#### Scenario: Local exception
- **WHEN** an authorized bundle excludes its generated folder
- **THEN** the change affects no sibling bundle or stray file and shared exclusions still apply
