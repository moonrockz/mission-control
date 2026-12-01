# Proposal

## Why

The Open Knowledge Format (OKF) specification moved to `open-knowledge-format/open-knowledge-format` and released **OKF v0.3** on 2026-11-18. `moonrockz/okf` currently implements OKF v0.2: it treats `okf_version: "0.3"` as an unknown version, classifies non-concept Markdown files such as `README.md` as conformance errors, computes trust tiers from outdated `verified` events, treats malformed `stale_after` values as fresh, strips root `index.md` metadata when regenerating indexes, and omits v0.3 features such as `superseded_by`, `team:` actors, bundle metadata, path-field graph edges, and Attested Computation resolution. Updating `moonrockz/okf` now brings the library into conformance with OKF v0.3 while keeping v0.2 bundles readable and validatable.

## What Changes

- **Version and defaults**: Add `OkfVersion::V03` (`"0.3"`). Make `Options::default()` follow OKF v0.3 (`date_only_instants: true`, current-only trust tiers, dot-path exclusion, v0.2 bare path-field fallback controlled by bundle version) and add `Options::v02()` for explicit v0.2 behavior. **BREAKING**
- **Concepts, non-concepts, and dot-paths**: Separate non-concept Markdown files (files without frontmatter or without a non-empty `type`) from concepts (`DocKind`), exclude dot-paths from bundles by default unless a profile opts them in (such as `.openspec.yaml` in `OpenSpecProfile`), and treat `null`, `""`, and `[]` as absent values. **BREAKING**
- **Timestamps, trust tiers, and freshness**: Enforce strict RFC 3339 `date-time` and `full-date` parsing. Require both `by` and valid `at` on `verified` events. Derive `TrustTier` from current verification events (`at >= generated.at`, or all events when `generated.at` is absent) and expose historical events separately. Add a `Freshness` enum (`NoExpiry`, `Fresh`, `Stale`, `Malformed`) and make `is_stale()` treat malformed `stale_after` values as stale rather than fresh. **BREAKING**
- **Actors and lifecycle**: Add `Team(String)` and general `Scheme(scheme~, id~)` cases to `Actor`, parse `sources[].author` as an actor, add `superseded_by` to concept fields and replacement lookup, add `Status::is_current()`, and add `Filter::Current`.
- **Links, path fields, and bundle graph**: Percent-decode RFC 3986 URI references during path resolution, apply the §6.2 / §12.1 v0.2 bundle-root fallback for bare path fields on v0.2 or unversioned bundles, add `LinkOrigin::PathField`, and include all §6.2 path fields (`resource`, `sources[].resource`, `computation`, `executor.resource`, `attester.resource`, `superseded_by`) in `Graph` and `typed_references`.
- **Bundle metadata and index generation**: Add typed `Bundle` accessors for `title`, `description`, and `license`, add them to the known bundle vocabulary, recognize `x-*` extension keys, and preserve existing root `index.md` frontmatter verbatim in `generate_index`.
- **Attested Computations**: Require both `name` and `type` on `Parameter` entries, distinguish fenced from indented code blocks, locate inline or file-backed computations (§10.3), and add a typed `Attestability` evaluation API (§10.2).
- **Validation rule sets**: Add `okf_v03_conformance()` (`frontmatter-invalid`, `subindex-has-frontmatter`, `log-has-frontmatter`, `log-undated-section`), keep `okf_v02_conformance()` for v0.2 bundles, and add v0.3 advisory checks (including `markdown-not-concept`, timestamp, actor, `verified`, `sources`, `superseded_by`, `license`, and Attested Computation rules).
- **OpenSpec profile and fixtures**: Update `import_openspec` to emit `okf_version: "0.3"` and opt `.openspec.yaml` into assets. Pin upstream v0.3 sample bundles (`acme_retail`, `ga4`, `crypto_bitcoin`, `stackoverflow`) and golden JSON snapshots captured offline from upstream `validate.py` and `scan.py` (without vendoring Python scripts).

### Out of Scope

- Runtime execution of Attested Computations, receipt wire formats, attester ABIs, sandboxes, and attestation caches (deferred by OKF v0.3 §12.2).
- Vendoring upstream Python `validate.py` or `scan.py` scripts into the repository or CI.
- New CLI commands in `apps/cli`, web UI screens in `apps/web`, or desktop commands in `apps/desktop`.
- Changes to `moonrockz/mission-control-contracts`, `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/openspec-ext`, or `apps/tools`.

## Capabilities

### New Capabilities

(None — all behavior extends existing `okf/*` capabilities.)

### Modified Capabilities

- `okf/documents`: Add OKF v0.3 version support, non-concept Markdown classification, dot-path filtering, blank-value equivalence, RFC 3339 date-time and date-only timestamps by default, `team:` and general `<scheme>:<id>` actors, current-only trust tier derivation, `Freshness` with malformed `stale_after` safety, `superseded_by`, root `index.md` bundle metadata (`title`, `description`, `license`), and Attested Computation parsing and attestability.
- `okf/relationships`: Percent-decode RFC 3986 link and path-field targets, resolve all §6.2 path fields with v0.2 bundle-root fallback on v0.2 or unversioned bundles, and include concept-targeting path fields as directed edges in the bundle graph.
- `okf/indexes`: Recognize `title`, `description`, and `license` in root `index.md` frontmatter, preserve existing root `index.md` frontmatter verbatim in `generate_index`, exclude non-concept Markdown files from generated indexes, and forbid frontmatter on `log.md`.
- `okf/validation`: Ship `okf_v03_conformance()` alongside `okf_v02_conformance()`, add `log-has-frontmatter`, report non-concept Markdown files as warnings rather than v0.3 conformance errors, treat `x-*` keys as sanctioned extensions, and add v0.3 advisory rules.
- `okf/queries`: Add a current-knowledge filter (`Filter::Current`), distinguish fenced from indented code blocks for `# Computation` extraction, and expose `superseded_by` replacement lookup.
- `okf/openspec`: Emit `okf_version: "0.3"` from `import_openspec` and preserve `.openspec.yaml` as an asset under v0.3 dot-path filtering.

## Tracking

Beads issues will be linked in `tasks.md` when implementation tracking starts.

## Impact

- **Affected published modules**: `moonrockz/okf` (`pkgs/okf`, including `pkgs/okf/openspec`). No other published module (`mission-control-contracts`, `mdc`, `ears`, `mission-control-cli`, `mission-control-web`, `mission-control-desktop`, `openspec-ext`) changes.
- **Unpublished workspace modules**: `moonrockz/mission-control-tests` (`tests/okf-fixtures`, `tests/okf-acceptance`, `tests/okf-laws`, `tests/okf-openspec-acceptance`) receives upstream v0.3 sample bundles, golden JSON snapshots, Gherkin acceptance tests, and property laws.
- **Targets**: All changes stay pure and target-independent across `wasm`, `wasm-gc`, `js`, and `native`.
- **Documentation**: `pkgs/okf/README.md`, `tests/okf-fixtures/README.md`, and `AGENTS.md` update upstream links and OKF version references from v0.2 to v0.3.
