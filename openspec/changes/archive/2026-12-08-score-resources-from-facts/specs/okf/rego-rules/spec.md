# Spec Delta

## MODIFIED Requirements

### Requirement: Layer merge and stricter-only enforcement for Rego policies
The library SHALL merge `RuleSource::RegoSource` through `RulePlan::merge` under the same stricter-only layer rules as `RuleSource::PackSource`, supporting `replaces`, `overridable`, severity overrides, bundle scoping, and deterministic merge output.

#### Scenario: Bundle layer cannot disable a non-overridable Rego rule
- **WHEN** the policy root loads a standalone `.rego` rule without `overridable: true` and a bundle layer disables that rule
- **THEN** `RulePlan::merge` keeps the rule active and reports a `rule-override-refused` finding

#### Scenario: Rego rule replaces an inherited rule
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a standalone `.rego` rule of a bundle layer declares `custom.okf.replaces: decision-needs-owner`
- **THEN** `RulePlan::merge` disables `decision-needs-owner` in lower layers and runs the replacement Rego rule

#### Scenario: Rego rule cannot replace a rule that is not overridable
- **WHEN** the policy root defines `decision-needs-owner` without the overridable mark, and a standalone `.rego` rule of a bundle layer declares `custom.okf.replaces: decision-needs-owner`
- **THEN** `RulePlan::merge` keeps `decision-needs-owner` active, runs the Rego rule, and reports a `rule-override-refused` finding that names both rules
