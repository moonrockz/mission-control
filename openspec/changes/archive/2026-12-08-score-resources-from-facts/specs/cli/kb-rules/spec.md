# Spec Delta

## MODIFIED Requirements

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
