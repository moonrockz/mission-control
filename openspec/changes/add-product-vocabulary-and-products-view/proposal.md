# Proposal

## Why

Mission Control models work around projects and Git folders, not products. No vocabulary defines `Product`, `ProductSuite`, `Component`, `Charter`, `RequirementsDocument`, or `Connection`, no validation rule checks charters or version strategies, and the `Products` item of the left strip shows only a placeholder with no way to see how products, suites, and components relate and interact.

For example, when a team writes a knowledge bundle for a product suite (such as `Microsoft Office` with version `365` and custom subscription/tier attributes) or a product with a `## Charter` section, declared components that interact over HTTP/RPC/SQL, and versioned requirements documents, Mission Control does not recognize their fields, does not flag missing charters, and cannot list or graph them in the UI or from the CLI.

This change delivers Project 2 of the five-project product plan (#113, decision 0018): the intrinsic product vocabulary in the Data Dictionary, the OKF `ProductProfile` and its rules, the shared `list_products` operation routed through the supervised analysis workers for the UI and the CLI, and the real `Products` view with relationship and interaction graphs in the left strip.

## What Changes

- **Intrinsic vocabulary in the Data Dictionary:** Ship a read-only embedded Turtle graph (`urn:mc:dict:intrinsic`) with the lean `mc:` ontology (`<urn:mc:vocab#>`) aligned with `dcterms:`, `rdfs:`, `owl:`, and `skos:`. The initial terms define `mc:Resource`, `mc:KnowledgeBundle`, `mc:Product`, `mc:ProductSuite` (`subClassOf mc:Product`), `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`, and `mc:Connection`, plus their standard identifying properties and relations. Users can extend these classes and properties in their own RDF files and attach custom attributes.
- **Data Dictionary display setting and audit exclusion:** Tag each dictionary graph with a typed origin (`Local`, `Mount`, `Bundle`, `Intrinsic`). Add `[ui.dictionary] show_intrinsic` (default `false`) and dedicated dictionary config provenance to the layered UI configuration (`get_ui_config` / `save_ui_config`), allowing `[ui.dictionary]` to save independently without overwriting layout keys. Add a `Data Dictionary` tab in Settings and a quick toggle in the Data Dictionary graph bar. While `show_intrinsic` is `false`, hide intrinsic terms from the Data Dictionary list and from `@` symbol search in the Command Palette. Always load the intrinsic graph on the server, and exclude intrinsic concepts from Prose Term Audit.
- **Built-in OKF `ProductProfile`:** Add a pure `moonrockz/okf/product` profile (built-in name `product`, opt-in for workspace scorecards via `uses`, confirming proposals 0014, 0015, and 0016) that recognizes `type: Product`, `type: Product Suite`, `type: Component`, `type: Charter`, and `type: Requirements` documents and their frontmatter keys. Support `PathRef` links (`/` from bundle root and relative `../` paths across bundles) plus whole-bundle or subfolder single-owner containment, inline `## Charter` sections or linked/sibling `type: Charter` documents (with advisory recommended sub-sections), semantic/CalVer/date/custom versioning with optional `versioning_strategy` checks, suite membership (with cycle checks), `Warning`-severity `component-missing-product` so standalone component bundles validate cleanly without `--strict`, and typed component/product connections.
- **Shared `list_products` command inside the analysis boundary and CLI `product list`:** Add `list_products` to the contracts and route it through `AnalysisExecutor` / `on_analysis` in the supervised worker pool (updating `checks/baseline/analysis-boundary`). Project declared products, suites, member products, declared and standalone components, charters, versioned requirements, typed connections, open custom frontmatter attributes (all non-OKF, non-core keys such as `x-*` and pack-declared keys, with canonical JSON encoding for non-scalar values), and policy-filtered validation findings using stable bundle location keys. Add `mission-control product list [<project>]` to the CLI with text table output and JSONL `product` records (`product/0.1` schema, covering `product`, `suite`, and standalone `component`).
- **Real `Products` strip view with relationship and interaction graphs:** Replace the `Products` placeholder in the left strip (`app/workspace-shell`). The list column starts with **Landscape Graph** followed by declared suites, products, and standalone components. The main area renders the interactive Landscape Graph (Mermaid flowchart via `@diagrams.diagram_block_view`) and, for any selected product, suite, or standalone component, an `Overview` / `Graph` view with metadata, version/strategy, custom attributes, charter, versioned requirements, member products/components, component interaction graph, and an accessible Connections table.

## Out of scope

- Authoring Mission Control's own charter and declaring its components in `kb/mission-control/`. That bundle lives on `docs/product-knowledge-bundle`, and its charter text is an open owner question (`the-charter-of-mission-control.md`).
- Vendor-specific licensing fields (such as subscription SKU or tier) in the intrinsic core; teams declare those through `x-*` frontmatter keys, OKF pack vocabularies, and RDF subclasses of `mc:ProductSuite` or `mc:Product`.
- Workflow, Stage, Run, Trigger, and Improvement Loop concepts in the intrinsic vocabulary. Those arrive with Projects 3, 4, and 5 (decision 0018).
- Grouping runs on Home by product or by stage. That belongs to Projects 2–3 follow-up once declared workflows and product links to runs exist.
- Repository bundle links (remote Git fetch for external product bundles). Only in-tree bundles and folder mounts are supported here (proposal 0017).
- Full blank-node SHACL `sh:NodeShape` evaluation in `moonrockz/rdf`. Structural and charter rules run through OKF `ProductProfile` rules.
- The other strip placeholders (`Agents`, `Process`), Home persona views, and the Account palette action. Those belong to a separate change.

## Capabilities

### New Capabilities
- `okf/product`: The built-in OKF `ProductProfile` for `Product`, `Product Suite`, `Component`, `Charter`, and `Requirements` resources, folder containment scoping, versioning strategies, suite relationships, component connections, and validation rules.
- `app/products`: Server projection of declared products, suites, components, standalone components, charters, versioned requirements, connections, and custom attributes (`list_products`), and the `Products` strip view (list column, Landscape Graph, Product detail, and component interaction graph) in the web UI.
- `cli/product`: The `mission-control product list [<project>]` command in text and JSONL formats.

### Modified Capabilities
- `app/data-dictionary`: Intrinsic `mc:` vocabulary graph (`urn:mc:dict:intrinsic`) with typed graph origin, `[ui.dictionary] show_intrinsic` setting (default `false`) with independent save and provenance, and exclusion of intrinsic terms from Prose Term Audit.
- `app/command-palette`: `@` symbol search obeys `show_intrinsic` so hidden intrinsic terms do not appear in symbol results.
- `app/workspace-shell`: "Strip items open views" routes `Products` to the `Products` view and keeps the placeholder only for `Agents` and `Process`.
- `app/analysis-workers`: "Hub and worker analysis boundary" includes `list_products` as the eighth workspace-scaling analysis RPC routed through `AnalysisExecutor` and guarded by `checks/baseline/analysis-boundary`.
- `contracts/commands`: New `list_products` command, product reply types, independent dictionary config save/provenance, and `product` noun (`product list`, Proton ID `mission-control.product.list`) alongside `run` in "Command tree".
- `cli/jsonl-output`: New `product` record type and `product/0.1` JSON Schema (covering `product`, `suite`, and standalone `component`).
- `cli/kb-validate`: Built-in `product` profile selectable via `--use product`.
- `cli/kb-rules`: "Profile list" includes the built-in `product` profile in `mission-control kb profiles list` and `mission-control kb profiles show product`.

## Tracking

- Programme issue: #113 (Project 2 of 5, decision 0018).
- Product decisions: 0004, 0008, 0009, 0014, 0015, 0016, 0018, 0020 in `kb/mission-control/decisions/` on `docs/product-knowledge-bundle`.
- Delivery flow: standard flow on branch `feat/shell-home-next`, confirmed by the owner after the adversarial review (P3-5).
- Adversarial review: reviewed on `51f27921` by Claude Opus 5.5 (1 P1, 7 P2, 6 P3 findings folded into this revision before task 1.1).

## Impact

Published modules:

- `moonrockz/okf`: New pure sub-package `moonrockz/okf/product` (`ProductProfile`), and `BuiltinProfile::Product` in `moonrockz/okf/packs`.
- `moonrockz/mission-control-contracts`: `DictionaryGraphOrigin`, `[ui.dictionary]` fields, section-independent `SaveUiConfigRequest`, dictionary provenance in `ui_config.mbt`, `list_products` command and product/suite/connection/attribute reply types in `pkgs/contracts/app/products.mbt`, and `Product(List)` in `pkgs/contracts/contract.mbt`.
- `moonrockz/mission-control-server`: Embedded intrinsic `mc:` Turtle vocabulary graph (`urn:mc:dict:intrinsic`), Prose Term Audit filtering by graph origin, `[ui.dictionary] show_intrinsic` layered config resolution and independent TOML upsert, `ProductProfile` opt-in wiring in rule plans and scorecards, pure product projection (`inspect_workspace_products`) routed through `AnalysisExecutor` / `WorkerOp` / `on_analysis`, and `checks/baseline/analysis-boundary` update.
- `moonrockz/mission-control-cli`: `product list` command, `product` JSONL record and `apps/cli/schemas/product/0.1.json`, and `--use product` / `kb profiles list` / `kb profiles show product` registration.
- `moonrockz/mission-control-web`: Settings → Data Dictionary tab, `Show intrinsic` quick toggle in Knowledge → Data Dictionary, `@` palette symbol filtering, `Products` list column, Landscape Graph, Product detail and component interaction graph views, `apps/web/AGENTS.md` layer table update, and regenerated `pkgs/server/ui/bundle.mbt`.
