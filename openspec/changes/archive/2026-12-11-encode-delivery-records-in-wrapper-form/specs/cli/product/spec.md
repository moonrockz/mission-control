# Spec Delta

## MODIFIED Requirements

### Requirement: Product list in JSONL
WHEN a user runs `mission-control product list [<project>] --format jsonl`, the command SHALL write one `product` record for each declared product or suite (`kind` `"Product"` or `"Suite"`) and then one `product` record for each standalone component (`kind` `"Component"`) in contract order, and SHALL exit with 0. WHERE the project has neither products nor standalone components, the command SHALL write no output lines and SHALL exit with 0.

#### Scenario: JSONL output for a declared product
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with one declared product
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Product"`, project ID, workspace ID, title, version, lifecycle, owner, bundle label, charter, requirements, connections, components, and problem count

#### Scenario: JSONL output for a standalone component bundle
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with only one standalone component
- **THEN** standard output has one `product` record at version `0.2.0` with `"kind":"Component"`, bundle label, charter, requirements, connections, and problem count, and the command exits with 0

#### Scenario: Empty JSONL list
- **WHEN** a user runs `mission-control product list --format jsonl` for a project with zero declared products and zero standalone components
- **THEN** standard output is empty and the command exits with 0
