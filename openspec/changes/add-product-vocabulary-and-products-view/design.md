# Design

## Context

See [proposal.md](proposal.md) for the problem and scope. These repository facts shape the design:

- `pkgs/rdf/vocabulary.mbt` already projects `Concept`, `Class`, and `Property` terms, `rdfs:subClassOf` / `rdfs:subPropertyOf` as `broader`, and subject-level SHACL constraints (`sh:minLength`, `sh:maxLength`, `sh:pattern`, `sh:datatype`, `sh:message`). Its `local_name` helper splits after `#` or `/`.
- `pkgs/server/core/dictionary.mbt` loads `.mission-control/dictionary/`, dictionary mounts, and available knowledge bundles into `WorkspaceDictionary`, and passes all loaded concepts to `audit_intent_prose` (which feeds into OKF scorecards through `DictionaryProfile`).
- `pkgs/okf/moon.mod` does not depend on `moonrockz/rdf`. Built-in profiles live in sub-packages such as `pkgs/okf/openspec/` and register in `pkgs/okf/packs/settings.mbt` (`BuiltinProfile`), `pkgs/server/core/rule_plans.mbt`, `pkgs/server/core/rule_plan_reply.mbt`, `apps/cli/command/validate.mbt`, and `apps/cli/command/rules.mbt` (`kb profiles list` / `kb profiles show`).
- `pkgs/okf/rules.mbt` enforces OKF v0.3 index rules: subfolder `index.md` files cannot carry frontmatter (`check_subindex_frontmatter`), and root `index.md` files only allow OKF and profile bundle keys (`check_root_index_keys`). OKF also natively allows `x-*` custom frontmatter keys and bundle/project pack vocabularies (`Vocabulary::knows`).
- `pkgs/okf/references.mbt` (`typed_references` / `DocumentRef`) reads scalar text fields and accepts only `/p.md` or `label:/p.md`. It does not read structured YAML mappings (`connections[].target`) or relative `../` links.
- `pkgs/server/core/knowledge.mbt` walks local and mounted OKF bundles with confinement checks and bounded limits (`512` files, depth `16`, `2 MiB` per file), and currently creates synthetic labels `bundle-{idx}` for internal OKF loading while `DomainBundleSource` holds stable location keys (`bundle.location.key()` / `mount:location`).
- `openspec/specs/app/analysis-workers/spec.md` and `checks/baseline/analysis-boundary/check.mbtx` require all workspace-scaling analysis RPCs to dispatch through `AnalysisExecutor` / `on_analysis` in `pkgs/server/operations.mbt`, keeping hub handlers free of direct bundle-loading or rule-plan calls.
- `pkgs/server/core/ui_config.mbt` and `pkgs/contracts/app/ui_config.mbt` resolve and save layered `[ui]` settings across `Global`, `User`, `Project`, `LocalProject`, and environment layers; today `SaveUiConfigRequest.nav_panel` is required and `WorkspaceUiConfig` holds one dock provenance pair.
- `apps/web/diagrams/render.mbt` and `apps/web/diagrams/view.mbt` render Mermaid `flowchart` diagrams to pure SVG (`@diagrams_mermaid.render_svg`, verified on `diagrams-mermaid@0.6.0` for nested subgraphs, edges to subgraphs, empty subgraphs, and edge labels) with zoom, pan, fullscreen overlay, and theme-aware node coloring.
- `apps/web/chrome/list_column.mbt` and `apps/web/chrome/strip.mbt` currently map `StripItem::Products` to `NotReady(Products)`. `apps/web/state/palette.mbt` builds `@` symbol actions directly from `dict.concepts`.

## Goals / Non-Goals

**Goals:**

- One intrinsic RDF vocabulary (`mc:` at `<urn:mc:vocab#>`) loaded through the same `@rdf` parser and term projection as workspace dictionaries.
- One display setting (`[ui.dictionary] show_intrinsic`, default `false`) with independent save and dedicated provenance, shared by Knowledge → Data Dictionary, Settings → Data Dictionary, and Command Palette `@` search, without disabling server-side intrinsic definitions or polluting Prose Term Audit.
- One built-in OKF `ProductProfile` (opt-in for workspace scorecards via `uses`, selectable via `--use product` and listed by `kb profiles list`), supporting inline `## Charter` sections, linked/sibling `type: Charter` docs, `type: Product Suite`, semantic/CalVer/date/custom versioning with `versioning_strategy`, portable `PathRef` links (including relative `../` and cross-bundle links), structured connections, open custom attributes, and single-owner folder containment.
- One `list_products` contract operation routed through `AnalysisExecutor` / `on_analysis` inside the supervised worker pool and shared by the `Products` strip view (including Landscape Graph and Product Graph) and `mission-control product list`.

**Non-Goals:**

- Replacing blank-node SHACL evaluation in `moonrockz/rdf`. Structural rules run in `ProductProfile`.
- Hardcoding vendor-specific subscription or licensing fields in the core schema; teams model those via `x-*` keys, OKF pack vocabularies, and RDF subclasses of `mc:ProductSuite`.
- Inferring components from `pkgs/` or `apps/` directories. Only declared `type: Component` resources count.
- Persisting product definitions in a database or JSON store outside knowledge bundles.

## Decisions

Follow one worked example through every stage. A team declares a product suite `kb/office/suite.md` (`type: Product Suite`, `version: "365"`, `x-subscription: "Office 365"`, `x-license-tier: "enterprise"`, inline `## Charter`) containing member product `kb/office/billing/product.md` (`type: Product`, `versioning_strategy: semver`, `version: "2.1.0"`, inline `## Charter`), versioned requirements `kb/office/billing/requirements/v2.md` (`type: Requirements`, `version: "2.1.0"`, `date: "2026-12-09"`), and two components `ledger/component.md` and `api/component.md` where `api` declares a `connections` entry (`target: ../ledger/component.md`, `relation: calls`, `protocol: gRPC`). The team inspects `mc:ProductSuite` and `mc:Connection` in Data Dictionary, validates with `kb validate --use product`, runs `mission-control product list`, and explores the Landscape Graph and Billing's Component Graph in `Products`.

#### Product and dictionary data flow

```mermaid
flowchart LR
  subgraph Intrinsic
    TTL["Embedded mc: Turtle (urn:mc:vocab#)"]
  end
  subgraph Workspace
    RDF["Local, mounted, and bundle RDF"]
    KB["Local and mounted OKF bundles"]
    CFG["Layered mission-control.toml"]
  end
  TTL --> DICT["list_workspace_dictionary (worker)"]
  RDF --> DICT
  RDF --> AUDIT["audit_intent_prose (non-Intrinsic only)"]
  CFG --> UICFG["get_ui_config / save_ui_config"]
  KB --> PROF["ProductProfile (moonrockz/okf/product)"]
  PROF --> VAL["kb validate --use product"]
  PROF --> PROD["list_products (AnalysisExecutor / worker)"]
  DICT --> WEB["Web UI: Dictionary & @ Palette"]
  UICFG --> WEB
  PROD --> WEBPROD["Web UI: Products & Graphs"]
  PROD --> CLIPROD["CLI: mission-control product list"]
```

As shown in [Product and dictionary data flow](#product-and-dictionary-data-flow), workspace-scaling dictionary and product derivation both execute behind `AnalysisExecutor` so the SignalR hub never stalls on bundle I/O.

### VOC-1. Embedded `mc:` Turtle graph in server core

The intrinsic vocabulary lives as a read-only embedded Turtle document in `pkgs/server/core/intrinsic_vocabulary.mbt` using namespace `<urn:mc:vocab#>` (`mc:`), aligned with `dcterms:` (`http://purl.org/dc/terms/`), `rdfs:`, `owl:`, `skos:`, and `sh:`. Using `<urn:mc:vocab#>` matches existing Mission Control URNs (`urn:mc:res:`, `urn:mc:dict:local`, `urn:mc:src:`), avoids coupling to an HTTP domain, and yields clean `#`-split local names (`mc:ProductSuite` → `ProductSuite`) in `pkgs/rdf/vocabulary.mbt`.

The initial Turtle defines eight classes (`mc:Resource`, `mc:KnowledgeBundle`, `mc:Product`, `mc:ProductSuite` as `rdfs:subClassOf mc:Product`, `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`, `mc:Connection`) and seventeen properties and relations (`mc:version`, `mc:versioningStrategy`, `mc:lifecycle`, `mc:owner`, `mc:repository`, `mc:componentKind`, `mc:date`, `mc:hasCharter`, `mc:partOfProduct`, `mc:partOfSuite`, `mc:hasMemberProduct`, `mc:hasRequirements`, `mc:dependsOn`, `mc:hasConnection`, `mc:connectionTarget`, `mc:connectionRelation`, `mc:connectionProtocol`), with standard `rdfs:subPropertyOf` alignments (`dcterms:creator`, `dcterms:source`, `dcterms:type`, `dcterms:date`, `dcterms:isPartOf`, `dcterms:hasPart`, `dcterms:references`, `dcterms:requires`, `dcterms:relation`).

`inspect_workspace_dictionary` parses this embedded Turtle through `@rdf.parse_turtle` and `@rdf.extract_vocabulary_terms` into named graph `urn:mc:dict:intrinsic` (`ReadOnly`, origin `Intrinsic`). Serializers add `("dcterms", ...)` and `("mc", ...)` to dictionary prefixes so Turtle and JSON-LD views stay readable.

Alternatives: hand-building `WireDictionaryConcept` structs in MoonBit (duplicates RDF serialization and breaks Turtle/JSON-LD parity), or putting the vocabulary in `moonrockz/okf` (would force a new dependency from `moonrockz/okf` on `moonrockz/rdf`).

### VOC-2. Typed graph origin and Prose Term Audit exclusion

`pkgs/contracts/app/dictionary.mbt` adds a discriminated union `DictionaryGraphOrigin` (`Local | Mount | Bundle | Intrinsic`, wire names `local`, `mount`, `bundle`, `intrinsic`) to both `WireDictionaryGraph` and `WireDictionaryConcept`. Decoding JSON from an older server that omits `origin` infers `Intrinsic` for `urn:mc:dict:intrinsic`, `Local` for `urn:mc:dict:local`, `Mount` for `urn:mc:dict:mount:*`, and `Bundle` otherwise.

`audit_intent_prose` in `pkgs/server/core/dictionary.mbt` skips concepts whose `origin` is `Intrinsic`. This guarantees that built-in metamodel labels never create Prose Term Audit findings or scorecard deductions in user workspaces.

### CFG-1. Section-independent `[ui.dictionary] show_intrinsic` setting and provenance

`pkgs/contracts/app/ui_config.mbt` adds:
- `DictionaryDisplayConfig` (`show_intrinsic : Bool`, default `false`) and `PartialDictionaryDisplayConfig` (`show_intrinsic : Bool?`).
- `WorkspaceUiConfig` gains `dictionary : DictionaryDisplayConfig`, `dictionary_source_kind : UiConfigSourceKind`, and `dictionary_source_origin : ConfigOrigin?` (independent from dock `source_kind` / `source_origin`; legacy JSON omitting `dictionary` decodes to `show_intrinsic = false`, `Default`, `None`).
- `UiConfigScopeInfo` gains `configured_dictionary : PartialDictionaryDisplayConfig?`.
- `SaveUiConfigRequest` makes `nav_panel : NavPanelPlacement?`, `panels : PanelDockConfig?`, and `dictionary : PartialDictionaryDisplayConfig?` optional (requiring at least one section to save). Saving a request with only `dictionary` updates ONLY `[ui.dictionary]` (`show_intrinsic = true|false`) in the target TOML file without writing `ui.nav_panel` or `[ui.panels]`. Existing callers sending `nav_panel` / `panels` keep full backward compatibility.

`pkgs/server/core/ui_config.mbt` resolves `[ui.dictionary] show_intrinsic` across `GlobalFile`, `UserFile`, `ProjectFile`, `LocalProjectFile`, and environment override `MISSION_CONTROL__UI__DICTIONARY__SHOW_INTRINSIC`, tracking its exact provenance layer independently from `[ui.panels]`.

In the web UI, the quick `Show intrinsic` toggle in Knowledge → Data Dictionary saves to `LocalProject` when the active workspace has a writable local scope, and falls back to `User` otherwise.

### OKF-1. Built-in `ProductProfile`, portable links, containment, suites, versioning, and connections

A new pure sub-package `pkgs/okf/product/` (`moonrockz/okf/product`) implements `@okf.Profile` with name `"product"` and registers as `BuiltinProfile::Product` in `pkgs/okf/packs/settings.mbt`.

- **Activation:** `ProductProfile` is **opt-in** via `uses` for workspace scorecards and `mission-control kb validate --use product`. Workspaces that do not opt in see zero changes to `frontmatter-unknown-key` or existing scorecard scores. `mission-control kb profiles list` and `mission-control kb profiles show product` expose it via `apps/cli/command/rules.mbt`.
- **Vocabulary:** declares `lifecycle`, `owner`, `version`, `versioning_strategy`, `charter`, `product`, `products`, `suite`, `component`, `kind`, `depends_on`, `connections`, `requirements`, `date`, and `repository`.
- **Portable path resolution (`PathRef` semantics):** `ProductProfile` resolves `charter`, `product`, `products`, `suite`, `component`, `depends_on`, `requirements`, and structured `connections[].target` directly inside the profile (not via scalar-only `DocumentRef` / `typed_references`):
  - Paths starting with `/` resolve from the current bundle root (e.g. `/charter.md`).
  - Relative paths (`ledger/component.md`, `../ledger/component.md`) resolve relative to the source document's folder, including traversing across sibling bundles when bundles share a workspace root (using normalized workspace-relative paths, never synthetic `bundle-{idx}` labels).
  - Explicit `bundle-label:/path.md` links also resolve against stable bundle labels when provided.
- **Folder and bundle containment scoping:**
  - Scope anchors on concept documents (`type: Product`, `type: Product Suite`, `type: Component`) rather than `index.md` (OKF v0.3 forbids sub-index frontmatter).
  - A folder `D` (including bundle root `""`) establishes a single-owner scope ONLY when `D` contains **exactly one** owner document among `{Product, Product Suite, Component}` (not two products, not two components, and not a mixed `Product` + `Component` pair at the same folder level).
  - Inside a single-owner `Product` / `Product Suite` folder `D`: nested `Product` attaches as a suite member; nested `Component` attaches to that product; nested `Requirements` attaches to that product unless a deeper single-owner `Component` subfolder owns it.
  - Inside a single-owner `Component` folder `C`: nested `Requirements` attaches to that component.
  - Mixed folders (e.g., `Product` and `Component` in the same folder) or multi-owner folders establish NO implicit scope for same-folder `Requirements` or sibling `Charter` documents — explicit links are required.
  - Explicit `suite`, `products`, `product`, `component`, `requirements`, and `charter` links always override folder containment.
- **Charter resolution (symmetric for `Product`, `Product Suite`, and `Component`):**
  1. Explicit `charter:` frontmatter must resolve to a non-empty `type: Charter` document.
  2. Otherwise, a non-empty `## Charter` heading section in the document body satisfies the charter (`CharterSource::InlineSection`).
  3. Otherwise, a sole non-empty sibling `type: Charter` document in a single-owner folder binds as the charter (`CharterSource::LinkedDocument`).
  4. Otherwise, validation emits `product-missing-charter` or `component-missing-charter` (`Error`).
- **Versioning strategies:** `versioning_strategy` accepts `semver`, `calver`, `date`, or any custom string. When `semver`, `calver`, or `date` is set on a document, `version` is checked against that format (`MAJOR.MINOR.PATCH[-pre][+build]` for `semver`; `YYYY.MM` or `YYYY.0M.PATCH` with optional valid `-pre`/`+build` for `calver`; `YYYY-MM-DD` or `YYYY-MM` for `date`), emitting `version-strategy-mismatch` (`Warning`) on mismatch.
- **Relations:** emits typed OKF links for `charter`, `product`, `products`, `suite`, `component`, `depends_on`, `connections[].target`, and `requirements`.
- **Rules (`product` rule set):**
  - `product-missing-charter` (`Error`), `component-missing-charter` (`Error`), `charter-empty` (`Error`)
  - `component-missing-product` (`Warning` — so component-only bundles validate with exit code 0 without `--strict`, and fail under `--strict`)
  - `charter-recommended-section` (`Info`): omitted `Why it exists`, `Who it serves`, or `What it does not do`
  - `version-strategy-mismatch` (`Warning`), `requirements-invalid-date` (`Warning`), `product-invalid-requirement` (`Warning`)
  - `product-invalid-suite` (`Warning`): broken `suite`/`products` target or cyclic suite membership
  - `connection-invalid-target` (`Warning`): broken or non-product/non-component target in `depends_on` or `connections`

### PRD-1. Contract of `list_products`, analysis-worker boundary, and projection

```text
list_products : Command[WorkspaceRef, WorkspaceProducts]

WorkspaceProducts     = Available(ProductsReport) | Unavailable(String)
ProductsReport        = { workspace : WorkspaceId,
                          products : ReadOnlyArray[DeclaredProduct],
                          standalone_components : ReadOnlyArray[DeclaredComponent],
                          findings : ReadOnlyArray[ProductFinding],
                          problems : ReadOnlyArray[String] }
ProductKind           = Product | Suite
VersioningStrategy    = SemVer | CalVer | DateBased | Custom(String)
ProductRef            = { title, bundle_label, document_path }
ResourceAttribute     = { key : String, value : String }
ConnectionTargetKind  = Product | Component | Unresolved
ResourceConnection    = { target_title : String, target_bundle : String,
                          target_path : String, target_kind : ConnectionTargetKind,
                          relation : String, protocol : String?,
                          description : String? }
DeclaredProduct       = { kind : ProductKind, title, description, bundle_label,
                          document_path, access : SourceAccess,
                          version : String?, versioning_strategy : VersioningStrategy?,
                          lifecycle : ProductLifecycle?, owner : String?,
                          repositories : ReadOnlyArray[String],
                          tags : ReadOnlyArray[String],
                          suite : ProductRef?,
                          member_products : ReadOnlyArray[ProductRef],
                          attributes : ReadOnlyArray[ResourceAttribute],
                          charter : CharterStatus,
                          requirements : ReadOnlyArray[ProductRequirementDoc],
                          connections : ReadOnlyArray[ResourceConnection],
                          components : ReadOnlyArray[DeclaredComponent],
                          problem_count : Int32 }
DeclaredComponent     = { title, description, bundle_label, document_path,
                          access : SourceAccess, kind : String?,
                          version : String?, versioning_strategy : VersioningStrategy?,
                          lifecycle : ProductLifecycle?, owner : String?,
                          repositories : ReadOnlyArray[String],
                          attributes : ReadOnlyArray[ResourceAttribute],
                          charter : CharterStatus,
                          requirements : ReadOnlyArray[ProductRequirementDoc],
                          connections : ReadOnlyArray[ResourceConnection],
                          problem_count : Int32 }
ProductRequirementDoc = { title, bundle_label, document_path,
                          version : String?, date : String?, status : String? }
CharterSource         = InlineSection | LinkedDocument(bundle_label~ : String, document_path~ : String)
CharterStatus         = Present(CharterSummary) | Missing
CharterSummary        = { source : CharterSource, title : String, body : String,
                          why_it_exists : String?, who_it_serves : String?,
                          what_it_does_not_do : String? }
ProductLifecycle      = Experimental | Active | Deprecated | Custom(String)
ProductFindingSeverity = Error | Warning | Info
ProductFinding        = { rule : String, severity : ProductFindingSeverity, bundle_label : String,
                          document_path : String, message : String }
```

**Stable bundle identity:** `bundle_label` is always the stable location key of the bundle (`bundle.location.key()` for in-tree bundles such as `kb/billing`, or `"{mount_name}:{bundle.location.key()}"` for mounted bundles) — never order-dependent `bundle-{idx}`.

**Custom `attributes` encoding:** Every frontmatter key other than OKF built-in concept keys (`type`, `title`, `description`, `tags`, `status`, `related`, `aliases`, `created`, `updated`, `stale_after`, `sources`) and `ProductProfile` core keys (`lifecycle`, `owner`, `version`, `versioning_strategy`, `charter`, `product`, `products`, `suite`, `component`, `kind`, `depends_on`, `connections`, `requirements`, `date`, `repository`) is emitted in `attributes` — covering `x-*` and any custom/pack-declared keys. Scalar YAML values serialize as their string text; `Seq` and `Mapping` YAML values serialize deterministically as compact JSON strings (with sorted object keys).

**Transitive total orders in `pkgs/contracts/app/products.mbt`:**
- `DeclaredProduct::compare`: `title`, then `bundle_label`, then `document_path`.
- `DeclaredComponent::compare`: `title`, then `bundle_label`, then `document_path`.
- `ProductRequirementDoc::compare`:
  1. Date class: class 0 = valid ISO date (`YYYY-MM-DD` or `YYYY-MM`), ordered descending; class 1 = invalid date string or `None` (sorted by raw text descending within class 1, `Some` before `None`).
  2. Version class: class 0 = SemVer-parsable string, ordered by numeric `(major, minor, patch)` descending and SemVer prerelease precedence; class 1 = non-SemVer string, ordered code-point descending; class 2 = `None`.
  3. Tie-breakers: `title`, then `bundle_label`, then `document_path`.
  Because every comparison orders disjoint classes first and uses a strict total order inside each class, transitivity holds unconditionally across mixed SemVer/non-SemVer and valid/invalid dates.
- `ResourceConnection::compare`: `target_title`, then `relation`, then `protocol`, then `target_bundle`, then `target_path`.
- `ResourceAttribute::compare`: `key` in code-point order.

**Hub/worker analysis boundary (`app/analysis-workers`):**
- `inspect_workspace_products` in `pkgs/server/core/products.mbt` reuses the bounded, symlink-confined bundle Markdown loader from `pkgs/server/core/knowledge.mbt` (with workspace-relative bundle paths preserved for cross-bundle `PathRef` resolution), runs `ProductProfile` validation, and filters findings through the workspace's `PolicyLayer` severities and disabled rules.
- `pkgs/server/core/worker_protocol.mbt`, `pkgs/server/analysis_executor.mbt`, `pkgs/server/worker_driver.mbt`, `pkgs/server/worker_pool.mbt`, and `pkgs/server/operations.mbt` add `WorkerOp::ListProducts` and `AnalysisExecutor::list_products` and register `@app.list_products` via `on_analysis`.
- `checks/baseline/analysis-boundary/check.mbtx` adds `inspect_workspace_products(` to forbidden hub calls and `@app.list_products` to the eight required `on_analysis` routes.

### CLI-1. `mission-control product list` and `product` JSONL record

`pkgs/contracts/contract.mbt` adds the `Product` noun with verb `List` (`product list`, Proton ID `mission-control.product.list`). `apps/cli/request` parses `product list [<project>]`. `apps/cli/command/product.mbt` resolves the project, calls `list_products` on the project's default workspace, and renders:

- Text table with columns `NAME`, `KIND`, `VERSION`, `LIFECYCLE`, `OWNER`, `COMPONENTS`, `REQS`, `CHARTER`, `PROBLEMS`, `BUNDLE` listing declared products/suites (`product` / `suite`) followed by standalone components (`component`), or `"No products declared."` when both lists are empty.
- JSONL lines using `Record::Product` (key `product`, version `0.1.0`) with `kind` = `"product"`, `"suite"`, or `"component"`, validated against `apps/cli/schemas/product/0.1.json`.

### UI-1. Dictionary intrinsic toggle, Settings tab, and `@` palette filter

- `apps/web/state/shell_types.mbt` adds `SettingsTab::Dictionary` (`Data Dictionary`) in the Settings rail.
- `apps/web/settings/view.mbt` renders the `Data Dictionary` tab with `Show intrinsic concepts`, scope selector (`Local Project`, `User`, `Global`), and dedicated dictionary provenance (`dictionary_source_kind` / `dictionary_source_origin`).
- `apps/web/knowledge/dictionary.mbt` hides `origin == Intrinsic` while `!model.show_intrinsic_concepts()` and provides a quick `Show intrinsic (N)` toggle in the graph bar and empty state that sends a dictionary-only `SaveUiConfigRequest` to `LocalProject` (when writable) or `User`.
- `apps/web/state/palette.mbt` (`Model::symbol_actions`) filters out `origin == Intrinsic` concepts while `!self.show_intrinsic_concepts()`.

### UI-2. Real `Products` strip view and interactive relationship graphs

- `apps/web/state/products.mbt` adds `ProductsLoad`, `ProductsSelection` (`LandscapeGraph | SelectedProduct(bundle_label, document_path) | SelectedStandaloneComponent(bundle_label, document_path)` keyed by stable `bundle_label`), `ProductDetailTab` (`Overview | Graph`), and `Model::ensure_products`.
- `apps/web/chrome/list_column.mbt` replaces `NotReady(Products)` with `ListColumn::ProductsList(project)` when a project is open (showing `Landscape Graph` first when any product or component exists, then suites/products with nested member indentation, then standalone components) and `ListColumn::Projects` when no project is open.
- `apps/web/products/graph.mbt` (pure Mermaid generator) builds:
  - `landscape_graph_mermaid(report)`: `flowchart LR` with cycle-safe suite subgraphs enclosing member product subgraphs enclosing component nodes, standalone component nodes, and labeled edges (`relation` + optional `(protocol)`).
  - `product_graph_mermaid(report, product)`: `flowchart LR` showing the selected product's (or suite's) components/member products inside its boundary, external connected targets outside the boundary, and labeled interaction edges (`relation`, `protocol`, `description`).
  - Safe deterministic node IDs (`p0`, `c0`, ...) and quoted escaped labels so arbitrary product titles or punctuation never break Mermaid syntax.
- `apps/web/products/view.mbt` (registered in `apps/web/AGENTS.md` layer table) renders:
  - **Landscape Graph** via `@diagrams.diagram_block_view` (zoom, pan, fullscreen overlay) plus an accessible `Connections` table (`From | Relation | Protocol | To | Description`).
  - **Product / Suite / Standalone Component Detail** with an `Overview | Graph` switch.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `<urn:mc:vocab#>` IRIs become a public contract once user `.ttl` files reference them. | Keep the initial set small (8 classes + core properties) and strictly additive in Projects 3–5. |
| Workspace-scaling `list_products` scans could stall the single-threaded hub. | Route `list_products` through `AnalysisExecutor` / `on_analysis` and guard `inspect_workspace_products(` in `checks/baseline/analysis-boundary`. |
| Cyclic suite relationships could infinite-loop subgraph nesting in the Landscape Graph. | `ProductProfile` warns on cycles (`product-invalid-suite`), and `landscape_graph_mermaid` tracks visited suite IDs, falling back to flat `includes` edges on a cycle. |
| Mixed SemVer / non-SemVer versions or invalid dates could break sort transitivity. | `ProductRequirementDoc::compare` partitions disjoint classes first (valid ISO dates before invalid/undated; SemVer before non-SemVer before unversioned), proven by transitivity laws in `tests/products-laws/`. |
| Arbitrary titles or protocols could break generated Mermaid syntax. | `apps/web/products/graph.mbt` uses deterministic synthetic node IDs and quoted/escaped labels, backed by property laws in `tests/web-laws/`. |
| Older servers or saved JSON payloads omit `origin` on dictionary entries or `dictionary` on `WorkspaceUiConfig`. | Decoders treat both fields as optional with safe defaults (`show_intrinsic = false`, `Default` provenance, origin inferred from graph ID). |
| `apps/web/theme/page_css.generated.mbt` and `pkgs/server/ui/bundle.mbt` drift after UI edits. | Run `mise run web:assets` and `mise run web:bundle` and verify with `mise run validate`. |

## Migration Plan

No existing files on disk change format. Workspaces without `type: Product`, `type: Product Suite`, or `type: Component` documents continue working unchanged: `list_products` returns an empty available report, `[ui.dictionary] show_intrinsic` defaults to `false` so existing Data Dictionary views and Prose Term Audit scores stay unchanged, and `ProductProfile` is opt-in for workspace scorecards and `mission-control kb validate --use product`. Rollback is a standard revert.
