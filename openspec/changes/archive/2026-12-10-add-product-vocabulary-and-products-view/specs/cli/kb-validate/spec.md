# Spec Delta

## ADDED Requirements

### Requirement: Built-in product profile
WHEN a user runs `mission-control kb validate` with `--use product`, the CLI SHALL recognize `product` as a built-in OKF profile and SHALL run the `ProductProfile` vocabulary, relations, and validation rules on the target bundles.

#### Scenario: Validate a product bundle with --use product
- **WHEN** a user runs `mission-control kb validate kb/billing --use product` on a bundle with a product missing a charter
- **THEN** the command reports a `product-missing-charter` error and exits with 1

#### Scenario: Standalone component bundle passes without --strict
- **WHEN** a user runs `mission-control kb validate kb/payments-api --use product` on a component-only bundle with a valid charter and no enclosing product
- **THEN** the command reports a `component-missing-product` warning and exits with 0
