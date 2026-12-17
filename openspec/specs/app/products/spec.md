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
WHEN a client invokes `list_products` for a workspace, the server SHALL execute it through `AnalysisExecutor`, SHALL load local and mounted OKF bundles with `ProductProfile` and `PolicyLayer` overrides, SHALL separate archived items into `archived_products` and `archived_components`, SHALL include validated trash entries, writable bundles, and raw byte fingerprints, and SHALL return the report in contract order.

#### Scenario: Product suite with member products, version, and custom attributes
- **WHEN** a workspace bundle `kb/office` declares `office.md` (`type: Product Suite`, `version: "365"`, `x-subscription: "Office 365"`, `x-license-tier: "enterprise"`, `products: [/word.md]`) and `word.md` (`type: Product`, inline `## Charter`)
- **THEN** `list_products` returns `Microsoft Office` with `bundle_label` `kb/office`, kind `Suite`, version `"365"`, custom attributes `x-subscription` and `x-license-tier`, a raw byte `document_fingerprint`, and member product `Word` linked back to its parent suite

#### Scenario: Whole-bundle product with inline charter, connections, and versioned requirements
- **WHEN** a workspace has a bundle `kb/billing/` with `product.md` (`type: Product`, `versioning_strategy: semver`, `version: "2.1.0"`, inline `## Charter`), `requirements/v2.md` (`type: Requirements`, `version: "2.1.0"`, `date: "2026-12-09"`), `ledger/component.md` (`type: Component`, inline `## Charter`), and `api/component.md` (`type: Component` with connection `calls` over `gRPC` to `../ledger/component.md`)
- **THEN** `list_products` returns `Billing` with its charter, SemVer requirements, both components, and the labeled `calls` / `gRPC` connection from `api` to `ledger`

#### Scenario: Subfolder-scoped product inside a shared bundle
- **WHEN** one knowledge bundle contains `billing/product.md` (`type: Product`) and `billing/api/component.md` (`type: Component`) and `auth/product.md` (`type: Product`)
- **THEN** `list_products` returns both products and attaches `billing/api/component.md` only to `Billing`

#### Scenario: Packages are not inferred as components
- **WHEN** a workspace has `pkgs/` directories and one `type: Product` document with no `type: Component` documents
- **THEN** `list_products` returns that product with zero components

#### Scenario: Archived and trashed resources are separated from active catalog
- **WHEN** a workspace has one active product, one `archived: true` component, and one valid entry in `.mission-control/trash/manifest.json`
- **THEN** `list_products` returns only the active product in `products`, returns the archived component in `archived_components`, and returns the trashed entry in `trashed_items`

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
WHILE the Product catalog section of Linked Data is selected and a project is open, the UI SHALL request `list_products`, SHALL show catalog search and kind filters, `Landscape Graph`, active suites, products, and standalone components keyed by `(bundle_label, document_path)`, `Archive` and `Recycle bin` navigation, a `+ New` menu, and contextual authoring controls alongside metadata, attributes, charter, requirements, children, and findings.

#### Scenario: Inspect a declared product suite with custom attributes
- **WHEN** a user selects `Microsoft Office` in the `Products` list column
- **THEN** the main area displays its `Suite` badge, version `"365"`, custom attributes (`x-subscription`, `x-license-tier`), charter content, member products, requirements, `+ New member product`, and `Edit`

#### Scenario: Selection survives bundle order changes
- **WHEN** a user selects `Billing` (`kb/billing`, `/product.md`) and a refresh returns the bundles in a different order
- **THEN** `Billing` remains selected because its key uses the stable bundle location key

#### Scenario: Filter catalog by kind and query
- **WHEN** a user selects the `Components` filter chip and types `cli` in the catalog search input
- **THEN** the sidebar lists only active components matching `cli` without hiding `Archive` and `Recycle bin` utility navigation

### Requirement: Product and component relationship graphs
WHILE `Products` is selected and the workspace has declared products or components, the UI SHALL provide a `Landscape Graph` view rendering suites, products, components, and their labeled connections as a pure SVG Mermaid diagram with zoom controls, and an `Overview` / `Graph` switch inside each product showing its component-to-component and external interactions paired with an accessible `Connections` table.

#### Scenario: Landscape Graph shows suite membership and cross-component connections
- **WHEN** a user selects `Landscape Graph` in the `Products` list column for a workspace with a suite, two products, and components connected by `calls (gRPC)`
- **THEN** the main area renders an SVG flowchart grouping member products inside the suite and components inside their products, with labeled edges showing `calls (gRPC)`, plus a `Connections` table listing every relationship

#### Scenario: Product Graph shows component interactions and external targets
- **WHEN** a user selects `Billing` and switches to `Graph`
- **THEN** the main area renders an SVG diagram of `Billing`'s components and their labeled connections (including any external component or product targets outside `Billing`) alongside an accessible `Connections` table

### Requirement: Products empty and no-project states
WHILE the Product catalog section of Linked Data is selected and the workspace has no active products or standalone components, the UI SHALL show an empty state with `Create product`, `Create product suite`, and `Create component` actions while keeping `Archive` and `Recycle bin` reachable. WHILE the Product catalog section of Linked Data is selected and no project is open, the UI SHALL show the project list and SHALL ask the user to select a project.

#### Scenario: Workspace has no declared products
- **WHEN** a user selects Product catalog in a workspace with zero declared products or components and no OKF bundle yet
- **THEN** the main area explains that no products are declared yet and provides `Create product`, `Create product suite`, and `Create component` actions that open the in-place studio ready to bootstrap a bundle

#### Scenario: No open project in Products
- **WHEN** no project is open and a user selects Linked Data or presses `6`
- **THEN** the strip marks Linked Data, the list column shows the project list, and the main area asks the user to select a project

### Requirement: Product draft preview
WHEN a client invokes `preview_product_draft` for a workspace, the server SHALL execute it through `AnalysisExecutor`, SHALL generate or losslessly patch the draft Markdown in memory, SHALL overlay it onto the loaded workspace knowledge graph without writing any file, and SHALL return the exact Markdown text and `ProductProfile` validation findings.

#### Scenario: Preview shows lossless patch and live findings without writing disk
- **WHEN** a client sends an edit draft for an existing product with an invalid SemVer version while `versioning_strategy` is `SemVer`
- **THEN** `preview_product_draft` returns the patched Markdown preserving untouched sections and includes the `version-strategy-mismatch` finding while leaving the file on disk unchanged

### Requirement: Lossless product authoring with optimistic concurrency
WHEN a client invokes `save_product_resource`, the server SHALL lock the workspace, SHALL enforce symlink confinement and writable local bundle access, SHALL return `FingerprintConflict` when `expected_fingerprint` is stale, SHALL apply lossless patches, optional charter/requirements scaffolding, and suite sync atomically, SHALL invalidate caches, and SHALL return the refreshed `ProductsReport`.

#### Scenario: External edit triggers fingerprint conflict
- **WHEN** a user edits a product in the studio, an external editor modifies the file on disk before save, and the studio invokes `save_product_resource` with the earlier `expected_fingerprint`
- **THEN** the server returns `FingerprintConflict` with the current fingerprint and leaves the external edit intact

#### Scenario: Read-only or mounted bundle write is refused
- **WHEN** a client invokes `save_product_resource` targeting a mounted or `ReadOnly` bundle
- **THEN** the server returns `Refused` with code `ReadOnlySource` and writes no file

#### Scenario: Symlinked target path is refused
- **WHEN** a target bundle directory or parent folder inside the workspace is a symbolic link pointing outside the workspace root
- **THEN** `save_product_resource` returns `Refused` with code `PathEscapesWorkspace` and writes no file

### Requirement: Zero-bundle OKF bootstrap
WHEN `save_product_resource` creates a resource in a local workspace directory that is not inside any existing OKF bundle and `bootstrap_bundle` is `true`, the server SHALL scaffold `<bundle_dir>/index.md` with `okf_version: "0.3"` atomically alongside the new document, and SHALL refuse to overwrite a pre-existing non-OKF `index.md` or create a nested `okf_version` `index.md` inside an existing bundle.

#### Scenario: First product in a repository without OKF bundles scaffolds a discoverable bundle
- **WHEN** a workspace has zero OKF bundles and a client creates `Eventing Scala` in `kb/eventing-scala` at `/product.md` with `bootstrap_bundle: true`
- **THEN** the server creates `kb/eventing-scala/index.md` containing `okf_version: "0.3"` and `kb/eventing-scala/product.md`, and the returned `ProductsReport` contains `Eventing Scala`

#### Scenario: Existing non-OKF index.md is not overwritten
- **WHEN** `docs/index.md` already exists without `okf_version` (discovered as a legacy folder bundle) and a client invokes `save_product_resource` with `bootstrap_bundle: true` at `docs`
- **THEN** the server returns `Refused` with code `BundleIndexMissingVersion` and modifies no file

#### Scenario: Bootstrap refuses undiscoverable bundle when okf-scan is disabled
- **WHEN** workspace configuration disables `okf-scan` and a client invokes `save_product_resource` with `bootstrap_bundle: true` at depth-2 `kb/eventing-scala`
- **THEN** the server returns `Refused` with code `BundleDiscoveryDisabled` and writes no file

### Requirement: Git-committed in-place product archive
WHEN a client invokes `archive_product_resource` for an active local writable product, suite, or component with a matching `expected_fingerprint`, the server SHALL patch `archived: true`, `archived_at`, and optional `archived_note` in place without moving the file, preserving `.mission-control/resources.jsonl` comment bindings. WHEN a client invokes `restore_product_resource` with `FromArchive`, the server SHALL remove `archived`, `archived_at`, and `archived_note` in place.

#### Scenario: Archive and restore preserve file path and comments
- **WHEN** a user archives `kb/billing/components/legacy.md` that has an open review comment bound in `.mission-control/resources.jsonl`, and later restores it
- **THEN** while archived it appears only in `archived_components` and is excluded from active `Landscape Graph` and gates, `.mission-control/resources.jsonl` stays bound to `kb/billing/components/legacy.md`, and after restore it returns to active components with its comment intact

### Requirement: Move product resources to recycle bin
WHEN a client invokes `bin_product_resource`, the server SHALL ensure `.mission-control/.gitignore` ignores `trash/`, SHALL enforce `follow_symlink=false` and workspace containment, SHALL stage exact file bytes under `.mission-control/trash/entries/<ulid>/` and commit `.mission-control/trash/manifest.json` atomically before removing workspace files, and SHALL return the refreshed `ProductsReport`.

#### Scenario: Bin and restore round-trip exact file bytes
- **WHEN** a user moves `kb/spike/product.md` to the recycle bin and then restores that trash entry
- **THEN** `.mission-control/.gitignore` contains `trash/`, the file is absent from `kb/spike/` while binned, and restoring puts the exact original bytes back at `kb/spike/product.md` and removes the trash entry

### Requirement: Restore and permanently delete recycle bin entries
WHEN a client invokes `restore_product_resource` with `FromTrash`, the server SHALL validate manifest integrity, confinement, and path non-collision before restoring exact bytes. WHEN a client invokes `purge_product_trash`, the server SHALL verify `expected_entry_ids` for `All`, SHALL update `manifest.json`, and SHALL delete entry folders via `remove_tree`.

#### Scenario: Restore refuses to overwrite an existing file at original path
- **WHEN** a new file has been created at `kb/spike/product.md` while an older copy is in the recycle bin and the user restores the trash entry
- **THEN** the server returns `Refused` with code `RestorePathCollision` and keeps both the workspace file and the trash entry intact

#### Scenario: Tampered manifest path traversal is refused
- **WHEN** `.mission-control/trash/manifest.json` contains an entry whose `original_path` or `payload_path` uses `..`, a Windows reserved name (`CON.md`), a hidden segment (`kb/.git/p.md`), or a symlinked parent directory outside the workspace
- **THEN** restore and purge refuse with `TrashIntegrityError` or `PathEscapesWorkspace` and perform no filesystem write or delete outside `.mission-control/trash/`

#### Scenario: Empty bin rejects stale entry list
- **WHEN** a client invokes `purge_product_trash` with `All(expected_entry_ids)` after another entry was binned concurrently
- **THEN** the server returns `Refused` with code `TrashSetChanged` and deletes nothing

### Requirement: Active children lifecycle policy
WHEN `archive_product_resource` or `bin_product_resource` targets a `Product Suite` with active member products or a `Product` with active components, the server SHALL return `BlockedByActiveChildren` listing those children under `RefuseIfActiveChildren`, SHALL archive or bin all active descendants together under `Cascade`, and SHALL archive or bin only the target while detaching explicit parent links from local writable active children under `Detach`.

#### Scenario: Default archive of product with active components blocks with child list
- **WHEN** a client invokes `archive_product_resource` on `Billing` with `RefuseIfActiveChildren` while `Billing` owns active components `api` and `ledger`
- **THEN** the server writes nothing and returns `BlockedByActiveChildren` naming `api` and `ledger`

#### Scenario: Cascaded bin stores parent and children in one restorable trash entry
- **WHEN** a client invokes `bin_product_resource` on `Billing` with `Cascade` and then restores the resulting trash entry
- **THEN** both `Billing` and its active components move into one manifest entry and restore together in a single `restore_product_resource` call

#### Scenario: Detached archive leaves child components active as standalone
- **WHEN** a client invokes `archive_product_resource` on `Billing` with `Detach`
- **THEN** `Billing` is archived in place, explicit `product:` links pointing to `Billing` are removed from its active writable components, and those components remain active in `standalone_components`

#### Scenario: Concurrent child addition rejects stale Cascade snapshot
- **WHEN** a new active component is added under `Billing` after `BlockedByActiveChildren` and the client invokes `archive_product_resource` with the earlier `Cascade(expected_children)` snapshot
- **THEN** the server returns `ChildSetChanged` listing the updated active children and modifies no file

### Requirement: In-place product authoring studio
WHILE a user creates or edits a product, suite, or component in `Products`, the UI SHALL render an in-place studio with a `Form | OKF Markdown` toggle, live validation footer, and structured inputs for identity, lifecycle, charter, requirements, connections, and custom `x-*` attributes. WHEN creating a resource, the studio SHALL present a grouped `Bundle directory` selector (`Existing bundles`, `Canonical locations`, `Custom path…`) defaulting zero-bundle workspaces to `kb`.

#### Scenario: Zero-bundle studio defaults to canonical kb and shows grouped bundle picker
- **WHEN** a user opens `+ New -> New Product` in a repository with zero OKF bundles and enters title `Eventing Scala`
- **THEN** the studio defaults bundle directory to `kb`, defaults document path to `/products/eventing-scala/product.md`, and displays the grouped `Bundle directory` picker with `Canonical locations` (`kb`, `kb/eventing-scala`, `docs/kb`) and `Custom path…`

#### Scenario: Toggle from Form to OKF Markdown displays server preview
- **WHEN** a user edits a product in the in-place studio and clicks `OKF Markdown`
- **THEN** the UI invokes `preview_product_draft` and displays the lossless Markdown source and any `ProductProfile` findings in the studio

#### Scenario: Reserved custom attribute key blocks save in studio
- **WHEN** a user adds a custom attribute with key `owner` in the studio
- **THEN** the validation footer flags the reserved-key collision and disables the Save button until fixed

### Requirement: Archive and recycle bin views
WHILE `Archive` is selected in the `Products` sidebar, the UI SHALL list all archived suites, products, and components and SHALL provide read-only detail inspection with `Restore to active` and `Move to bin` actions. WHILE `Recycle bin` is selected, the UI SHALL list all trashed entries with `Restore`, two-step inline `Delete permanently`, and two-step `Empty bin` confirmations.

#### Scenario: Permanent delete requires two-step confirmation
- **WHEN** a user clicks `Delete permanently` on a recycle bin entry
- **THEN** the UI does not call `purge_product_trash` until the user confirms `Delete file`, and clicking `Cancel` aborts without deleting

#### Scenario: Archiving a suite with active members prompts for child policy
- **WHEN** `archive_product_resource` returns `BlockedByActiveChildren` in the UI
- **THEN** the UI shows the active member products and lets the user choose `Archive together`, `Keep children active`, or `Cancel`

### Requirement: Request suggestions in Products Studio
WHILE creating or editing a product, suite or component, the UI SHALL offer Assist form for supported blanks and individually requested replacements, show what will be shared and start a read-only turn only on explicit submission.

#### Scenario: Incomplete create
- **WHEN** the user opens a draft with a blank title, a default lifecycle and a prefilled owner
- **THEN** no assist session or evidence collection begins on open
- **AND** the user can request a title before Save is enabled while the lifecycle and owner stay protected by default

#### Scenario: Intentional replacement
- **WHEN** the user requests a replacement for one existing scalar custom attribute
- **THEN** only that named value becomes eligible among the populated attributes and complex attributes stay protected

### Requirement: Review and accept individual fields
WHEN verified suggestions arrive for the current draft, the UI SHALL present current and proposed values, supporting sources, omissions and findings inline, support keyboard selection and dismissal, and merge only selected values into the unsaved draft after a successful preview of that selection.

#### Scenario: Review a subset
- **WHEN** the user selects the description, dismisses a proposed owner and confirms
- **THEN** only the description changes after a current successful preview, the owner and other edits remain intact and the user still has to choose Save to persist the draft

#### Scenario: A create title controls automatic placement
- **WHEN** a proposed title changes an automatically derived bundle, bootstrap choice or document path
- **THEN** Studio shows the resulting destination and requires confirmation of the change, preserving every explicit placement choice
- **AND** excluding the title previews the original destination and cannot apply a placement change

#### Scenario: A subset is invalid
- **WHEN** the full candidate passes but the selected subset fails validation or preview is unavailable
- **THEN** no value changes and the UI explains how to revise the selection or retry

#### Scenario: No usable suggestions
- **WHEN** the turn returns no suggestions, needs input, fails or is cancelled
- **THEN** the UI announces the outcome, preserves the draft and provides a way to start again

### Requirement: Protect live edits from late responses
WHEN the workspace, open form, draft revision, binding, selection or pending request changes, the UI SHALL prevent obsolete turns and previews from changing the draft or replacing a newer review.

#### Scenario: Typing while waiting
- **WHEN** the user writes an owner after submission or edits a field while confirming a selection
- **THEN** the delayed reply cannot overwrite any value and a fresh request can use the new draft

#### Scenario: Return to a similar form
- **WHEN** the user switches workspace and returns or closes and reopens the same product
- **THEN** the old result is ineligible even if the visible values match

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

### Requirement: Form assist composer parity
WHILE composing or reviewing Products Studio `Assist form`, the UI SHALL offer `Custom…` model entry with exact model-effort matching, enforce single submission in the reducer, display Claude Code and OpenAI brand marks, disclose retained structural label metadata, submit on `Enter`, `Control+Enter`, or `Command+Enter` outside IME composition, and route `Escape` through global dismissal priority across the panel and inline suggestion controls.

#### Scenario: Custom model entry and exact effort matching
- **WHEN** the selected read-only provider advertises suggested models and the user selects `Custom…` and types an unknown model ID or switches models or refreshes providers
- **THEN** default efforts apply only when no explicit model is selected, exact advertised efforts apply for matching model IDs, unknown custom model IDs offer no effort levels and clear prior effort overrides to default
- **AND** `Run Assist form` stays disabled when `Custom…` is active with a blank trimmed model ID

#### Scenario: Single submission across keyboard and pointer actions
- **WHEN** the user presses `Enter`, `Control+Enter`, or `Command+Enter` outside IME composition or triggers duplicate `SubmitAssistForm` dispatches before start completes
- **THEN** the reducer starts at most one request using the same readiness predicate as the controls
- **AND** `Enter` during IME composition, `Shift+Enter`, `Alt+Enter`, and key repeat do not submit

#### Scenario: Global-priority Escape dismissal and provider brand marks
- **WHEN** the user presses `Escape` from the prompt, custom model input, selector, review bar, inline suggestion control, or terminal notice while no higher-priority overlay is open and no Assist turn is starting or running
- **THEN** only the Assist panel closes, the unsaved product form draft remains intact, and focus returns to the Assist toggle
- **AND** pressing `Escape` during an active start or running turn preserves the cancel control
- **AND** Claude Code and OpenAI choices display their shared brand marks

### Requirement: One product in setup and Studio

WHEN a user chooses a product in setup, the system SHALL support searching and inspecting existing products, reviewing the repository and whole product or component link, revising the choice and skipping without a checkout write.

#### Scenario: Create with Studio

- **WHEN** a user reviews a new product and confirms the files to write
- **THEN** Studio and Linked Data use the same saved workspace document and the user can open it in Studio

#### Scenario: Link only

- **WHEN** a user selects an existing product after inspecting products with equal titles
- **THEN** the saved link identifies the selected source and the checkout stays unchanged

#### Scenario: Legacy links

- **WHEN** setup reads a previous local product
- **THEN** its links and ownership remain available without an automatic conversion or a duplicate product

### Requirement: Index a product on creation

WHEN the server creates a product in a new or existing OKF bundle, the server SHALL include a relative link with the product title and any supplied description in the index, preserve existing index content and avoid duplicate entries.

#### Scenario: First product in a new bundle
- **WHEN** a user creates Moonbase at `/products/moonbase/product.md` with a description and an inline charter in an empty project
- **THEN** the root index has one matching list entry and strict validation with the product profile passes

#### Scenario: Add a product to an existing bundle
- **WHEN** a user creates a product in a bundle with prose and entries for other products
- **THEN** the preview includes the index change and the save keeps the previous content and adds the entry

#### Scenario: Repeat the create request
- **WHEN** the client repeats the same create request
- **THEN** the index still contains one entry for that product

#### Scenario: Review a product without a description
- **WHEN** a user previews and saves a product without a description in guided setup
- **THEN** the saved index matches the reviewed text and contains one link without a description

#### Scenario: The index changes after review
- **WHEN** a different writer edits the index before the user confirms the preview
- **THEN** the server refuses the stale review and keeps the edit

### Requirement: Declared subtypes in the catalog
WHEN a client invokes `list_products`, the server SHALL list each resource of a declared subtype in the place of its built-in ancestor and SHALL give its exact type. The server SHALL give the exact type of products, suites, components, capabilities and requirements documents, also when they are archived. The UI SHALL show the label of the exact type.

#### Scenario: Enterprise suite in the catalog
- **WHEN** a workspace has a document with `type: Enterprise Suite`, a declared subclass of `mc:ProductSuite`
- **THEN** Products lists it with the suites and shows the label `Enterprise Suite`

#### Scenario: Capability and requirements of a declared subtype
- **WHEN** a suite has a requirements document and a capability, each with a type that the workspace declares
- **THEN** the reply gives the exact type of each of them, and the suite still has both

#### Scenario: Archived suite
- **WHEN** a user archives a document with `type: Enterprise Suite`
- **THEN** the archived entry has the kind `Suite` and the exact type `Enterprise Suite`

#### Scenario: Architectural kind of a component
- **WHEN** a component has the declared type `Data Pipeline` and `kind: service`
- **THEN** the reply has the exact type `Data Pipeline` and the component kind `service`

#### Scenario: Worker and in-process executor agree
- **WHEN** the pooled worker executor and the in-process executor read a workspace with declared subtypes
- **THEN** both return the same `WorkspaceProducts` reply

### Requirement: Edits keep the declared type
WHEN a user edits, archives, restores, deletes or recovers a resource of a declared subtype, the server SHALL apply the operation of its built-in ancestor and SHALL leave the `type` value of the document unchanged.

#### Scenario: Edit in Products Studio
- **WHEN** a user changes the owner of a document with `type: Enterprise Suite` in Products Studio and saves it
- **THEN** the file has the new owner and still has `type: Enterprise Suite`

#### Scenario: Recover from the bin
- **WHEN** a user moves that document to the bin and recovers it
- **THEN** the recovered file has the same bytes as before

### Requirement: Project associations

WHEN a person inspects a Project or a Product, the system SHALL resolve current explicit Project links to Products, Product Suites and Components in either direction, using the open RDF model and the same behavior for subclasses. The system SHALL follow Component ownership to a Product or Suite and Suite membership to all member Products, preserve distinct paths and count each Product identity once.

#### Scenario: More than one path

- **WHEN** a synthetic Project links a Suite with two Products and a Component of that Suite and links one of the Products directly
- **THEN** both Products appear once with all paths, and the reverse view shows the Project and the paths without any extra saved link

#### Scenario: Extension and membership change

- **WHEN** a workspace subclass of Product Suite gains or loses a member and setup reopens
- **THEN** the new membership applies to direct and Component paths and to reverse lookup without a new confirmation of the Suite

#### Scenario: Broken graph

- **WHEN** a target is missing, archived, ambiguous, cyclic, empty or has no owner
- **THEN** traversal terminates, reports unresolved links and counts only reachable active Products, without using a display name to repair a link

#### Scenario: Inspect a Suite or Component

- **WHEN** a person inspects a linked Component or Suite with no reachable Products
- **THEN** Linked Projects includes the explicit association even though it gives no completion, and excludes unrelated Projects

#### Scenario: Another checkout

- **WHEN** two checkouts use the same title and document path and access to the selected source is lost
- **THEN** an unavailable source cannot resolve through the other checkout and reveals no restricted details

#### Scenario: Preserve ownership

- **WHEN** the last Project link changes in legacy version 1, 2 or 3 data with an owned Product and a named Component
- **THEN** reopening preserves independent ownership, prior record identity and unrelated choices without binding a label to a Studio document

#### Scenario: Partial membership

- **WHEN** a Suite declares one active member and one missing member
- **THEN** the result includes both the valid path and a diagnostic for the missing member
