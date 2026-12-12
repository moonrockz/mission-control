# Proposal

## Why

Mission Control's `Products` view and `mission-control product list` are currently read-only (`add-product-vocabulary-and-products-view`, #116). Teams must edit OKF Markdown files by hand to create or update a product, product suite, or component, link charters and requirements documents, declare connections, or retire an old resource; workspaces without an OKF bundle yet (such as polyglot repositories tracked in #148) show only an empty instruction state with no guided path to start.

Adding full in-place product authoring with lossless OKF patching, zero-bundle bootstrapping, Git-committed Archive records, a local recoverable Recycle Bin, and CLI parity lets teams manage their product catalog directly from the `Products` workbench and the command line while keeping OKF Markdown files as the single source of truth.

## What Changes

- **Lossless OKF Markdown section and structured-list editing (`moonrockz/okf/edit`, `moonrockz/okf/product`):**
  - Add pure, byte-preserving Markdown heading section upsert (`upsert_section`) and structured YAML sequence-of-mappings formatting (`RawYaml::mapping_list`) to `moonrockz/okf/edit`, preserving line endings (LF or CRLF), comments, key order, and unrelated body sections.
  - Extend `ProductProfile` vocabulary with `archived`, `archived_at`, and `archived_note`, and treat documents with `archived: true` as read-only historical records excluded from active `ProductProfile` gate checks and single-owner folder containment.
  - Add pure product document builders and lossless patchers in `moonrockz/okf/product` that emit portable relative or bundle-root `PathRef` links (never synthetic bundle labels), validate custom attribute keys against reserved OKF and `ProductProfile` keys, and scaffold `type: Charter` and `type: Requirements` documents.
- **Shared authoring and lifecycle contracts (`moonrockz/mission-control-contracts`):**
  - Extend `ProductsReport` (backward-compatibly with optional fields defaulting on decode) with `archived_products`, `archived_components`, `trashed_items`, `writable_bundles`, and per-document raw byte fingerprints (`document_fingerprint`) for optimistic concurrency.
  - Add typed app RPC commands: `preview_product_draft`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, and `purge_product_trash`, all using constructor-wrapper JSON union encoding.
  - Extend `ProductCommand` with `create`, `update`, `archive`, `restore`, `bin`, `trash`, and `purge`.
- **Workspace-confined authoring, zero-bundle bootstrap, Archive, and Recycle Bin in the server (`moonrockz/mission-control-server`):**
  - Execute product create and update writes under a workspace lock with `expected_fingerprint` optimistic concurrency checks, symlink-free segment-by-segment confinement inside local writable workspace bundles, and atomic temp-file writes, invalidating workspace analysis caches on commit.
  - Support zero-bundle bootstrapping: when a target local bundle directory does not yet contain an OKF `index.md`, scaffold a minimal valid OKF v0.3 `index.md` (`okf_version: "0.3"`) so `okf-scan` discovers the new bundle automatically.
  - Implement Git-committed **Archive** as an in-place frontmatter transition (`archived: true`, `archived_at`, optional `archived_note`), preserving the file path, relative links, and `.mission-control/resources.jsonl` comment identity, while excluding archived resources from active catalogs, Landscape Graph, and active gates.
  - Implement a local, gitignored **Recycle Bin** under `.mission-control/trash/` (with `.mission-control/.gitignore` ignoring `trash/` and a versioned `.mission-control/trash/manifest.json` storing original workspace-relative paths and moved payloads), enforcing strict symlink, junction, and path-traversal containment, supporting single-item restore, confirmed single-item permanent deletion, and confirmed bin emptying via `remove_tree`.
  - Enforce safe child handling when archiving or binning a `Product Suite` with active member products or a `Product` with active components: refuse by default with a typed list of active children unless the caller explicitly selects `Cascade` or `Detach`.
- **In-place Products Authoring Studio, Archive, and Recycle Bin in the web UI (`moonrockz/mission-control-web`):**
  - Upgrade the `Products` left sidebar with search and kind filters (`All`, `Suites`, `Products`, `Components`), validation indicators, and utility navigation to **Archive** and **Recycle bin** with counts.
  - Add a `+ New` menu (**New Product**, **New Product Suite**, **New Component**) and contextual triggers (`+ New member product`, `+ Add component`, `Write charter`, `Edit`, `Archive`, `Move to bin`), plus zero-bundle bootstrap actions in the empty state.
  - Add an in-place authoring studio canvas with a live **Form | OKF Markdown** toggle, live validation footer, and full v1 editors for identity & placement, lifecycle & versioning, suite member toggles, inline or linked charter, requirements documents (link existing or scaffold new), connections, and custom attributes (`x-*`).
  - Add read-only **Archive** inspection with `Restore to active` and `Move to bin`, **Recycle bin** management with `Restore`, two-step `Delete permanently`, and two-step `Empty bin`, and an explicit active-children confirmation prompt (`Cascade` or `Detach`) when archiving or binning a parent resource.
- **CLI parity (`moonrockz/mission-control-cli`):**
  - Add `mission-control product create`, `update`, `archive`, `restore`, `bin`, `trash`, and `purge`, plus `--include-archived` on `product list`, backed by the shared server RPC commands with both text and `--format jsonl` output.

Out of scope:

- Authoring, archiving, or binning resources inside `ReadOnly` or external mounted knowledge bases (`SourceAccess::ReadOnly` or `Mount(...)`); v1 mutations apply only to local writable workspace bundles.
- Inferring products or components from build-tool files (`build.sbt`, `Cargo.toml`, `package.json`); build-tool inference remains in #148.
- Moving archived product files into a separate `kb/archive/` directory tree; archive uses in-place `archived: true` frontmatter so multi-product bundles, relative `PathRef` links, and `.mission-control/resources.jsonl` bindings stay intact without path rewriting.
- Automated bulk link refactoring across unrelated Markdown prose documents when a product or component is binned or permanently deleted.
- Adding a database or secondary JSON catalog outside OKF Markdown files for active or archived products.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/editing`: Add lossless Markdown heading section upsert (`upsert_section`) and validated YAML mapping-list block formatting (`RawYaml::mapping_list`) with CRLF normalization.
- `okf/product`: Add `archived`, `archived_at`, and `archived_note` vocabulary and archived-resource exclusion rules to `ProductProfile`, charter preamble extraction, and pure lossless product document builders and patchers.
- `contracts/commands`: Add product authoring and lifecycle CLI verbs (`create`, `update`, `archive`, `restore`, `bin`, `trash`, `purge`) and shared app RPC commands (`preview_product_draft`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, `purge_product_trash`) with backward-compatible `ProductsReport` extensions.
- `app/analysis-workers`: Add `preview_product_draft` (`Interactive` priority) as the 10th `AnalysisExecutor` RPC and register the five product mutations for workspace generation bumping and cache refresh.
- `app/products`: Add workspace-confined authoring with optimistic concurrency, zero-bundle bootstrapping, in-place Git-committed Archive, gitignored `.mission-control/trash/` Recycle Bin, active-children lifecycle policies, and the in-place Products authoring studio UI.
- `cli/product`: Add `product create`, `update`, `archive`, `restore`, `bin`, `trash`, and `purge` commands, `--include-archived` listing, and JSONL output schemas.

## Tracking

- Work branch: `feat/product-authoring-and-lifecycle`
- Builds on: #116 (`add-product-vocabulary-and-products-view`)
- Aligns zero-bundle bootstrapping with: #148
- Reference interactive prototype: `products-module-prototype-v2.html`

## Impact

- Published modules affected:
  - `moonrockz/okf` (`pkgs/okf/edit/`, `pkgs/okf/product/`)
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/contract.mbt`, `pkgs/contracts/app/commands.mbt`, `pkgs/contracts/app/products.mbt`, `pkgs/contracts/app/products_authoring.mbt`)
  - `moonrockz/mission-control-server` (`pkgs/server/core/products.mbt`, `pkgs/server/core/products_authoring.mbt`, `pkgs/server/core/worker_routing.mbt`, `pkgs/server/core/worker_protocol.mbt`, `pkgs/server/products_authoring.mbt`, `pkgs/server/products_trash.mbt`, `pkgs/server/operations.mbt`, `pkgs/server/analysis_executor.mbt`, `pkgs/server/ui/bundle.mbt`)
  - `moonrockz/mission-control-web` (`apps/web/state/`, `apps/web/products/`, `apps/web/chrome/`, `apps/web/connection/`, `apps/web/assets/`, `apps/web/theme/`, `apps/web/app.mbt`)
  - `moonrockz/mission-control-cli` (`apps/cli/request/`, `apps/cli/command/product.mbt`, `apps/cli/output/`, `apps/cli/schemas/`)
- Tests, CI, and docs affected:
  - `tests/products-laws/`, `tests/products-acceptance/`, `tests/server-laws/worker_laws_wbtest.mbt`, `tests/web-laws/`, `tests/okf-acceptance/`, `tests/browser/`
  - `.github/actions/smoke-tests/action.yml` (add `pkgs/server/products_*_wbtest.mbt` so Windows and macOS smoke runs verify platform-sensitive filesystem and Recycle Bin invariants)
  - `docs/guides/web-ui.md`, `site/assets/screenshots/` (visible UI update requires paired guide updates and refreshed screenshots)
  - `checks/baseline/analysis-boundary/check.mbtx` (register `@app.preview_product_draft` as the 10th required `on_analysis` route)
