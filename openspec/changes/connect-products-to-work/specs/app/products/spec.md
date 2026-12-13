# Spec Delta

## ADDED Requirements

### Requirement: Product capabilities and declared ownership projection
WHEN a client invokes `list_products` for a workspace, the server SHALL project active `type: Capability` documents into `capabilities` and archived ones into `archived_capabilities`, SHALL keep `DeclaredProduct.components` strictly for owned children while placing cross-product shared component references in `shared_components`, SHALL distinguish declared ownership from discovered links, and SHALL include a workspace `baseline_policy` summary.

#### Scenario: Shared component stays single-owner across products and cascade archive
- **WHEN** a suite owns a shared component referenced by products A and B through capabilities and a user archives product A with `Cascade`
- **THEN** `list_products` lists the shared component in `shared_components` (not owned `components`) of products A and B, and cascading product A leaves the shared component active

#### Scenario: Multiple products in one repository keep ownership explicit
- **WHEN** one repository contains two declared products and a new package path is not declared in any component's `source_paths` or `x-source`
- **THEN** `list_products` does not infer declared ownership from the shared repository URL alone and tags any heuristic link separately as `Discovered`

#### Scenario: Catalog-free library exposes configured baseline policy
- **WHEN** `list_products` runs on a workspace with zero product bundles and `[policy.baseline]` configured in `mission-control.toml`
- **THEN** `list_products` returns empty `products` and `capabilities` alongside `baseline_policy` flagging any missing required classification as `Unknown`

### Requirement: Policy inheritance explanation in Products
WHEN a user inspects a suite, product, component, or capability in `Products`, the UI SHALL display its declared `source_paths`, owned vs `shared_components` status, active and proposed minimum assurance tiers, mandatory obligations, contributing authorities, and any missing classification or policy conflict.

#### Scenario: Inspect policy inheritance on a shared component
- **WHEN** a user selects a shared component governed by a suite risk policy in `Products`
- **THEN** the detail view shows its declared source paths, contributing capabilities, inherited minimum assurance tier (marking `Proposed` policies separately from `Active`), mandatory obligations, and the authority behind each rule

### Requirement: Products Capabilities view and focused work return
WHILE `Products` is selected and a project is open, the UI SHALL provide an accessible `Catalog | Capabilities` view switch, SHALL list active read-only capabilities with availability badges and component counts, SHALL show each capability's outcome, contributing components, declared source paths, linked documents (openable before a delivery run exists), and effective policy, and SHALL show a `< Back` return banner when opened from a focused work item in `Today`.

#### Scenario: Switch from Catalog to Capabilities and inspect a capability
- **WHEN** a user opens `Products`, switches to `Capabilities`, and selects `Find reusable code`
- **THEN** the detail panel shows its `proposed` badge, outcome description, contributing components (clickable to open each component in Catalog), declared source paths, and effective policy summary

#### Scenario: Follow a work item from Today to Capabilities and return
- **WHEN** a user opens a capability from a focused work item in `Today` and activates the `< Back` return control
- **THEN** the UI returns to `Today` with the same work item still selected and keyboard focus restored
