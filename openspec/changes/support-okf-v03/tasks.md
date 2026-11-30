# Tasks

## 1. Version, options, blank values, and RFC 3339 timestamps

- [x] 1.1 Add `OkfVersion::V03` (`"0.3"`) in `pkgs/okf/types.mbt`, update `Options::default()` to OKF v0.3 (`date_only_instants: true`, `ignore_dotfiles: true`), add `Options::v02()`, and update `Value::as_texts()` in `pkgs/okf/metadata.mbt` so `""` and `null` read as absent without comma-splitting non-empty scalars; verify with `moon test -p moonrockz/okf`.
- [x] 1.2 Tighten `Instant::parse` in `pkgs/okf/fields.mbt` to strict RFC 3339 `date-time` (with offset bounds) and `full-date` (`YYYY-MM-DD` as `00:00:00Z`), and add `Instant::is_date_only`; verify with unit tests in `pkgs/okf/types_test.mbt` and QuickCheck laws in `tests/okf-laws/`.
- [x] 1.3 Update unknown-version tests (`"0.3"` to `"0.4"`) and add acceptance scenarios for `OkfVersion::V03`, blank list values, and default date-only timestamps in `tests/okf-acceptance/features/documents.feature`; verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance`.

## 2. Actors, current verification trust tiers, freshness, and supersession

- [x] 2.1 Extend `Actor` in `pkgs/okf/fields.mbt` with `Team(String)` and `Scheme(scheme~, id~)`, expose `sources[].author` via `Actor`, require both `by` and valid RFC 3339 `at` on `verified` events, and derive `Metadata::trust_tier()` from current events (`at >= generated.at`) while exposing `current_verifications()` and `historical_verifications()`; verify with `moon test -p moonrockz/okf`.
- [x] 2.2 Add the `Freshness` enum (`NoExpiry`, `Fresh`, `Stale`, `Malformed`), `Metadata::freshness()`, safe `Metadata::is_stale()` (malformed is never fresh), `Status::is_current()`, `superseded_by` in `okf_concept_keys` and `Metadata::superseded_by()`, `Bundle::replacement_of()` with cycle protection, and `Filter::Current` in `pkgs/okf/query.mbt`; verify with `moon test -p moonrockz/okf`.
- [x] 2.3 Add acceptance scenarios in `tests/okf-acceptance/` (actors, current vs historical verifications, malformed `stale_after`, `Filter::Current`, `superseded_by` cycles) and QuickCheck laws in `tests/okf-laws/` (trust-tier recency monotonicity and never-fresh-when-malformed); verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance -p moonrockz/mission-control-tests/okf-laws`.

## 3. Non-concept Markdown files, dot-path exclusion, and bundle metadata

- [x] 3.1 Add `DocKind::NonConcept` in `pkgs/okf/document.mbt` for non-reserved `.md` files without written or profile-derived non-empty `type`, add `Bundle::non_concepts()`, and exclude dot-paths in `load_bundle` and `discover` unless a profile returns `true` from `Profile::treats_as_asset(path)`; verify with `moon test -p moonrockz/okf`.
- [x] 3.2 Add typed bundle metadata accessors (`Bundle::title()`, `Bundle::description()`, `Bundle::license()`) in `pkgs/okf/bundle.mbt`, update `generate_index` in `pkgs/okf/index_doc.mbt` to preserve existing root `index.md` frontmatter verbatim and skip `NonConcept` documents; verify with unit tests in `pkgs/okf/`, acceptance scenarios in `tests/okf-acceptance/features/indexes.feature`, and a frontmatter-preservation law in `tests/okf-laws/`.
- [x] 3.3 Update `OpenSpecProfile::treats_as_asset` in `pkgs/okf/openspec/profile.mbt` to opt in `.openspec.yaml` and update `import_openspec` in `pkgs/okf/openspec/convert.mbt` to emit `okf_version: "0.3"`; update tests and verify with `moon test -p moonrockz/okf/openspec -p moonrockz/mission-control-tests/okf-openspec-acceptance`.

## 4. URI percent-decoding, path-field fallback, and bundle graph edges

- [x] 4.1 Add RFC 3986 percent-decoding and query stripping to `resolve_path` in `pkgs/okf/links.mbt`, and add bundle-version-aware v0.2 bare path-field fallback (`okf_version` absent or `<= 0.2`) with fallback reporting; verify with unit tests in `pkgs/okf/` and QuickCheck path laws in `tests/okf-laws/`.
- [x] 4.2 Add `LinkOrigin::PathField(field~, line~)` in `pkgs/okf/links.mbt`, include all six §6.2 path fields (`resource`, `sources[].resource`, `computation`, `executor.resource`, `attester.resource`, `superseded_by`) in `typed_references` (`pkgs/okf/references.mbt`) and concept-targeting path-field edges in `Graph::build` (`pkgs/okf/graph.mbt`); verify with `moon test -p moonrockz/okf` and `tests/okf-acceptance/features/relationships.feature` (confirming `morphir` golden tests still match).

## 5. Attested Computations

- [x] 5.1 Require both `name` and `type` in `Metadata::parameters()`, add `is_fenced : Bool` to `CodeBlock` in `pkgs/okf/query.mbt`, and implement §10.2–§10.3 computation location (`ComputationSource`) and `Bundle::attestability(doc)` (`Attestability`) in `pkgs/okf/`; verify with unit tests in `pkgs/okf/` and Gherkin scenarios in `tests/okf-acceptance/`.

## 6. OKF v0.3 conformance, advisory rules, and documentation

- [x] 6.1 Add `okf_bundle_keys` (`okf_version`, `title`, `description`, `license`) and `x-` extension-key recognition to `Vocabulary` in `pkgs/okf/validation.mbt`, add `okf_v03_conformance()` (`frontmatter-invalid`, `subindex-has-frontmatter`, `log-has-frontmatter`, `log-undated-section`) in `pkgs/okf/rules.mbt` while keeping `okf_v02_conformance()`, and add v0.3 advisory checks (`markdown-not-concept`, `stale-after-malformed`, timestamp, actor, `verified`, `sources`, citation, `superseded_by`, `path-field-v02-fallback`, `license`, and Attested Computation rules); verify with `moon test -p moonrockz/okf` and `tests/okf-acceptance/features/validation.feature`.
- [x] 6.2 Update `pkgs/okf/README.md` and `AGENTS.md` to reference `open-knowledge-format/open-knowledge-format` and document OKF v0.3 defaults, `okf_v03_conformance()`, `Freshness`, `superseded_by`, bundle metadata, and Attested Computations; verify that code snippets in `pkgs/okf/README.md` match `pkgs/okf/pkg.generated.mbti`.

## 7. Upstream v0.3 fixtures, golden cross-checks, and full verification

- [ ] 7.1 Update `tests/okf-fixtures/okf-samples/` to the four upstream OKF v0.3 bundles (`acme_retail`, `ga4`, `crypto_bitcoin`, `stackoverflow` at commit `527e81af`, without `viz.html`), capture offline golden JSON snapshots from upstream `validate.py` and `scan.py` under `tests/okf-fixtures/okf-samples/golden/`, update `tests/okf-fixtures/README.md`, and add golden assertions in `tests/okf-acceptance/golden_wbtest.mbt` alongside the v0.2 `morphir` golden tests; verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance`.
- [ ] 7.2 Run `mise run format`, `mise run check` (lint, validate, tests across `wasm`, `wasm-gc`, `js`, and `native`, and build), `openspec validate --all --strict`, and `mise run test:browser`, confirming all pass with zero warnings.

## Workflow follow-up

- Run the `code-review` skill against the completed diff before opening a pull request.
- Archive the `support-okf-v03` change with `openspec-archive-change` once implementation and review are complete.
