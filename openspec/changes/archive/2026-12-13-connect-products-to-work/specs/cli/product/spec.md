# Spec Delta

## MODIFIED Requirements

### Requirement: Product list in JSONL
WHEN a user runs `mission-control product list [<project>] [--include-archived] [--include-baseline] --format jsonl`, the command SHALL write `product` records, archived records when `--include-archived` is passed, `product.capability` records for declared capabilities, and one `product.policy_baseline` record when `--include-baseline` is passed, in contract order, and SHALL exit with 0. WHERE no records exist and `--include-baseline` is absent, it SHALL write no lines.

#### Scenario: JSONL output for a declared product
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with one declared product
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Product"`, project ID, workspace ID, title, version, lifecycle, owner, bundle label, charter, requirements, connections, components, and problem count

#### Scenario: JSONL output for a standalone component bundle
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with only one standalone component
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Component"`, bundle label, charter, requirements, connections, and problem count, and the command exits with 0

#### Scenario: Empty JSONL list
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with zero declared products, zero standalone components, and zero capabilities without `--include-baseline`
- **THEN** standard output is empty and the command exits with 0

#### Scenario: JSONL output with archived resources
- **WHEN** a user runs `mission-control product list --include-archived --format jsonl` for a project with one archived component
- **THEN** standard output includes one `product` record with `archived: true` and its `archived_at` and `archived_note` metadata

#### Scenario: JSONL output includes capabilities, shared components, and component attributes
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with a suite, two products, shared components, component custom attributes, and six capabilities
- **THEN** standard output contains `product` records at version `0.2.0` (with `shared_components`, `policy_summary`, and component `attributes`/`source_paths`) followed by six `product.capability` records at version `0.2.0`, and exits with 0

#### Scenario: Catalog-free project with --include-baseline emits baseline record
- **WHEN** a user runs `mission-control product list --include-baseline --format jsonl` for a catalog-free project with `[policy.baseline]` configured
- **THEN** standard output contains one `product.policy_baseline` record at version `0.2.0` showing the baseline floor and any unknown classification notice, and exits with 0
