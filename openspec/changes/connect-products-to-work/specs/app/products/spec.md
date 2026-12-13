# Spec Delta

## ADDED Requirements

### Requirement: Product capabilities and declared ownership projection
WHEN a client invokes `list_products` for a workspace, the server SHALL project declared `type: Capability` documents into `capabilities` in deterministic order with their outcome, availability, contributing products and components, declared source locations, and policy applicability, and SHALL keep declared ownership distinct from discovered links across shared components, multi-product repositories, multi-repository products, standalone libraries, and catalog-free repositories.

#### Scenario: Shared component across two products and multiple repositories
- **WHEN** a workspace catalog declares one suite with two products sharing a suite-owned component whose `repository` list spans two repositories and a capability links that component
- **THEN** `list_products` returns both products referencing the same shared component identity, includes the capability with its contributing components and declared source paths, and preserves all repository links without duplicating the component

#### Scenario: Multiple products in one repository keep ownership explicit
- **WHEN** one repository contains two declared products and a new package path is not declared in any component's `sources` or `x-source`
- **THEN** `list_products` does not infer declared ownership from the shared repository URL alone and tags any heuristic link separately as discovered

#### Scenario: Catalog-free library uses configured baseline
- **WHEN** `list_products` runs on a workspace with zero product bundles and a configured workflow baseline policy
- **THEN** `list_products` returns empty `products` and `capabilities` alongside a baseline policy applicability summary that flags any missing required classification as `Unknown`

### Requirement: Policy inheritance explanation in Products and CLI
WHEN a user inspects a suite, product, component, or capability in `Products` or runs `mission-control product list --format jsonl`, the system SHALL expose its declared source links, shared ownership status, effective minimum assurance tier, mandatory conditions, contributing authorities, and any missing classification or policy contradiction.

#### Scenario: Inspect policy inheritance on a shared component
- **WHEN** a user selects a shared component governed by a suite risk policy in `Products`
- **THEN** the detail view shows its declared source paths, contributing capabilities, inherited minimum assurance tier, mandatory conditions, and the authority behind each obligation

#### Scenario: CLI product list exposes capabilities and policy facts
- **WHEN** a user runs `mission-control product list --format jsonl` on a workspace containing the Mission Control trial catalog (one suite, two products, 14 components including four shared, and six capabilities)
- **THEN** the JSONL output includes the declared products, components with their custom attributes, capabilities, and policy applicability summaries

### Requirement: Products Capabilities view and focused work return
WHILE `Products` is selected and a project is open, the UI SHALL provide an accessible `Catalog | Capabilities` view switch, SHALL list declared capabilities with availability badges and component counts, SHALL show each capability's outcome, contributing components, declared source paths, linked documents (openable directly before a delivery run exists), and effective policy, and SHALL display a `< Back` return banner when opened from a focused work item in `Today`.

#### Scenario: Switch from Catalog to Capabilities and inspect a capability
- **WHEN** a user opens `Products`, switches to `Capabilities`, and selects `Find reusable code`
- **THEN** the detail panel shows its `proposed` badge, outcome description, contributing components (clickable to open each component in Catalog), declared source locations, and effective policy summary

#### Scenario: Follow a work item from Today to Capabilities and return
- **WHEN** a user opens a capability from a focused work item in `Today` and activates the `< Back` return control
- **THEN** the UI returns to `Today` with the same work item still selected and keyboard focus restored
