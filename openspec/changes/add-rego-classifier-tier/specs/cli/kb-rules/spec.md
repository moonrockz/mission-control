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
- **WHEN** a user runs `mission-control kb rules check rules/bad.rego` and the file has a Rego syntax error, or has no rule with `custom.okf.rule` metadata and no rule with `custom.okf.classifier` metadata
- **THEN** the command reports a `rule-pack-invalid` finding naming `rules/bad.rego` and exits with 1

#### Scenario: Standalone Rego policy with only classifiers
- **WHEN** a user runs `mission-control kb rules check rules/risk.rego` and the only annotated rule of the file has `custom.okf.classifier: decision-risk`
- **THEN** the command reports no finding and exits with 0

#### Scenario: Check and classifier on one rule
- **WHEN** a user runs `mission-control kb rules check rules/mixed.rego` and one `# METADATA` block of the file has `custom.okf.rule` and `custom.okf.classifier`
- **THEN** the command reports a `rule-pack-invalid` finding that names `rules/mixed.rego` and the key `custom.okf.classifier`, and exits with 1
