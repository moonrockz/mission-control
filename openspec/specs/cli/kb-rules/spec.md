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
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a bundle pack defines `design-decision-needs-owner` that replaces `decision-needs-owner`
- **THEN** `kb rules show design-decision-needs-owner` names `decision-needs-owner` as the rule that it replaces

#### Scenario: Refused replacement
- **WHEN** the policy root defines `decision-needs-owner` without the overridable mark, and a bundle pack defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** `kb rules show design-decision-needs-owner` prints no replaced rule, and `kb rules show decision-needs-owner` shows a rule that is active

#### Scenario: Unknown rule
- **WHEN** a user runs `mission-control kb rules show no-such-rule`
- **THEN** the command prints a message that names `no-such-rule` and exits with 1

### Requirement: Rule pack check
WHEN a user runs `mission-control kb rules check [PACK...]`, the command SHALL parse each given YAML rule pack or standalone `.rego` policy file, or each active pack and `.rego` policy when the user gives none, and SHALL report each problem as a `rule-pack-invalid` finding with the file path and the line. The command SHALL exit with 1 when it reports a problem.

#### Scenario: Valid pack
- **WHEN** a user runs `mission-control kb rules check rules/decisions.yaml` and the pack is valid
- **THEN** the command reports no finding and exits with 0

#### Scenario: Rule name not in kebab case
- **WHEN** a rule of the pack has the name `Decision_Owner`
- **THEN** the command reports a `rule-pack-invalid` finding with the line of that name and exits with 1

#### Scenario: Invalid standalone Rego policy
- **WHEN** a user runs `mission-control kb rules check rules/bad.rego` and the file has a Rego syntax error, or has no rule with `custom.okf.rule` metadata and no rule with `custom.okf.classifier` metadata
- **THEN** the command reports a `rule-pack-invalid` finding naming `rules/bad.rego` and exits with 1

#### Scenario: Standalone Rego policy with only classifiers
- **WHEN** a user runs `mission-control kb rules check rules/risk.rego` and the only annotated rule of the file has `custom.okf.classifier: decision-risk`
- **THEN** the command reports no finding and exits with 0

#### Scenario: Check and classifier on one rule
- **WHEN** a user runs `mission-control kb rules check rules/mixed.rego` and one `# METADATA` block of the file has `custom.okf.rule` and `custom.okf.classifier`
- **THEN** the command reports a `rule-pack-invalid` finding that names `rules/mixed.rego` and the key `custom.okf.classifier`, and exits with 1

### Requirement: Rule pack tests
WHEN a user runs `mission-control kb rules test [PACK...]`, the command SHALL run each fixture test case of each YAML rule pack (including packs with embedded `rego:` checks) and SHALL run every Rego `test_*` and `todo_test_*` rule of each standalone `.rego` policy file (compiling an adjacent `<stem>_test.rego` file when present) via the pure Rego test runner. The command SHALL exit with 1 when any test fails or errors.

#### Scenario: Passing test case
- **WHEN** a test case expects one `decision-needs-owner` finding at `/decisions/0001.md` and the fixture gives that finding only
- **THEN** the command reports the test case as passed and exits with 0

#### Scenario: Unexpected finding
- **WHEN** the fixture also gives a finding that the test case does not expect
- **THEN** the command reports the test case as failed, names the unexpected finding and exits with 1

#### Scenario: Standalone Rego policy unit tests
- **WHEN** a user runs `mission-control kb rules test rules/decisions.rego` and `rules/decisions_test.rego` defines a passing `test_owner_required` rule and a skipped `todo_test_future` rule
- **THEN** the command reports `test_owner_required` as passed, `todo_test_future` as skipped, and exits with 0

### Requirement: Profile list
WHEN a user runs `mission-control kb profiles list`, the command SHALL print the name and the description of each built-in profile, including `openspec` and `product`. WHEN a user runs `mission-control kb profiles show NAME`, the command SHALL print the vocabulary keys and the rule names of that profile.

#### Scenario: OpenSpec profile
- **WHEN** a user runs `mission-control kb profiles list`
- **THEN** the list contains the profile `openspec`

#### Scenario: Product profile
- **WHEN** a user runs `mission-control kb profiles list` and `mission-control kb profiles show product`
- **THEN** the list contains `product` and `show product` prints its vocabulary keys and rule names

#### Scenario: Unknown profile
- **WHEN** a user runs `mission-control kb profiles show nope`
- **THEN** the command prints a message that names `nope` and exits with 1
