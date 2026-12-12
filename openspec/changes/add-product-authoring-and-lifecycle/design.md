# Design

## Context

See [proposal.md](proposal.md) for the problem and scope. These repository facts shape the design:

- `pkgs/okf/edit/text.mbt` already provides pure byte-preserving frontmatter key edits (`set_raw_keys`, `set_key`, `set_list_key`, `remove_key`, `yaml_scalar`) and `RawYaml` (refusing unindented continuation lines). However, `set_raw_keys` currently builds `line("\{key}: \{v}", ...)` without normalizing embedded `\n` in multiline `RawYaml` values to `loc.ending`, and `add_index_entry` toggles a boolean fence flag without tracking CommonMark fence character and length.
- `pkgs/okf/fields.mbt` defines `okf_concept_keys` (`type`, `title`, `description`, `tags`, `status`) and `okf_bundle_keys` (`okf_version`, `title`, `description`, `license`, `authors`, `language`, `repository`, `homepage`). Keys such as `created`, `updated`, `aliases`, and `related` are NOT in `okf_concept_keys`, so `extract_custom_attributes` in `pkgs/server/core/products.mbt` includes them and encodes YAML `Seq`/`Mapping` values as compact JSON strings.
- `pkgs/okf/product/profile.mbt` defines `ProductProfile`. `extract_charter_from_lines` stores the full section text (including `### Why it exists` / `### Who it serves` / `### What it does not do` headings and bodies) in `ExtractedCharter.body` as well as in the three subsection fields. `parse_connections` merges `depends_on` and structured `connections` with a `from_depends_on` flag that `pkgs/server/core/products.mbt` currently drops on wire projection. `requirements:` is a YAML list of portable path strings targeting `type: Requirements` documents.
- `pkgs/server/core/bundle_discovery.mbt` discovers local OKF bundles via `DeclaredRootsStrategy`, `OkfScanStrategy` (stopping once a folder's `index.md` carries `okf_version`), and `LegacyStrategy` (discovering root or depth-1 folders with any `index.md` as `BundleKind::Folder`). `DiscoveryPlan.okf_scan` can be disabled in `mission-control.toml`. `is_skipped_folder` skips every `.`-prefixed folder, so `.mission-control/trash/` is invisible to bundle discovery and scorecards. Root-level bundles carry `BundleLocation::Root` with `bundle_label == "."`.
- `pkgs/server/core/knowledge.mbt` loads Markdown through `ReadFileUpTo` -> `RealMachine::read_file`, which uses `@utf8.decode_lossy` (`pkgs/server/machine.mbt:208`). `Machine::look` uses `@fs.kind` with default `follow_symlink=true`.
- `pkgs/server/core/agent_actions.mbt` provides `AuthoringRelPath(raw, platform)` (rejecting control chars, backslashes, drive letters, colons/ADS, `..`, `.git`, `.git.`, `GIT~1`, Windows reserved device names, and trailing dots/spaces) and `same_relative_path(a, b, platform)`. `pkgs/server/agents_authoring.mbt` provides `verify_physical_workspace_target`, `ensure_contained_parent_dirs`, `decode_lossless_utf8`, cross-instance lockfiles, and `O_EXCL` atomic staging; `pkgs/server/comments_files.mbt` provides `follow_symlink=false` checks; `pkgs/server/tree_removal.mbt` provides cross-platform `remove_tree`.
- `pkgs/server/core/worker_routing.mbt` (`WorkerOp`, `priority_for_op`), `pkgs/server/analysis_executor.mbt`, `tests/server-laws/worker_laws_wbtest.mbt`, and `checks/baseline/analysis-boundary/check.mbtx` enforce the hub/worker analysis boundary.
- `apps/web/moon.mod` does not depend on `moonrockz/okf`; it depends on `moonrockz/mission-control-contracts` (`pkgs/contracts/app`), `moonrockz/diagrams*`, `rabbita`, and `rui`.

## Goals / Non-Goals

**Goals:**

- Lossless OKF authoring and partial patching for `Product`, `Product Suite`, and `Component` resources (plus linked `Charter` and scaffolded `Requirements` documents) that preserves untouched frontmatter keys, non-scalar YAML structures, `depends_on`, YAML comments, line endings (LF and CRLF), and custom Markdown sections without duplicating charter subsections.
- Zero-bundle bootstrapping so creating the first product in a repository without OKF bundles scaffolds a minimal valid OKF v0.3 `index.md` when discovery will find it, without overwriting non-OKF `index.md` files or violating OKF v0.3 sub-index rules.
- First-class Git-committed **Archive** (`archived: true` in place) that preserves file paths, relative links, and `.mission-control/resources.jsonl` comment identity while excluding archived resources from active catalogs, Landscape Graph, and active `ProductProfile` gates.
- First-class local, gitignored **Recycle Bin** under `.mission-control/trash/` with a versioned manifest, crash-safe staging and idempotent recovery, strict `AuthoringRelPath` + `follow_symlink=false` confinement on every trash and restore path segment, single-item restore, and confirmed permanent deletion via `remove_tree`.
- Safe, explicit active-children handling (`RefuseIfActiveChildren`, `Cascade`, `Detach` with `expected_children` conflict detection) when archiving or binning a `Product Suite` or `Product` that owns active children.
- One shared server contract powering both the in-place `Products` authoring studio in the web UI and `mission-control product` CLI subcommands, verified across Linux, macOS, and Windows smoke tests.

**Non-Goals:**

- Mutating `ReadOnly` or external mounted knowledge bases (`SourceAccess::ReadOnly` or `Mount(...)`).
- Moving archived files into a separate `kb/archive/` directory tree.
- Automatic inference of products or components from build files (`build.sbt`, `Cargo.toml`, `package.json`).
- Adding `moonrockz/okf` as a direct dependency of `apps/web`.
- Storing active or archived product definitions in a database or JSON catalog outside OKF Markdown files.

## Decisions

Follow one worked example through every stage. A team opens a Scala repository with zero OKF bundles yet. In the `Products` view they click **+ New -> New Product**, fill in `Eventing Scala` (`kb/eventing-scala/product.md`), version `0.1.0` (`semver`), inline `## Charter`, custom attribute `x-build=sbt-2`, and scaffold a `type: Requirements` document `requirements/core-runtime.md`. They toggle **OKF Markdown** to inspect the exact YAML frontmatter and `## Charter` produced by `preview_product_draft` (routed through `AnalysisExecutor` at `Interactive` priority), see `ProductProfile: valid`, and click **Create product**. The server scaffolds `kb/eventing-scala/index.md` (`okf_version: "0.3"`), `kb/eventing-scala/product.md`, and `kb/eventing-scala/requirements/core-runtime.md`, bumps workspace generation, and returns the refreshed report. Later they add a component `components/decider.md`, connect it to a sibling bundle's product via `../../okf/product.md`, update only `version` via `mission-control product update` without touching non-scalar `x-*` keys or `depends_on`, archive a retired component `components/legacy-store.md` in place (`archived: true`, preserving its comments in `.mission-control/resources.jsonl`), bin a spike product `kb/billing-spike/product.md` into `.mission-control/trash/`, restore it or permanently delete it with explicit confirmation, and run the same operations via `mission-control product create|update|archive|restore|bin|trash|purge`.

#### Product authoring and lifecycle data flow

```mermaid
flowchart LR
  UI["Web UI: Products Studio"] --> RPC["Shared App RPCs"]
  CLI["CLI: mission-control product"] --> RPC
  RPC --> PREVIEW["preview_product_draft (AnalysisExecutor / Interactive)"]
  RPC --> MUT["Write Handlers (Workspace Lock)"]
  PREVIEW --> OKF["moonrockz/okf/product + okf/edit"]
  MUT --> OKF
  MUT --> FS["Local Writable Bundles (Atomic O_EXCL + Rename)"]
  MUT --> TRASH[".mission-control/trash/ (manifest.json + payloads)"]
  MUT --> CACHE["Workspace Generation Bump + force_rehash"]
  CACHE --> LIST["list_products (AnalysisExecutor)"]
  LIST --> UI
  LIST --> CLI
```

As shown in [Product authoring and lifecycle data flow](#product-authoring-and-lifecycle-data-flow), read-only draft preview and catalog projection execute inside `AnalysisExecutor`, while disk mutations serialize under a per-workspace lock, enforce confinement and fingerprint checks, bump the workspace generation, and return a freshly projected `ProductsReport`.

### OKF-EDIT-1. Lossless Markdown section upsert and CRLF-safe YAML mapping lists

`pkgs/okf/edit/` adds two pure, target-portable primitives and fixes multiline line-ending handling in `set_raw_keys`:

- `HeadingLevel::HeadingLevel(level : Int32) -> HeadingLevel raise EditError` (accepts `1..=6`) and `upsert_section(text : String, heading : SectionName, level : HeadingLevel, body : String) -> EditResult raise EditError`:
  - Preserves frontmatter, detected line endings (`LF` or `CRLF`), and every byte outside the target section.
  - Tracks CommonMark fenced code blocks accurately: remembers the opening fence character (`` ` `` or `~`) and fence run length (`>= 3`, up to 3 leading spaces), and closes the fence only on a line with at least that many of the same character and only trailing spaces or tabs (so a 4-backtick documentation fence containing ` ``` ` and `## Charter` is never mistaken for a real heading).
  - Finds the first ATX heading at `level` outside fenced code blocks whose normalized title matches `heading` (case-insensitive, ignoring optional closing `#` and trailing `:` or `?`, matching `pkgs/okf/product/profile.mbt`).
  - Replaces lines from that heading through the line before the next ATX heading of level `<= level` (or EOF) with `<hashes> <heading>` followed by `body` normalized to `loc.ending`, or appends the section separated by one blank line when absent.
  - Returns `changed = false` when the resulting text equals input text.
- `RawYaml::mapping_list(entries : ArrayView[ArrayView[(@okf.FieldKey, String)]]) -> RawYaml raise EditError`:
  - Returns `RawYaml("[]")` when `entries` is empty.
  - Raises `InvalidValue` if any mapping entry is empty.
  - Encodes non-empty sequences of mappings in canonical block form starting with `\n`:
    ```yaml
      - target: /components/server.md
        relation: calls
        protocol: gRPC
    ```
    where every value passes through `yaml_scalar` and every continuation line starts with 2 or 4 spaces.
- **`set_raw_keys` multiline normalization (`pkgs/okf/edit/text.mbt`):**
  - Normalize embedded `\r\n` / `\n` inside `v` to `loc.ending.text()` so CRLF documents never gain lone `\n` bytes.
  - When `v` starts with `\n` or `\r\n`, emit `"\{key}:\{normalized_v}"` with NO trailing space after `:` so repeated edits are strictly idempotent (`changed == false`).

### OKF-PROD-1. Archived vocabulary, preamble extraction, and pure product patchers

`pkgs/okf/product/` extends `ProductProfile` and adds pure authoring helpers in `pkgs/okf/product/authoring.mbt` (depending on `moonrockz/okf/edit`):

- **Vocabulary:** add `archived`, `archived_at`, and `archived_note` to `ProductProfile::vocabulary`.
- **Archived classification & exclusion:**
  - `is_archived(doc : @okf.Document) -> Bool` returns `true` iff `doc.metadata().text("archived")` trimmed and lowercased equals `"true"`.
  - `folder_owner_of` and `detect_suite_cycles` skip archived documents.
  - All active `ProductProfile` rules skip documents where `is_archived(doc)` is `true`.
  - Active documents referencing an archived target via `suite`, `products`, `product`, `depends_on`, or `connections` receive the existing warning (`product-invalid-suite`, `component-missing-product`, or `connection-invalid-target`).
  - New warning rule `product-invalid-archive-date` checks non-empty `archived_at` against `is_valid_iso_date`.
- **Charter preamble extraction (`pkgs/okf/product/profile.mbt`):**
  - Add `preamble : String` to `ExtractedCharter` (and `CharterSummary`, optional on JSON decode defaulting to `body` for backward compatibility): holds only the prose before the first `### Why it exists`, `### Who it serves`, or `### What it does not do` heading (or any prose outside those three subsections), while `body` keeps the full section text for read-only display compatibility.
  - `CharterDraft::Inline` accepts `preamble` plus optional `why_it_exists`, `who_it_serves`, and `what_it_does_not_do`, eliminating subsection duplication on edit-and-save.
- **Portable `PathRef` computation (`compute_portable_ref`):**
  - Normalize root-level bundle (`bundle_label == "."`, `BundleLocation::Root`) to empty directory prefix `""`, so `(bundle_label=".", document_path="/product.md")` maps to workspace-relative `"product.md"` (never `"./product.md"`).
  - Same bundle: emit bundle-root path (`/components/api.md`).
  - Sibling in-tree workspace bundle: compute the normalized relative POSIX path from source document directory to target workspace-relative path (for example, `../../okf/product.md`, or `kb/okf/product.md` from root `product.md`), never synthetic `bundle-{idx}` labels.
  - `ConnectionDraftTarget::RawPath(raw)` passes unresolved/external paths through untouched without rewriting through `compute_portable_ref`.
- **Custom attribute guard and lossless patching (`patch_product_document`):**
  - Reject any added/updated custom attribute key that is not a valid `@okf.FieldKey` or collides case-insensitively with `@okf.okf_concept_keys` (`type`, `title`, `description`, `tags`, `status`), `@okf.okf_bundle_keys`, or `ProductProfile` vocabulary keys (including `archived`, `archived_at`, `archived_note`).
  - `SaveProductResourceRequest` separates `Create(CreateProductDraft)` from `Update(UpdateProductPatch)`. `UpdateProductPatch` uses optional fields and explicit `attributes_upsert` / `attributes_remove` lists:
    - Omitted fields are never touched, so `mission-control product update --version 2.2.0` modifies ONLY `version:`.
    - Untouched non-scalar `Seq`/`Mapping` attributes (such as `x-editions: [E3, E5]` or `aliases: [a, b]`) and untouched metadata keys (`created`, `updated`, `related`, YAML comments) stay byte-for-byte identical.
    - Structured `connections:` and scalar-list `depends_on:` are patched independently (`from_depends_on : Bool` is preserved on `ResourceConnection`, optional on JSON decode defaulting to `false`), so editing `connections` never duplicates or resurrects `depends_on`.
    - `requirements:` always writes portable path strings (`/requirements/v1.md`) and scaffolds any `ScaffoldNew` entries as separate `type: Requirements` files.

### SRV-ARCH-1. In-place Git-committed Archive

Archiving a `Product`, `Product Suite`, or `Component` patches its frontmatter in place:

```yaml
archived: true
archived_at: "2026-12-11"
archived_note: "Superseded by comments.jsonl"
```

- **Why in-place:** works identically for single-product bundles, multi-product bundles, root-level bundles (`"."`), suites, and components inside a shared bundle; preserves all relative `PathRef` links (`charter:`, `requirements:`) and `index.md` links; preserves `.mission-control/resources.jsonl` document bindings so review comments stay attached without path rewriting; and makes **Restore to active** a lossless key removal (`archived`, `archived_at`, `archived_note`) with zero path-collision risk.
- **Alternative rejected:** moving files into `kb/archive/<slug>/...` breaks multi-product bundles, requires synthetic nested `index.md` files (conflicting with `OkfScanStrategy` and OKF v0.3 sub-index rules), breaks relative links, and detaches `.mission-control/resources.jsonl` bindings.
- **Projection (`pkgs/server/core/products.mbt`):**
  - `project_products_from_knowledge` partitions archived `Product` / `ProductSuite` documents into `archived_products` and archived `Component` documents into `archived_components`, keeping `products` and `standalone_components` strictly active.
  - `connections_of` checks `@product.is_archived(td)` on resolved targets and emits `target_kind: Unresolved` for archived targets so active `Landscape Graph` and `Product Graph` never emit edges to nodes absent from the active catalog.

### SRV-BIN-1. Local gitignored Recycle Bin (`.mission-control/trash/`) and security boundary

Soft-deleting a resource moves its Markdown file(s) out of the workspace bundle into a local, gitignored staging folder:

```text
<workspace>/
  .mission-control/
    .gitignore              # ensures `trash/` is ignored by Git
    trash/
      manifest.json         # version 1 manifest (atomic write)
      entries/
        <ulid>/
          0.md              # exact raw bytes of trashed file 0
          1.md              # exact raw bytes of cascaded child file 1
```

- **Manifest schema (`version: 1`):**
  ```json
  {
    "version": 1,
    "entries": [
      {
        "id": "01jf2k00000000000000000001",
        "kind": "Product",
        "title": "Billing Spike",
        "bundle_label": "kb/billing-spike",
        "document_path": "/product.md",
        "was_archived": false,
        "trashed_at": "2026-12-11T18:45:00Z",
        "files": [
          {
            "original_path": "kb/billing-spike/product.md",
            "payload_path": "entries/01jf2k00000000000000000001/0.md",
            "fingerprint": "fnv1a64:..."
          }
        ]
      }
    ]
  }
  ```
- **Security invariants (enforced on every read, bin, restore, and purge):**
  1. **Shell-level `follow_symlink=false` checks:** `.mission-control`, `.mission-control/.gitignore`, `.mission-control/trash`, `.mission-control/trash/manifest.json`, `.mission-control/trash/entries`, each entry directory, and every payload file are verified directly via `@fs.kind(..., follow_symlink=false)` and `real_root.contains(real)` (matching `CommentsPaths::check_kind` in `pkgs/server/comments_files.mbt`), including during `exec_list_products` (never relying on `Machine::look`, which follows symlinks).
  2. **Strict `AuthoringRelPath` validation:** every `original_path` and authoring target path is parsed with `@core.AuthoringRelPath(raw, Platform::Windows)` (enforcing the strictest cross-platform portability rules: no control chars, backslashes, drive letters, colons/ADS, `..`, `.git`, `.git.`, `GIT~1`, Windows reserved device names `CON`/`NUL`/`COM1`..`LPT9`, or trailing dots/spaces), PLUS additional rules rejecting any `.`-prefixed segment at ANY depth (such as `kb/.hidden/p.md`), requiring `.md` extension (case-insensitive), and rejecting case-insensitive `index.md` or `log.md` as the final filename.
  3. **Parent-segment confinement on `original_path`:** before writing any restored or created file, reuse `verify_physical_workspace_target` and `ensure_contained_parent_dirs` (`pkgs/server/agents_authoring.mbt`) across every path segment of `original_path` so a symlinked or junctioned parent folder (such as `kb/team -> /tmp/outside`) is always refused even when the leaf file does not yet exist.
  4. **Strict manifest IDs & payloads:** `id` must be a lowercase 26-char Crockford Base32 ULID (`^[0-9a-hjkmnp-tv-z]{26}$`); `payload_path` must strictly equal `entries/<id>/<idx>.md`; manifest read size is bounded to 4 MiB and per-file size to `max_kb_file_bytes` (2 MiB).
  5. **Line-exact `.mission-control/.gitignore`:** read line-by-line (trimming `\r`, ignoring `#` comment lines); treat `trash/` as ignored only when an active line equals `trash/`, `/trash/`, or `trash` and no later active line negates it (`!trash/`, `!/trash/`, `!trash`). Otherwise append `trash/\n` atomically under symlink checks; root `.gitignore` is never mutated.
- **Crash-safe protocol and idempotent recovery:**
  - **Bin:** under workspace lock -> verify all sources, confinement, and `expected_fingerprint` / `expected_children` -> stage raw bytes into `entries/<id>/<idx>.md` (`O_EXCL`) -> atomically replace `manifest.json` -> remove original workspace files (and apply `Detach` edits). If any workspace removal fails, best-effort restore already-removed files from staged payloads and revert `manifest.json` before returning refusal.
  - **Restore:** under workspace lock -> validate manifest, `AuthoringRelPath`, and `verify_physical_workspace_target` on every `original_path` -> for each file, if `original_path` does not exist, stage and write via `O_EXCL`; if `original_path` already exists with the **exact same raw-byte `fingerprint`** as the manifest record (interrupted-bin residue), accept it as already restored; if it exists with different bytes, return `RestorePathCollision(paths)` without writing -> verify every staged payload matches its `fingerprint` -> atomically update `manifest.json` -> remove `entries/<id>` via `remove_tree`.
  - **Purge:** under workspace lock -> accept `Single(entry_id)` or `All(expected_entry_ids)` (refusing `All` with `TrashSetChanged` if live IDs differ) -> atomically update `manifest.json` -> remove each purged `entries/<id>` via `remove_tree`.
  - **Scope of binned files:** moves only the declared product/suite/component file(s) (and active descendants under `Cascade`). Sibling `index.md`, `type: Charter`, and `type: Requirements` files stay in place.

### SRV-AUTH-1. Raw-byte fingerprints, concurrency, zero-bundle bootstrap, and analysis boundary

- **Raw-byte fingerprint parity:** `exec_list_products` / `load_kb_bundles` computes `document_fingerprint` from raw file `Bytes` BEFORE `@utf8.decode_lossy` (using `@core.raw_byte_fingerprint(bytes)`) so `list_products` always matches the write-lock fingerprint check even on non-UTF-8 files. Under the write lock, mutations decode files with `decode_lossless_utf8` (`pkgs/server/agents_authoring.mbt`) and return typed `Refused(code=InvalidUtf8Encoding, ...)` for invalid UTF-8 rather than an infinite conflict loop.
- **Writable boundary & lock:** all mutations enforce `BundleContainer::Workspace` + `SourceAccess::ReadWrite` (refusing `ReadOnly` / `Mount(...)` with `ReadOnlySource`) and serialize per workspace via the canonical cross-instance lockfile and in-process async mutex.
- **Secondary path collision checks:** before the first filesystem write of `save_product_resource`, resolve every primary and secondary target (`ScaffoldNew` requirements, `Linked(create_if_missing=true)` charter, suite sync files), reject case-colliding duplicates using `same_relative_path(a, b, platform)`, verify physical confinement, and verify non-existence (`O_EXCL` / `AlreadyExists`) for every file to be created.
- **Zero-bundle bootstrapping (aligns with #148):**
  - Differentiate `BundleKind::Okf(_)` from `BundleKind::Folder` (legacy non-OKF `index.md` folders):
    - Case 1: Target `bundle_dir` is an existing local writable `BundleKind::Okf(_)` bundle -> write inside it.
    - Case 2: Target `bundle_dir` is a subfolder inside an existing local writable `BundleKind::Okf(_)` bundle `B` -> normalize into `B` (never write a nested `okf_version` `index.md`).
    - Case 3: Target `bundle_dir` is outside all `BundleKind::Okf(_)` bundles:
      - If `bootstrap_bundle == true`: if `bundle_dir` is a `BundleKind::Folder`, or `<bundle_dir>/index.md` already exists without `okf_version`, or an ancestor `BundleKind::Folder` would shadow `<bundle_dir>`, refuse with `BundleIndexMissingVersion`. Check the workspace's effective `DiscoveryPlan`: if neither `okf_scan`, `declared`, nor depth-1 `legacy` would discover `<bundle_dir>`, refuse with `BundleDiscoveryDisabled`. Otherwise create `<bundle_dir>/index.md` (`okf_version: "0.3"`) and the new resource file atomically (`O_EXCL`).
      - If `bootstrap_bundle == false` and `bundle_dir` is an existing local writable `BundleKind::Folder`, write the document into that folder without touching `index.md`.
- **Active-children policy with TOCTOU protection (`ChildLifecyclePolicy`):**
  - `RefuseIfActiveChildren` (default): writes nothing and returns `BlockedByActiveChildren(children)`.
  - `Cascade(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])`: verifies the live active descendants match `expected_children` (refs and raw-byte fingerprints); returns `ChildSetChanged(current_children)` if anything changed, otherwise archives or bins target and all active descendants together.
  - `Detach(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])`: verifies `expected_children`, archives or bins only the target, and losslessly removes explicit `suite:` / `product:` links pointing to it from local writable active children.
- **Analysis boundary & worker wiring (`app/analysis-workers`):**
  - Add `WorkerOp::PreviewProductDraft` in `pkgs/server/core/worker_routing.mbt` routed at `Interactive` priority, wire it in `pkgs/server/core/worker_protocol.mbt`, `pkgs/server/analysis_executor.mbt`, `pkgs/server/operations.mbt` (`on_analysis`), `tests/server-laws/worker_laws_wbtest.mbt`, and `checks/baseline/analysis-boundary/check.mbtx` (10th required `on_analysis` route).
  - Add a dedicated local-writable-bundle loader helper in `pkgs/server/core/products.mbt` (`load_local_writable_product_bundles`) for `products_authoring.mbt` and `products_trash.mbt` so hub write handlers never call `inspect_workspace_products(` and `checks/baseline/analysis-boundary` stays green.
  - Every successful mutation bumps workspace mutation generation and calls `self.analysis_executor().list_products(target)` with `force_rehash`.

### CONTRACTS-1. Wire DTOs and commands (`pkgs/contracts/app/products_authoring.mbt`)

All discriminated unions follow `CODING_STANDARDS.md` (`{"ConstructorName": {...}}` or bare `"ConstructorName"`):

```text
preview_product_draft    : Command[PreviewProductDraftRequest, ProductDraftPreview]
save_product_resource    : Command[SaveProductResourceRequest, ProductMutationReply]
archive_product_resource : Command[ArchiveProductResourceRequest, ProductMutationReply]
restore_product_resource : Command[RestoreProductResourceRequest, ProductMutationReply]
bin_product_resource     : Command[BinProductResourceRequest, ProductMutationReply]
purge_product_trash      : Command[PurgeProductTrashRequest, ProductMutationReply]

ProductResourceKind      = Product | Suite | Component
ChildTargetSnapshot      = { bundle_label : String, document_path : String,
                             title : String, document_fingerprint : String }
ChildLifecyclePolicy     = RefuseIfActiveChildren
                         | Cascade(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])
                         | Detach(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])
CharterDraft             = Inline(preamble~ : String, why_it_exists~ : String?,
                                  who_it_serves~ : String?, what_it_does_not_do~ : String?)
                         | Linked(path~ : String, create_if_missing~ : Bool)
RequirementDraft         = LinkExisting(path~ : String)
                         | ScaffoldNew(title~ : String, path~ : String,
                                       version~ : String?, date~ : String?, status~ : String?)
ConnectionDraftTarget    = Resolved(bundle_label~ : String, document_path~ : String)
                         | RawPath(raw~ : String)
ConnectionDraft          = { target : ConnectionDraftTarget, relation : String,
                             protocol : String?, description : String? }
ProductSaveMode          = Create(CreateProductDraft) | Update(UpdateProductPatch)
RestoreTarget            = FromArchive(bundle_label~ : String, document_path~ : String,
                                       expected_fingerprint~ : String)
                         | FromTrash(entry_id~ : String)
PurgeTarget              = Single(entry_id~ : String)
                         | All(expected_entry_ids~ : ReadOnlyArray[String])

ArchivedProductResource  = { kind : ProductResourceKind, title : String, description : String,
                             bundle_label : String, document_path : String,
                             access : SourceAccess, document_fingerprint : String,
                             version : String?, versioning_strategy : VersioningStrategy?,
                             lifecycle : ProductLifecycle?, owner : String?,
                             component_kind : String?,
                             archived_at : String?, archived_note : String?,
                             suite : ProductRef?, member_products : ReadOnlyArray[ProductRef],
                             attributes : ReadOnlyArray[ResourceAttribute],
                             charter : CharterStatus,
                             requirements : ReadOnlyArray[ProductRequirementDoc],
                             connections : ReadOnlyArray[ResourceConnection] }

TrashedFileRecord        = { original_path : String, fingerprint : String }
TrashedProductEntry      = { id : String, kind : ProductResourceKind, title : String,
                             bundle_label : String, document_path : String,
                             was_archived : Bool, trashed_at : String,
                             files : ReadOnlyArray[TrashedFileRecord] }

ProductMutationRefusalCode = ReadOnlySource | PathEscapesWorkspace | InvalidPath
                           | AlreadyExists | NotFound | InvalidUtf8Encoding
                           | ReservedAttributeKey | BundleIndexMissingVersion
                           | BundleDiscoveryDisabled | RestorePathCollision
                           | TrashIntegrityError | TrashSetChanged | LockUnavailable

ProductMutationReply     = Applied(report~ : ProductsReport, written_files~ : ReadOnlyArray[String],
                                   selected_bundle~ : String?, selected_path~ : String?)
                         | BlockedByActiveChildren(children~ : ReadOnlyArray[ChildTargetSnapshot])
                         | ChildSetChanged(current_children~ : ReadOnlyArray[ChildTargetSnapshot])
                         | FingerprintConflict(current_fingerprint~ : String, message~ : String)
                         | Refused(code~ : ProductMutationRefusalCode, message~ : String)
```

Backward-compatible additions to existing `pkgs/contracts/app/products.mbt` types (all optional on JSON decode):
- `ProductsReport`: `archived_products : ReadOnlyArray[ArchivedProductResource]` (default `[]`), `archived_components : ReadOnlyArray[ArchivedProductResource]` (default `[]`), `trashed_items : ReadOnlyArray[TrashedProductEntry]` (default `[]`), `writable_bundles : ReadOnlyArray[String]` (default `[]`).
- `DeclaredProduct` & `DeclaredComponent`: `document_fingerprint : String?` (default `None`).
- `CharterSummary`: `preamble : String` (default `body` when omitted).
- `ResourceAttribute`: `is_scalar : Bool` (default `true`).
- `ResourceConnection`: `from_depends_on : Bool` (default `false`).

### UI-1. In-place Products authoring studio, Archive, and Recycle Bin

Following `apps/web/AGENTS.md` and `ui-design` (strictly pure `apps/web/state`, `apps/web/products`, `apps/web/chrome`; zero `extern "js"` outside `apps/web/browser` / `apps/web/connection`; new icons in `apps/web/assets/svg/icons/`; tokens in `apps/web/theme/styles/page.css` passing WCAG AA `>= 4.5:1`):

- **Sidebar (`apps/web/chrome/list_column.mbt`):** search filter input, kind filter chips (`All`, `Suites`, `Products`, `Components`), active tree (`Landscape Graph`, Suites -> Member Products -> Components, top-level Products, Standalone Components) with validation warning indicators, and utility navigation to **Archive** and **Recycle bin** with counts.
- **Header & creation triggers (`apps/web/products/view.mbt`):** `+ New` menu (**New Product**, **New Product Suite**, **New Component**), contextual triggers (`+ New member product`, `+ Add component`, `Write charter`, `Edit`, `Archive`, `Move to bin`) disabled on `ReadOnly` / mounted resources, and zero-bundle empty state creation buttons.
- **In-place studio (`ProductsSelection::CreateDraft | EditDraft`):**
  - Top segmented toggle: **Form | OKF Markdown** (invokes `preview_product_draft` on toggle for lossless patch preview and authoritative `ProductProfile` findings; instant local validation in Form mode).
  - Form sections: Identity & placement (auto-slug during Create), Lifecycle & versioning, Member products toggles (suites), Charter (`Inline` using `preamble` + `Why it exists` / `Who it serves` / `What it does not do` OR `Linked`), Requirements documents (link existing or scaffold new), Connections (`relation`, target picker, `protocol`, `description`), and Custom attributes (`x-*`, preserving untouched non-scalar attributes read-only with remove option).
  - Footer shows live validation status and action buttons (`Archive`, `Move to bin` on Edit; `Cancel`, `Create` / `Save changes`).
- **Archive & Recycle Bin views (`ProductsSelection::ArchiveList | ArchivedDetail | RecycleBin`):**
  - **Archive:** lists archived suites, products, and components; read-only detail inspection with `Restore to active` and `Move to bin`.
  - **Recycle bin:** lists trashed entries with `Restore`, two-step inline `Delete permanently` -> `Delete file` / `Cancel`, and two-step `Empty bin` -> `Confirm empty (N)` / `Cancel`.
- **Active-children confirmation:** when `archive_product_resource` or `bin_product_resource` returns `BlockedByActiveChildren(children)` or `ChildSetChanged(current_children)`, displays the active children and lets the user confirm `Cascade(expected_children)`, `Detach(expected_children)`, or `Cancel`.

### CLI-1. `mission-control product` authoring and lifecycle parity

`pkgs/contracts/contract.mbt` adds verbs `Create`, `Update`, `Archive`, `Restore`, `Bin`, `Trash`, `Purge` to `ProductCommand`. `apps/cli/request/` parses flags into typed domain requests and `apps/cli/command/product.mbt` calls the exact same server RPCs:

- `product list [<project>] [--include-archived]` — unchanged default; `--include-archived` appends archived rows/records (populating all required fields of `apps/cli/schemas/product/0.1.json` from `ArchivedProductResource` plus additive `archived`, `archived_at`, `archived_note`).
- `product create [<project>] --kind product|suite|component --title <title> [...]`
- `product update [<project>] --bundle <label> --path <doc-path> [...]` — sends a sparse `UpdateProductPatch` containing ONLY the flags passed on the CLI plus the live `document_fingerprint`.
- `product archive [<project>] --bundle <label> --path <doc-path> [--note <text>] [--children refuse|cascade|detach]`
- `product restore [<project>] (--bundle <label> --path <doc-path> | --trash-id <id>)`
- `product bin [<project>] --bundle <label> --path <doc-path> [--children refuse|cascade|detach]`
- `product trash [<project>]` — lists `.mission-control/trash/` entries.
- `product purge [<project>] (--trash-id <id> | --all) --yes` — refuses without `--yes` (exit code 2).
- JSONL schemas: `apps/cli/schemas/product-mutation/0.1.json`, `apps/cli/schemas/product-trash/0.1.json`, and additive optional archive fields in `apps/cli/schemas/product/0.1.json`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A tampered `.mission-control/trash/manifest.json` or symlinked parent folder could write/delete outside the workspace or hit Windows reserved names. | Parse every path with `AuthoringRelPath(..., Platform::Windows)` + no-dot-segment + `.md` rules; run `verify_physical_workspace_target` and `ensure_contained_parent_dirs` on `original_path`; run shell-level `follow_symlink=false` + `real_root.contains(real)` in `exec_list_products` and all trash operations. |
| Editing an existing product could duplicate charter subsections, stringify YAML lists/maps, or drop `depends_on`. | Extract `preamble` separately from charter subsections; use sparse `UpdateProductPatch` with `attributes_upsert`/`attributes_remove`; preserve `from_depends_on` and `ConnectionDraftTarget::RawPath`; prove round-trip preservation with QuickCheck laws in `tests/products-laws/`. |
| Non-UTF-8 Markdown files could mismatch `list_products` fingerprints against write-lock raw-byte fingerprints. | Hash raw `Bytes` before lossy UTF-8 decode in `list_products` and refuse mutating invalid-UTF-8 files with `InvalidUtf8Encoding`. |
| Windows/macOS filesystem semantics (NTFS junctions, read-only `remove_tree`, case-insensitive collisions, lockfiles) are not exercised by Linux-only default CI. | Add `pkgs/server/products_authoring_wbtest.mbt` and `pkgs/server/products_trash_wbtest.mbt` to `.github/actions/smoke-tests/action.yml` and run `ci:windows` + `ci:macos` (or `ci:full`) before merge. |
| Interrupted cascaded bin could strand partial workspace files and block restore with `RestorePathCollision`. | Roll back on workspace removal failure, and treat an existing `original_path` whose live raw-byte fingerprint matches the manifest record as idempotently restored. |
| Concurrent child additions during `Cascade`/`Detach` confirmation could archive or bin unseen children. | Pass `expected_children` snapshots in `Cascade`/`Detach` and return `ChildSetChanged` if the active child set changed. |
| Visible UI changes in `Products` could drift from `docs/guides/web-ui.md` and screenshots. | Update `docs/guides/web-ui.md`, capture updated screenshots under `site/assets/screenshots/`, regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify with `mise run validate` and `mise run test:browser`. |

## Migration Plan

No existing workspace files need migration. Existing OKF product bundles without `archived` keys continue loading as active resources; `.mission-control/trash/` and `.mission-control/.gitignore` are created lazily only on the first **Move to bin** operation. Rollback is a standard revert; any in-place `archived: true` frontmatter remains valid human-readable YAML.

## Domain Term Decision

- **Product Archive** (Git-committed in-place `archived: true` state) and **Recycle bin** (local gitignored `.mission-control/trash/` staging) are workspace lifecycle states of the `Products` module (`mc:Product`, `mc:ProductSuite`, `mc:Component` in the intrinsic `<urn:mc:vocab#>` graph), rather than delivery-model or software-factory concepts in `.mission-control/dictionary/`. Keeping them documented in this change's specs and `docs/guides/web-ui.md` avoids mixing product-module UI/storage lifecycle states into the repository's software-factory dictionary.

## Adversarial Review Record

- **Kind:** Proposal, design, on-disk formats, wire contracts, and security boundaries (`add-product-authoring-and-lifecycle`).
- **Reviewer:** Independent fresh-context subagent (`c4812299-cde8-4a04-b464-806b01070490`).
- **Initial verdict:** `does not hold` (1 P0, 4 P1, 4 P2, 1 P3 findings against initial draft).
- **Resolution in planning artifacts (proposal structurally validated; behavioral closure gated by blocking tasks in `tasks.md`):**
  - **P0-1** (`AuthoringRelPath(..., Platform::Windows)`, `verify_physical_workspace_target` / `ensure_contained_parent_dirs` on `original_path`, shell-level `follow_symlink=false` in `exec_list_products`): addressed in `design.md` (`SRV-BIN-1`), `specs/app/products/spec.md`, and blocking tasks `3.1`, `3.2`, `3.3`.
  - **P1-1** (`ExtractedCharter.preamble`, sparse `UpdateProductPatch`, `ResourceAttribute.is_scalar`, `ResourceConnection.from_depends_on`, `ConnectionDraftTarget::RawPath`): addressed in `design.md` (`OKF-PROD-1`, `CONTRACTS-1`, `CLI-1`), `specs/okf/product/spec.md`, and blocking tasks `1.2`, `1.3`, `2.2`, `4.2`, `5.3`.
  - **P1-2** (raw-byte `document_fingerprint` before lossy UTF-8 decode; `decode_lossless_utf8` / `InvalidUtf8Encoding`): addressed in `design.md` (`SRV-AUTH-1`) and blocking tasks `3.1`, `3.2`, `3.3`.
  - **P1-3** (`BundleKind::Okf(_)` vs `BundleKind::Folder` bootstrap distinction; `DiscoveryPlan` check / `BundleDiscoveryDisabled`): addressed in `design.md` (`SRV-AUTH-1`), `specs/app/products/spec.md`, and blocking task `3.2`.
  - **P1-4** (`set_raw_keys` CRLF normalization and no trailing space before multiline values; empty mapping list rules): addressed in `design.md` (`OKF-EDIT-1`), `specs/okf/editing/spec.md`, and blocking task `1.1`.
  - **P2-1** (partial-bin rollback + fingerprint-matching idempotent restore; `expected_children` snapshots / `ChildSetChanged`; `same_relative_path` + `O_EXCL` secondary checks): addressed in `design.md` (`SRV-BIN-1`, `SRV-AUTH-1`, `CONTRACTS-1`), `specs/app/products/spec.md`, and blocking tasks `3.2`, `3.3`.
  - **P2-2** (`specs/app/analysis-workers/spec.md` delta; `WorkerOp::PreviewProductDraft` at `Interactive` priority; `load_local_writable_product_bundles`): addressed in `proposal.md`, `design.md` (`SRV-AUTH-1`), `specs/app/analysis-workers/spec.md`, and blocking task `3.1`.
  - **P2-3** (register `products_authoring_wbtest.mbt` and `products_trash_wbtest.mbt` in `.github/actions/smoke-tests/action.yml` and verify on `ci:windows` + `ci:macos`): addressed in `proposal.md`, `design.md` (Risks), and blocking tasks `3.3`, `6.1`.
  - **P2-4** (archived connection targets emitted as `Unresolved`; root-bundle `"."` normalization): addressed in `design.md` (`OKF-PROD-1`, `SRV-ARCH-1`) and blocking tasks `1.3`, `3.1`, `3.2`.
  - **P3-1** (line-exact `.mission-control/.gitignore` parser; CommonMark fence char/length tracking in `upsert_section`; explicit wire DTO shapes): addressed in `design.md` (`OKF-EDIT-1`, `SRV-BIN-1`, `CONTRACTS-1`), `specs/okf/editing/spec.md`, and blocking tasks `1.1`, `2.2`, `3.3`.
