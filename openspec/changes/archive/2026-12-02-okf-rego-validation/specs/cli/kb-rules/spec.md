# Spec Delta

## MODIFIED Requirements

### Requirement: Rule pack check
WHEN a user runs `mission-control kb rules check [PACK...]`, the command SHALL parse each given YAML rule pack or standalone `.rego` policy file, or each active pack and `.rego` policy when the user gives none, and SHALL report each problem as a `rule-pack-invalid` finding with the file path and the line. The command SHALL exit with 1 when it reports a problem.

#### Scenario: Valid pack
- **WHEN** a user runs `mission-control kb rules check rules/decisions.yaml` and the pack is valid
- **THEN** the command reports no finding and exits with 0

#### Scenario: Rule name not in kebab case
- **WHEN** a rule of the pack has the name `Decision_Owner`
- **THEN** the command reports a `rule-pack-invalid` finding with the line of that name and exits with 1

#### Scenario: Invalid standalone Rego policy
- **WHEN** a user runs `mission-control kb rules check rules/bad.rego` and the file has a Rego syntax error or missing `custom.okf.rule` metadata
- **THEN** the command reports a `rule-pack-invalid` finding naming `rules/bad.rego` and exits with 1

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
