# Proposal

## Why

Mission Control can now install shared standards bundles (Waves 2 and 4) and produce revision-bound DRY source evidence (Wave 3), but teams still cannot follow work from a person's daily queue to the affected product, capability, component, source location, and effective governance policy. Today, the `Products` catalog omits declared capabilities and policy inheritance, `Home` has no persona perspectives or external work sources, and trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`) and local trial dictionary concepts lack a lossless migration adapter.

Wave 5 of campaign #184 connects the product catalog to real work so a person can inspect a GitHub assignment or Jira fixture task in `Today`, switch perspectives without losing focus or changing permissions, follow the work into `Products` (`Catalog` and `Capabilities`), and see which inherited policies, minimum assurance tiers, and mandatory conditions apply — including across shared components, multi-product repositories, multi-repository products, standalone libraries, and catalog-free repositories.

## What Changes

- **Product capabilities and catalog ownership (`okf/product`, `app/products`)**:
  - Recognize `type: Capability` in `ProductProfile` (read-only in Wave 5, with `archived: true` exclusion) with component links, availability status (`available`, `proposed`), link-graph relations, and `capability-invalid-component` validation.
  - Extend `ProductProfile` vocabulary with `components`, `availability`, `source_paths`, `risk_policy`, and `risk_classification` (avoiding collision with OKF's provenance `sources` key).
  - Add a lossless migration adapter for trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`) that preserves unknown attributes and untouched trial keys on round-trip edits.
  - Project capabilities, separate `shared_components` references (keeping `components` strictly for owned children so cascade archive/bin never touches shared components), declared ownership vs discovered links, and policy applicability in `list_products`.
- **Policy inheritance and applicability (`okf/product`, `app/products`)**:
  - Separate organizational authority (`OrganizationBaseline`, `SuiteAuthority`, `ProductAuthority`, `ComponentAuthority`, `CapabilityAuthority`, `WorkflowAuthority`, `InstalledBundle`) from category/scope/activity selectors, preserving `Active` vs `Proposed` policy status.
  - Combine applicable rules monotonically: retain the strongest applicable minimum assurance tier and every obligation, flag weakening attempts across overlapping scopes and explicit contradictions (`Require` vs `Prohibit` or conflicting categories), read workspace baseline policy from `[policy.baseline]` in `mission-control.toml`, and report missing required risk classifications as `Unknown`.
- **CLI and JSONL projection (`cli/product`, `cli/jsonl-output`)**:
  - Extend `product` (`0.2.0`) records with optional `shared_components`, `policy_summary`, and component `attributes`/`source_paths`/`policy_summary`, emit `product.capability` (`0.2.0`) records for declared capabilities, keep empty catalogs emitting zero lines by default, and add `--include-baseline` to emit a `product.policy_baseline` (`0.2.0`) record on catalog-free repositories.
- **Trial dictionary mapping (`app/data-dictionary`)**:
  - Support `skos:exactMatch` (equivalent) and `owl:differentFrom` (explicitly distinct) statements between local and installed standards terms, preserve mapping predicates during `add_dictionary_concept` upserts, and report unmapped same-label pairs through a non-fatal `ambiguities` channel so `show`, `add`, and `format` remain usable.
- **Connected work sources (`app/home`, `contracts/tool-registry`)**:
  - Add an open-closed `WorkSource` contract with opt-in GitHub assignments (`gh`) and a workspace-confined Jira JSON fixture configured under `[work]` in `mission-control.toml` / `mission-control.local.toml` (outside `workflow.toml`), exposed via `list_workspace_work` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly` in the tool registry).
  - Enforce explicit same-source and cross-source deduplication (requiring explicit link plus non-empty matching `activity` and `revision`), actor filtering with clear read-only behavior when actor identity is unknown, outage reporting without fabricating an empty queue, per-project monotonic `work_epoch` guards, and a single unambiguous fallback rule to the current pull-request feed when no personal work source is configured.
- **Today perspectives and Products Capabilities UI (`app/home`, `app/products`)**:
  - Add the five Home perspectives (`Product owner`, `Engineering director`, `Architect`, `Engineering lead`, `Engineer`) on `Today` with their starting questions, remove the obsolete `Owner` placeholder from the Home list column, and keep `Today` default and `Reviewer` (`My reviews`) disabled (`No view yet`) until Wave 6.
  - Preserve focused work item, resource selection, and actor permissions across persona switches, and allow opening a PRD, ADR, or charter document directly from its resource before a delivery run exists.
  - Add `Catalog | Capabilities` navigation inside `Products`, Policy & Applicability cards on suites/products/components/capabilities, and `< Back · <ID> in focus` return navigation from `Today`.
- **UI documentation, screenshots, bundle, and browser checks**:
  - Update `docs/guides/web-ui.md` and `docs/guides/product-layout.md` (with migration and rollback steps for the Mission Control catalog), capture real UI screenshots in `site/assets/screenshots/`, regenerate `pkgs/server/ui/bundle.mbt`, and verify desktop, mobile (390 px), and keyboard journeys in Chromium, WebKit, and Firefox.

### Out of Scope

- `My reviews`, RACI assignment resolution, quorum evaluation, delegation, and approval sign-off workflows (deferred to Wave 6).
- Authoring or mutating `type: Capability` documents through `save_product_resource` (capabilities are read-only in Wave 5).
- DRY finding comparison view, scoring rubric panel, and Rego transition replay across CLI and server (deferred to Wave 7).
- Live hosted Jira API integration, OAuth flows, or replacing external issue trackers.
- Enabling a blocking DRY production gate.
- Committing Mission Control's own unapproved charter text under `kb/mission-control/` on `main` (Wave 5 verifies the full Mission Control trial catalog structure — 1 suite, 2 products, 14 components including 4 shared, 6 capabilities — through dedicated acceptance fixtures and round-trip tests).

## Capabilities

### New Capabilities

- (none — extends existing durable capabilities)

### Modified Capabilities

- `okf/product`: Extend `ProductProfile` vocabulary with `components`, `availability`, `source_paths`, `risk_policy`, and `risk_classification`; add `type: Capability` (including archived exclusion), trial `x-*` field adapter, declared-vs-discovered ownership model, and pure policy inheritance and applicability engine.
- `app/products`: Project capabilities, separate `shared_components` references, and policy applicability in `list_products`, and add `Products` `Catalog | Capabilities` view with policy explanations and focused-work return navigation.
- `cli/product`: Expose capabilities, component custom attributes, policy summaries, and optional `--include-baseline` output in `mission-control product list` while keeping empty catalogs silent by default.
- `cli/jsonl-output`: Extend `product/0.2` schema with optional catalog/policy fields and add `product.capability/0.2` and `product.policy_baseline/0.2` record schemas.
- `app/home`: Add open-closed `WorkSource` contract (`[work]` in layered workspace config, GitHub assignments + Jira fixture), `list_workspace_work` RPC with per-project stale-reply protection and outage handling, five selectable Home personas preserving focused work and permissions, updated Home list column (`Today`, `Reviewer`), and direct PRD/ADR resource opening.
- `contracts/tool-registry`: Register `list_workspace_work` with `ReadOnly`, `WorkspaceScoped`, and fail-closed `ExternalOnly` exposure (56 commands total).
- `app/data-dictionary`: Support `skos:exactMatch` and `owl:differentFrom` mappings between local and standards terms without deleting local concepts, preserve mapping predicates during concept upserts, and report unmapped same-label pairs via a non-fatal `ambiguities` list.

## Tracking

- Campaign issue: [#184](https://github.com/moonrockz/mission-control/issues/184) (Wave 5: tasks `5.1–5.3`, `8.1`, `8.2` Today/Products journeys, and `8.4`).
- Delivery flow: Campaign flow with landing waves on `campaign/184-wave-5`.

## Impact

- **Published MoonBit modules affected**:
  - `moonrockz/okf` (`pkgs/okf/product/`)
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/app/`)
  - `moonrockz/mission-control-server` (`pkgs/server/core/`, `pkgs/server/`, `pkgs/server/ui/bundle.mbt`)
  - `moonrockz/mission-control-cli` (`apps/cli/command/`, `apps/cli/output/`, `apps/cli/schemas/`)
  - `moonrockz/mission-control-web` (`apps/web/state/`, `apps/web/home/`, `apps/web/products/`, `apps/web/chrome/`, `apps/web/connection/`, `apps/web/app.mbt`, `apps/web/theme/`)
- **Unpublished test modules affected**:
  - `tests/products-acceptance/`, `tests/products-laws/`, `tests/web-laws/`, `tests/launch-browser/`, `tests/cli-acceptance/`, `tests/tool-registry-acceptance/`, `tests/tool-registry-laws/`
- **Documentation & assets**:
  - `docs/guides/web-ui.md`, `docs/guides/product-layout.md`, `site/assets/screenshots/`
