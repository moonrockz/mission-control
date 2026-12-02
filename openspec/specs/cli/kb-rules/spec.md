# cli/kb-rules Specification

## Purpose
Let a user see which rules and profiles are active, where each rule comes from, and whether a rule pack is valid and does what its author expects, before the rules run in `kb validate`.

## Requirements

### Requirement: Rule list
WHEN a user runs `mission-control kb rules list`, the command SHALL print each active rule with its name, its effective severity, its source and the layer that set its severity. The command SHALL use the same configuration, bundle keys and `--use` options as `kb validate`.

#### Scenario: Built-in and pack rules
- **WHEN** a user runs `mission-control kb rules list --use rules/decisions.yaml`
- **THEN** the list contains the advisory rule `concept-missing-title` with the source `advisory` and each rule of the pack with the source `rules/decisions.yaml`

#### Scenario: Rule list as JSONL
- **WHEN** a user runs `mission-control kb rules list --format jsonl`
- **THEN** each line is a `rule` record

### Requirement: Rule details
WHEN a user runs `mission-control kb rules show RULE`, the command SHALL print the rule name, its description, its default and effective severity, its source, whether it is overridable, the rule that it replaces, and each layer that changed it. IF no active rule has that name, THEN the command SHALL print a message that names the rule and SHALL exit with 1.

#### Scenario: Replaced rule
- **WHEN** a bundle pack defines `design-decision-needs-owner` that replaces `decision-needs-owner`
- **THEN** `kb rules show design-decision-needs-owner` names `decision-needs-owner` as the rule that it replaces

#### Scenario: Unknown rule
- **WHEN** a user runs `mission-control kb rules show no-such-rule`
- **THEN** the command prints a message that names `no-such-rule` and exits with 1

### Requirement: Rule pack check
WHEN a user runs `mission-control kb rules check [PACK...]`, the command SHALL parse each given rule pack, or each active rule pack when the user gives none, and SHALL report each problem as a `rule-pack-invalid` finding with the pack path and the line. The command SHALL exit with 1 when it reports a problem.

#### Scenario: Valid pack
- **WHEN** a user runs `mission-control kb rules check rules/decisions.yaml` and the pack is valid
- **THEN** the command reports no finding and exits with 0

#### Scenario: Rule name not in kebab case
- **WHEN** a rule of the pack has the name `Decision_Owner`
- **THEN** the command reports a `rule-pack-invalid` finding with the line of that name and exits with 1

### Requirement: Rule pack tests
WHEN a user runs `mission-control kb rules test [PACK...]`, the command SHALL run each test case of each given pack against its fixture bundle, and SHALL compare the findings of the pack rules with the findings that the test case expects. A test case SHALL pass only when the two sets of findings are equal.

#### Scenario: Passing test case
- **WHEN** a test case expects one `decision-needs-owner` finding at `/decisions/0001.md` and the fixture gives that finding only
- **THEN** the command reports the test case as passed and exits with 0

#### Scenario: Unexpected finding
- **WHEN** the fixture also gives a finding that the test case does not expect
- **THEN** the command reports the test case as failed, names the unexpected finding and exits with 1

### Requirement: Profile list
WHEN a user runs `mission-control kb profiles list`, the command SHALL print the name and the description of each built-in profile. WHEN a user runs `mission-control kb profiles show NAME`, the command SHALL print the vocabulary keys and the rule names of that profile.

#### Scenario: OpenSpec profile
- **WHEN** a user runs `mission-control kb profiles list`
- **THEN** the list contains the profile `openspec`

#### Scenario: Unknown profile
- **WHEN** a user runs `mission-control kb profiles show nope`
- **THEN** the command prints a message that names `nope` and exits with 1
