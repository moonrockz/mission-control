# app/products Specification

## Purpose

Project declared products, product suites, components, standalone component bundles, charters, versioned requirements documents, component/product connections, and custom attributes from workspace knowledge bundles through one server operation (`list_products`) inside the supervised analysis boundary, and show them with interactive relationship and interaction graphs in the `Products` view of the left strip.

```text
+----+------------------+--------------------------------------------------+
| H  | Products         | [Overview | Graph]                               |
| P* |  Landscape Graph | Microsoft Office  [Suite · 365]  active          |
| I  |  Microsoft Office| Attributes: x-subscription=Office 365, tier=...  |
| D  |    Word          | Charter (inline): Integrated productivity suite  |
| -- |    Excel         | Member Products (2): Word, Excel                 |
|    |  Billing         | Requirements (2): 2.1.0 (2026-12-09), 1.0.0      |
+----+------------------+--------------------------------------------------+
```

## Requirements

### Requirement: Product derivation from workspace bundles
WHEN a client invokes `list_products` for a workspace, the server SHALL execute it through `AnalysisExecutor`, SHALL read each available local and mounted OKF knowledge bundle with `ProductProfile` using stable bundle location keys, SHALL apply workspace `PolicyLayer` severities and disabled rules to `ProductProfile` findings, and SHALL return the report in contract order.

#### Scenario: Product suite with member products, version, and custom attributes
- **WHEN** a workspace bundle `kb/office` declares `office.md` (`type: Product Suite`, `version: "365"`, `x-subscription: "Office 365"`, `x-license-tier: "enterprise"`, `products: [/word.md]`) and `word.md` (`type: Product`, inline `## Charter`)
- **THEN** `list_products` returns `Microsoft Office` with `bundle_label` `kb/office`, kind `Suite`, version `"365"`, custom attributes `x-subscription` and `x-license-tier`, and member product `Word` linked back to its parent suite

#### Scenario: Whole-bundle product with inline charter, connections, and versioned requirements
- **WHEN** a workspace has a bundle `kb/billing/` with `product.md` (`type: Product`, `versioning_strategy: semver`, `version: "2.1.0"`, inline `## Charter`), `requirements/v2.md` (`type: Requirements`, `version: "2.1.0"`, `date: "2026-12-09"`), `ledger/component.md` (`type: Component`, inline `## Charter`), and `api/component.md` (`type: Component` with connection `calls` over `gRPC` to `../ledger/component.md`)
- **THEN** `list_products` returns `Billing` with its charter, SemVer requirements, both components, and the labeled `calls` / `gRPC` connection from `api` to `ledger`

#### Scenario: Subfolder-scoped product inside a shared bundle
- **WHEN** one knowledge bundle contains `billing/product.md` (`type: Product`) and `billing/api/component.md` (`type: Component`) and `auth/product.md` (`type: Product`)
- **THEN** `list_products` returns both products and attaches `billing/api/component.md` only to `Billing`

#### Scenario: Packages are not inferred as components
- **WHEN** a workspace has `pkgs/` directories and one `type: Product` document with no `type: Component` documents
- **THEN** `list_products` returns that product with zero components

### Requirement: Opt-in scorecard activation and custom attributes
The server SHALL keep `ProductProfile` opt-in through `uses` for workspace scorecards so workspaces that do not enable `product` keep unchanged `frontmatter-unknown-key` findings. WHEN `list_products` projects a product, suite, or component, the server SHALL include every non-OKF, non-core frontmatter key in `attributes` with scalar values as text and sequence or mapping values encoded canonically as compact JSON strings.

#### Scenario: Workspace without product opt-in keeps unchanged scorecards
- **WHEN** a workspace does not enable `product` in its configuration and has a document with key `owner`
- **THEN** workspace scorecards report the same `frontmatter-unknown-key` findings as before

#### Scenario: Non-scalar custom attribute encodes deterministically
- **WHEN** a `type: Product Suite` document sets `x-tiers: [personal, enterprise]`
- **THEN** `list_products` returns attribute `x-tiers` with canonical compact JSON value `["personal","enterprise"]`

### Requirement: Missing charter and standalone component reporting
WHEN a declared product, suite, or component lacks a charter, or a workspace contains a component-only bundle whose parent product is not loaded, the server SHALL include the `ProductProfile` findings and SHALL return any unattached components in `standalone_components` without dropping them.

#### Scenario: Component without a charter
- **WHEN** a `type: Component` document belongs to a product but has no `## Charter` section and no charter link
- **THEN** `list_products` returns the component with charter status `Missing` and includes the `component-missing-charter` finding

#### Scenario: Component-only bundle without parent product
- **WHEN** a workspace contains a bundle whose root declares only a `type: Component` with its charter and requirements and no `type: Product` is loaded
- **THEN** `list_products` returns that component in `standalone_components` with its charter, its requirements, and the `component-missing-product` warning

### Requirement: Products strip view
WHILE `Products` is selected in the left strip and a project is open, the UI SHALL request `list_products` for the active workspace, SHALL show `Landscape Graph`, declared suites and products, and any standalone components in the list column keyed by stable `(bundle_label, document_path)`, and SHALL show metadata, version and strategy, custom attributes, charter, versioned requirements, member products, components, and findings in the main area.

#### Scenario: Inspect a declared product suite with custom attributes
- **WHEN** a user selects `Microsoft Office` in the `Products` list column
- **THEN** the main area displays its `Suite` badge, version `"365"`, custom attributes (`x-subscription`, `x-license-tier`), charter content, member products, and requirements

#### Scenario: Selection survives bundle order changes
- **WHEN** a user selects `Billing` (`kb/billing`, `/product.md`) and a refresh returns the bundles in a different order
- **THEN** `Billing` remains selected because its key uses the stable bundle location key

### Requirement: Product and component relationship graphs
WHILE `Products` is selected and the workspace has declared products or components, the UI SHALL provide a `Landscape Graph` view rendering suites, products, components, and their labeled connections as a pure SVG Mermaid diagram with zoom controls, and an `Overview` / `Graph` switch inside each product showing its component-to-component and external interactions paired with an accessible `Connections` table.

#### Scenario: Landscape Graph shows suite membership and cross-component connections
- **WHEN** a user selects `Landscape Graph` in the `Products` list column for a workspace with a suite, two products, and components connected by `calls (gRPC)`
- **THEN** the main area renders an SVG flowchart grouping member products inside the suite and components inside their products, with labeled edges showing `calls (gRPC)`, plus a `Connections` table listing every relationship

#### Scenario: Product Graph shows component interactions and external targets
- **WHEN** a user selects `Billing` and switches to `Graph`
- **THEN** the main area renders an SVG diagram of `Billing`'s components and their labeled connections (including any external component or product targets outside `Billing`) alongside an accessible `Connections` table

### Requirement: Products empty and no-project states
WHILE `Products` is selected and the open workspace has no declared products or standalone components, the UI SHALL show an empty state explaining how to declare a `type: Product`, `type: Product Suite`, or `type: Component` document with a `## Charter` section in a knowledge bundle. WHILE `Products` is selected and no project is open, the UI SHALL show the project list in the list column and SHALL ask the user to select a project.

#### Scenario: Workspace has no declared products
- **WHEN** a user selects `Products` in a workspace with zero declared products or components
- **THEN** the main area explains that no products are declared yet and names `type: Product` and `## Charter`

#### Scenario: No open project in Products
- **WHEN** no project is open and a user selects `Products` or presses `2`
- **THEN** the strip marks `Products`, the list column shows the project list, and the main area asks the user to select a project
