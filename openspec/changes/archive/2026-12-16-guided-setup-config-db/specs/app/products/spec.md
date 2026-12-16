# Spec Delta

## MODIFIED Requirements

### Requirement: Products strip view
WHILE the Product catalog section of Config DB is selected and a project is open, the UI SHALL request `list_products`, SHALL show catalog search and kind filters, `Landscape Graph`, active suites, products, and standalone components keyed by `(bundle_label, document_path)`, `Archive` and `Recycle bin` navigation, a `+ New` menu, and contextual authoring controls alongside metadata, attributes, charter, requirements, children, and findings.

#### Scenario: Inspect a declared product suite with custom attributes
- **WHEN** a user selects `Microsoft Office` in the `Products` list column
- **THEN** the main area displays its `Suite` badge, version `"365"`, custom attributes (`x-subscription`, `x-license-tier`), charter content, member products, requirements, `+ New member product`, and `Edit`

#### Scenario: Selection survives bundle order changes
- **WHEN** a user selects `Billing` (`kb/billing`, `/product.md`) and a refresh returns the bundles in a different order
- **THEN** `Billing` remains selected because its key uses the stable bundle location key

#### Scenario: Filter catalog by kind and query
- **WHEN** a user selects the `Components` filter chip and types `cli` in the catalog search input
- **THEN** the sidebar lists only active components matching `cli` without hiding `Archive` and `Recycle bin` utility navigation

### Requirement: Products empty and no-project states
WHILE the Product catalog section of Config DB is selected and the workspace has no active products or standalone components, the UI SHALL show an empty state with `Create product`, `Create product suite`, and `Create component` actions while keeping `Archive` and `Recycle bin` reachable. WHILE the Product catalog section of Config DB is selected and no project is open, the UI SHALL show the project list and SHALL ask the user to select a project.

#### Scenario: Workspace has no declared products
- **WHEN** a user selects Product catalog in a workspace with zero declared products or components and no OKF bundle yet
- **THEN** the main area explains that no products are declared yet and provides `Create product`, `Create product suite`, and `Create component` actions that open the in-place studio ready to bootstrap a bundle

#### Scenario: No open project in Products
- **WHEN** no project is open and a user selects Product catalog or presses `2`
- **THEN** the strip marks Config DB, the list column shows the project list, and the main area asks the user to select a project
