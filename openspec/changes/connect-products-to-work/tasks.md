# Tasks

Track this wave in [issue #184](https://github.com/moonrockz/mission-control/issues/184) (Wave 5: `5.1–5.3`, `8.1`, `8.2` Today and Products journeys, and `8.4`).

## 1. Product capabilities, ownership, and policy inheritance (`5.1–5.2`)

- [ ] 1.1 Extend `pkgs/okf/product` with `ProductDocType::Capability`, trial catalog field adapter (`x-components`, `x-availability`, `x-source`, `x-risk-policy`, `x-risk-classification` alongside canonical keys), `capability-invalid-component` validation, and link-graph relations, and verify unit tests across all four targets (`mise exec -- moon test pkgs/okf/product`).
- [ ] 1.2 Implement the pure policy inheritance and applicability engine (`AssuranceTier`, `MandatoryCondition`, `AuthorityScope`, `RiskClassificationState`, `PolicySelector`, `PolicyRule`, conflict and non-weakening rules) in `pkgs/okf/product/policy.mbt`, and prove monotonicity, commutativity, associativity, idempotence, condition preservation, non-weakening, contradiction reporting, and missing-classification `Unknown` behavior with QuickCheck laws in `tests/products-laws/`.
- [ ] 1.3 Extend `pkgs/contracts/app/products.mbt`, `pkgs/server/core/products.mbt`, and `apps/cli/command/product.mbt` to project declared capabilities, declared-vs-discovered ownership, shared suite components, multi-product repositories, multi-repository products, standalone libraries, catalog-free baseline policy summaries, and full component custom attributes in `list_products` and `mission-control product list --format jsonl`, and verify end-to-end scenarios in `tests/products-acceptance/`.

## 2. Trial dictionary mapping and Mission Control catalog round trip (`5.3`)

- [ ] 2.1 Support `skos:exactMatch` mapping detection and unmapped ambiguous-label diagnostics between local and installed standards dictionary graphs in `pkgs/server/core/dictionary.mbt` and `pkgs/server/core/standards_dictionary.mbt` without deleting local concepts or changing untouched bytes, and verify in `tests/products-acceptance/` and `tests/cli-acceptance/`.
- [ ] 2.2 Verify the full Mission Control trial catalog structure (1 suite, 2 products, 14 components including 4 shared, 6 capabilities, and 7 local-to-governance dictionary mappings) round-trips losslessly through `list_products`, `save_product_resource`, `mission-control product list`, and dictionary loading without losing unknown attributes, and document the migration and rollback steps in `docs/guides/product-layout.md`.

## 3. Connected work sources contract: GitHub and Jira fixture (`8.1`)

- [ ] 3.1 Define `WorkItem`, `WorkSourceReport`, `WorkActorSummary`, `WorkspaceWorkReport`, and `list_workspace_work` wire contracts in `pkgs/contracts/app/work.mbt` and implement the open-closed `WorkSource` port, pure deduplication/permission-filtering/outage fold, `GhWorkSource` adapter, and workspace-confined `JiraFixtureWorkSource` adapter in `pkgs/server/core/work_sources.mbt` and `pkgs/server/`, verifying codec laws in `tests/products-laws/` and deduplication, permission filtering, containment refusal, outage preservation, and fallback in server and acceptance tests.

## 4. Home Today perspectives and Products Capabilities UI (`8.2`, `8.4`)

- [ ] 4.1 Extend `apps/web/state`, `apps/web/connection`, and `apps/web/app.mbt` with `HomePersona` (five perspectives), `work_epoch` stale-reply guard for `list_workspace_work`, `ProductsMode` (`Catalog | Capabilities`), `SelectedCapability`, focused work context preservation across persona switches and navigation, direct PRD/ADR document opening before a delivery run exists, and unified `@state.Action` entries; verify state transitions and persona/permission invariance laws in `apps/web/state` tests and `tests/web-laws/`.
- [ ] 4.2 Build the `Today` perspective header, connected `Action items` and focused work detail card (with source outage notices and one primary action per item), and `Products` `Catalog | Capabilities` view with Policy & Applicability cards and `< Back · <ID> in focus` return navigation in `apps/web/home/`, `apps/web/products/`, `apps/web/chrome/`, and `apps/web/theme/`, while keeping all seven strip items and `Reviewer` (`No view yet`) intact; verify `mise exec -- moon check apps/web --deny-warn --target js` and `mise exec -- moon test apps/web --target js`.
- [ ] 4.3 Update `docs/guides/web-ui.md`, capture real UI screenshots in `site/assets/screenshots/` from a neutral sample workspace, regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, add Playwright scenarios covering Today personas, GitHub/Jira fixture work items, outages, Products Capabilities, focused-work return, direct PRD/ADR opening, keyboard access, and 390 px mobile layout in `tests/launch-browser/`, and verify `mise run test:browser` (Chromium, WebKit, Firefox), `mise run checks -- draft user-docs-quality`, and `mise run build:site -- --main && mise run check:site`.

## Workflow follow-up

- Run independent `code-review`, Strict verification gate (`mise run check`, `mise run test:browser`), and `user-docs` doc review before archiving `connect-products-to-work` and opening the Wave 5 integration pull request.
