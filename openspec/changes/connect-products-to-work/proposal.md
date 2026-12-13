# Proposal

## Why

Mission Control can now install shared standards bundles (Waves 2 and 4) and produce revision-bound DRY source evidence (Wave 3), but teams still cannot follow work from a person's daily queue to the affected product, capability, component, source location, and effective governance policy. Today, the `Products` catalog omits declared capabilities and policy inheritance, `Home` has no persona perspectives or external work sources, and trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`) and local trial dictionary concepts lack a lossless migration adapter.

Wave 5 of campaign #184 connects the product catalog to real work so a person can inspect a GitHub assignment or Jira fixture task in `Today`, switch perspectives without losing focus or changing permissions, follow the work into `Products` (`Catalog` and `Capabilities`), and see which inherited policies, minimum assurance tiers, and mandatory conditions apply — including across shared components, multi-product repositories, multi-repository products, standalone libraries, and catalog-free repositories.

## What Changes

- **Product capabilities and catalog ownership (`okf/product`, `app/products`)**:
  - Recognize `type: Capability` in `ProductProfile` with component links, availability status (`available`, `proposed`), link-graph relations, and `capability-invalid-component` validation.
  - Project capabilities, shared suite components, declared ownership (`repository`, `x-source` / `sources`, explicit links) separately from discovered links, and policy applicability in `list_products` and CLI `product list`.
  - Add a lossless migration adapter for trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`) that preserves unknown frontmatter attributes on round-trip edits.
- **Policy inheritance and applicability (`okf/product`, `app/products`)**:
  - Separate organizational authority from selector applicability across suites, products, components, capabilities, source paths, and workflow activities.
  - Combine applicable rules monotonically: retain the strongest applicable minimum assurance tier and every mandatory condition, report contradictions explicitly, use the configured baseline for catalog-free repositories, and report missing required risk classifications as `Unknown` rather than low risk.
- **Trial dictionary mapping (`app/data-dictionary`)**:
  - Support reviewed mappings (`skos:exactMatch`) from trial local dictionary identifiers to installed governance bundle identifiers without deleting local concepts or altering untouched bytes, and diagnose unmapped ambiguous labels.
- **Connected work sources (`app/home`)**:
  - Add an open-closed `WorkSource` contract with a GitHub assignments adapter (`gh`) and a workspace-confined Jira JSON fixture adapter, exposed via a new `list_workspace_work` RPC.
  - Enforce explicit deduplication, permission filtering, outage reporting (preserving actor permissions and available sources), monotonic reply guards against stale/out-of-order refreshes, and fallback to the current project pull-request feed when no work source is configured.
- **Today perspectives and Products Capabilities UI (`app/home`, `app/products`)**:
  - Add the five Home perspectives (`Product owner`, `Engineering director`, `Architect`, `Engineering lead`, `Engineer`) on `Today` with their starting questions while keeping `Today` as the default view and `Reviewer` (`My reviews`) disabled until Wave 6.
  - Preserve focused work item, resource selection, and actor permissions across persona switches, and allow opening a PRD, ADR, or charter document directly from its resource before a delivery run exists.
  - Add `Catalog | Capabilities` navigation inside `Products`, policy applicability cards on suites/products/components/capabilities, and `< Back · <ID> in focus` return navigation from `Today`.
- **UI documentation, screenshots, bundle, and browser checks**:
  - Update `docs/guides/web-ui.md` and `docs/guides/product-layout.md` (with migration and rollback steps for the Mission Control catalog), capture real UI screenshots in `site/assets/screenshots/`, regenerate `pkgs/server/ui/bundle.mbt`, and verify desktop, mobile (390 px), and keyboard journeys in Chromium, WebKit, and Firefox.

### Out of Scope

- `My reviews`, RACI assignment resolution, quorum evaluation, delegation, and approval sign-off workflows (deferred to Wave 6).
- DRY finding comparison view, scoring rubric panel, and Rego transition replay across CLI and server (deferred to Wave 7).
- Live hosted Jira API integration, OAuth flows, or replacing external issue trackers.
- Enabling a blocking DRY production gate.
- Committing Mission Control's own unapproved charter text under `kb/mission-control/` on `main` (Wave 5 verifies the full Mission Control trial catalog structure — 1 suite, 2 products, 14 components including 4 shared, 6 capabilities — through dedicated acceptance fixtures and round-trip tests).

## Capabilities

### New Capabilities

- (none — extends existing durable capabilities)

### Modified Capabilities

- `okf/product`: Add `type: Capability`, trial catalog field adapter, declared-vs-discovered ownership model, and pure policy inheritance and applicability engine.
- `app/products`: Project capabilities and policy applicability in `list_products` and CLI `product list`, and add `Products` `Catalog | Capabilities` view with policy explanations and focused-work return navigation.
- `app/home`: Add open-closed `WorkSource` contract (GitHub assignments + Jira fixture), `list_workspace_work` RPC with stale-reply protection and outage handling, five selectable Home personas preserving focused work and permissions, and direct PRD/ADR resource opening.
- `app/data-dictionary`: Support explicit reviewed mappings from trial local dictionary identifiers to shared governance terms without deleting local concepts, and diagnose unmapped ambiguous labels.

## Tracking

- Campaign issue: [#184](https://github.com/moonrockz/mission-control/issues/184) (Wave 5: tasks `5.1–5.3`, `8.1`, `8.2` Today/Products journeys, and `8.4`).
- Delivery flow: Campaign flow with landing waves on `campaign/184-wave-5`.

## Impact

- **Published MoonBit modules affected**:
  - `moonrockz/okf` (`pkgs/okf/product/`)
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/app/`)
  - `moonrockz/mission-control-server` (`pkgs/server/core/`, `pkgs/server/`, `pkgs/server/ui/bundle.mbt`)
  - `moonrockz/mission-control-cli` (`apps/cli/command/`, `apps/cli/output/`)
  - `moonrockz/mission-control-web` (`apps/web/state/`, `apps/web/home/`, `apps/web/products/`, `apps/web/chrome/`, `apps/web/connection/`, `apps/web/app.mbt`, `apps/web/theme/`)
- **Unpublished test modules affected**:
  - `tests/products-acceptance/`, `tests/products-laws/`, `tests/web-laws/`, `tests/launch-browser/`, `tests/cli-acceptance/`
- **Documentation & assets**:
  - `docs/guides/web-ui.md`, `docs/guides/product-layout.md`, `site/assets/screenshots/`
