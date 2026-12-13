# Design

## Context

See [proposal.md](proposal.md) for the Wave 5 motivation and scope inside campaign #184.

Today:
- `pkgs/okf/product/profile.mbt` defines `ProductDocType` (`Product`, `ProductSuite`, `Component`, `Charter`, `Requirements`) and validates charters, versions, suites, and connections. It does not recognize `type: Capability`, does not parse risk policies or classifications, and does not distinguish declared source ownership from discovered links.
- `pkgs/server/core/products.mbt` and `pkgs/contracts/app/products.mbt` project suites, products, components, and custom `attributes` through `list_products`, while `apps/cli/command/product.mbt` (`ProductComponentSummary`) omits component custom attributes and capabilities.
- `pkgs/server/core/intrinsic_vocabulary.mbt` already exposes `mc:SourceCode` and `mc:Capability`, and `pkgs/server/core/standards_dictionary.mbt` loads locked governance vocabularies (Waves 2 and 4).
- `apps/web/state/home.mbt` and `apps/web/home/today.mbt` show `Today` from `list_runs` (with `Owner` and `Reviewer` marked `No view yet`), and `apps/web/app.mbt` uses `read_epoch` (`ScopedReply`) and `run_epoch` (`ActivityReply`) to guard stale workspace and run responses.

## Goals / Non-Goals

**Goals:**
- Model capabilities, declared ownership, risk classifications, and policy inheritance as pure four-target algebraic types in `pkgs/okf/product` and `pkgs/contracts/app`.
- Connect GitHub assignments and a workspace-confined Jira fixture behind an open-closed `WorkSource` port with explicit outage reporting, permission preservation, deduplication, and monotonic reply ordering.
- Deliver the five `Today` persona perspectives and `Products` (`Catalog | Capabilities`) views in `apps/web` while keeping all seven strip items, existing Today tables, and `Reviewer` (`No view yet`) intact.
- Preserve existing trial catalog files (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`) and local trial dictionary concepts byte-identically on round-trip edits and migrations.

**Non-Goals:**
- `My reviews` approval routing, RACI delegation, quorum evaluation, or sign-off mutations (Wave 6).
- DRY source comparison UI, scoring rubric panel, or Rego transition replay (Wave 7).
- Live Jira HTTP/OAuth client or hosted registry.
- Changing existing default SDLC gates or enabling blocking DRY enforcement.

## Decisions

### Worked Flow

The [Wave 5 data flow](#wave-5-data-flow) traces a work item (`MC-214`) from its work source through catalog resolution and policy inheritance into `Today` and `Products`.

#### Wave 5 data flow

```mermaid
flowchart TD
  WS[WorkSource port: GitHub CLI + Jira Fixture] --> WF[Pure work fold: permission filter, dedup, outage report]
  CAT[OKF ProductProfile + trial field adapter] --> POL[Pure policy engine: authority + selectors -> floor + obligations]
  CAT --> PR[list_products: suites, products, components, capabilities, policy]
  WF --> WR[list_workspace_work: actor, sources, work items + catalog/doc links]
  POL --> PR
  POL --> WR
  PR --> UIP[Products: Catalog and Capabilities views + Policy card]
  WR --> UIT[Home / Today: 5 Personas, Action items, Focused work card]
  UIT -- "Focus work item -> Capability / Component / Doc" --> UIP
  UIP -- "< Back · ID in focus" --> UIT
```

### CAT-1. Capabilities, declared ownership, and trial field adapter in `okf/product`

Extend `ProductDocType` with `Capability` (matching `type: Capability` or `type: Product Capability`, case-insensitive). Keep existing `ProductProfile` vocabulary keys compatible with existing reserved-key collision tests by recognizing `components`, `availability`, `sources`, `risk_policy`, and `risk_classification` as canonical catalog metadata while reading trial `x-components`, `x-availability`, `x-source`, `x-risk-policy`, and `x-risk-classification` through a pure `CatalogFieldAdapter`.

- **Precedence**: When both a canonical key and its trial `x-*` key appear on one document, the canonical key wins. Untouched trial keys and unknown `x-*` attributes stay byte-identical on lossless edits (`pkgs/okf/product/authoring.mbt`).
- **Validation**: `ProductProfile` resolves every target in `components` / `x-components` with `resolve_path_ref`, emits link-graph relations (`capability_component`), and emits `capability-invalid-component` (Warning) if a target is missing, archived, or not `type: Component`.
- **Declared ownership vs discovered links**: Represent links with a closed `LinkProvenance` enum (`Declared` | `Discovered`). A component attached to `product: /suite.md` (a `ProductSuite`) is marked `shared_with_suite = true` and projected onto both the suite and every member product that references it via capabilities or connections without duplicating the component identity `(bundle_label, document_path)`. Multiple repositories (`repository: [...]`) and multiple products sharing one repository keep explicit `declared_sources` (`sources` / `x-source`) separate from any `Discovered` repository-URL matches.
- **Alternative considered**: Storing capabilities only as custom attributes on products. Rejected because capabilities span multiple products and shared components (for example, `Find reusable code` spans both `Mission Control` and `Mission Control Tools` plus shared components), and need first-class link validation and graph relations.

### POL-1. Pure policy inheritance and applicability engine

Implement a pure, four-target policy evaluation module (`pkgs/okf/product/policy.mbt`) with DMMF domain types:

- `AssuranceTier`: closed ordered enum `SeparateActors` (rank 1) < `IndependentReview` (rank 2) < `IndependentHumanApproval` (rank 3).
- `MandatoryCondition`: smart-constructed non-empty trimmed identifier (such as `quorum`, `security-sign-off`, `fresh-ai-context`).
- `AuthorityScope`: closed enum `OrganizationBaseline` | `SuiteAuthority(ref)` | `ProductAuthority(ref)` | `WorkflowAuthority(name)` | `InstalledBundle(id)`.
- `RiskClassificationState`: discriminated union `Classified(scheme~, category~, reason~, provenance~)` | `MissingRequired(scheme~, reason~)` | `NotRequired`.
- `PolicyRule`: carries explicit `authority : AuthorityScope`, `selector : PolicySelector` (suite, product, component, capability, source path prefix, workflow activity), `minimum : AssuranceTier`, `conditions : ReadOnlyArray[MandatoryCondition]`, and `requires_classification : Bool`.
- **Combination laws** (verified with QuickCheck property laws in `tests/products-laws/`):
  - **Monotone join**: `effective_minimum = max(r.minimum)` across all matching rules. Commutative, associative, and idempotent.
  - **Condition union**: `effective_conditions = union(r.conditions)` in canonical sorted order. A higher assurance tier never drops a mandatory condition from another matching rule.
  - **Non-weakening**: If an `InstalledBundle` or narrower child scope declares a minimum lower than an enclosing `OrganizationBaseline`, `SuiteAuthority`, or `ProductAuthority` for the same selector, evaluation retains the stronger inherited minimum and records a `PolicyConflict::WeakeningAttempted` diagnostic.
  - **Contradictions**: If two equal-authority rules declare conflicting mandatory requirements or contradictory risk categories for the same scheme, evaluation retains the strictest obligation and emits `PolicyConflict::Contradiction` naming both authorities.
  - **Catalog-free fallback and unknown classification**: When a workspace has zero catalog bundles, evaluation applies the configured baseline rule (`OrganizationBaseline`). When any applicable rule sets `requires_classification = true` and the target resource has no matching classification, evaluation reports `ClassificationState::MissingRequired` (`Unknown`) and flags the decision as pending review — never downgrading to `SeparateActors` (low risk).
- **Alternative considered**: Running Rego for every catalog inspection in `list_products`. Rejected because Rego transition replay belongs to Wave 7 (`POL-1` full Rego input) and keeping catalog policy resolution pure in `pkgs/okf/product` guarantees zero-I/O, fast, deterministic projections on all four targets and exact algebraic law testing.

### MIG-1. Trial dictionary identifier mapping without deleting local concepts

In `pkgs/server/core/dictionary.mbt` and `pkgs/server/core/standards_dictionary.mbt`:
- Parse `skos:exactMatch` statements on local dictionary concepts (already supported by `@rdf` Turtle/RDF parsers; expose `exact_matches : ReadOnlyArray[String]` on `WireDictionaryConcept`).
- When a local graph and a locked standards graph both define a concept with the same case-folded preferred label and different IRIs:
  - If the local concept declares `skos:exactMatch` pointing to the standards concept IRI (or vice versa), suppress ambiguity diagnostics and record the resolved mapping while keeping both concepts and original file bytes untouched.
  - If no explicit `skos:exactMatch` exists, emit a clear diagnostic in `dictionary.problems` naming both IRIs and origins (`ambiguous-label: ...`) without deleting or hiding either term.
- Keep `dictionary format` and `add_dictionary_concept` lossless with respect to `skos:exactMatch` triples.

### WRK-1. Open-closed `WorkSource` contract, Jira fixture, and outage safety

Add `pkgs/contracts/app/work.mbt` (wire DTOs with standard union encoding) and `pkgs/server/core/work_sources.mbt` (pure `Inquiry`-based port and folding logic), wired through a new server RPC `list_workspace_work`:

- **Open-closed port**: `pub(open) trait WorkSource` with `source_kind(Self) -> @app.WorkSourceKind`, `source_label(Self) -> String`, and `fetch_work(Self, FolderPath, WorkQueryContext) -> Inquiry[WorkSourceFetchResult]`.
- **GitHub adapter (`GhWorkSource`)**: Uses the existing `gh` CLI isolation conventions (no interactive prompts, bounded output/timeout) to query active login (`gh api user --jq .login` / `gh auth status`), assigned open issues (`gh issue list --assignee @me --json ...`), and open pull requests. If `gh` is missing, unauthenticated, or fails, returns `Unavailable(reason~)` without throwing or inventing an empty queue.
- **Jira fixture adapter (`JiraFixtureWorkSource`)**: Reads an explicitly configured workspace-relative JSON fixture path from `.mission-control/workflow.toml` (`[work] jira_fixture = "..."`, default none). Enforces strict workspace containment via `RealPath` + `containment_root.contains(real)` and a bounded read limit (1 MiB). Symlink escapes, `..` traversal, missing files, or invalid JSON return `Unavailable(reason~)` with zero reads outside the workspace.
- **Deduplication**: Two items from different sources merge into one `WorkItem` ONLY when one carries an explicit `external_link` matching the other's canonical external ID AND both match on `activity` and `revision`. Merged items keep all `source_links` and count once in `Action items`. Unlinked items with similar titles are never merged.
- **Permission & outage safety**: `WorkActorSummary` (`Authenticated(login~, sources~)` | `ReadOnly(reason~)` | `Unavailable(reason~)`) comes strictly from source auth results. Outage of one source never hides items from other available sources, never widens actor permissions, and carries `last_refreshed_at` so the UI displays stale/outage status truthfully.
- **Reply ordering in UI**: `apps/web/state` maintains a dedicated monotonic `work_epoch : Int32` incremented on every `list_workspace_work` dispatch, workspace switch, or manual refresh. `apps/web/app.mbt` tags work replies in a dedicated `WorkReply(Int32, ...)` message so late/out-of-order replies are discarded even when `read_epoch` and `run_epoch` match.
- **Fallback**: When neither GitHub assignments nor a Jira fixture is enabled/available for personal items, `Today` retains its existing open pull request action items and tracked run feed unchanged.

### UI-1. Today perspectives, Products Capabilities, and direct document opening

- **Seven strip items unchanged**: `Home` (`1`), `Products` (`2`), `Intent` (`3`), `Delivery` (`4`), `Knowledge` (`5`), `Agents` (`6`), `Process` (`7`).
- **Home (`Today`)**:
  - Keep `Today` as the initial view and keep `Reviewer` (`My reviews`) visible as `No view yet` / `aria-disabled="true"` in the Home list column until Wave 6.
  - Add `HomePersona` (`ProductOwner`, `EngineeringDirector`, `Architect`, `EngineeringLead`, `Engineer`) selectable via an accessible persona switcher in the `Today` header (and command palette via `@state.Action`). Default persona is `Engineer` (or the last chosen persona in session state).
  - Each persona displays its starting question (`Are we building the right things?`, `Where are our delivery and quality risks?`, `Are our implementations consistent with our architecture?`, `What is preventing the team from delivering?`, `What should I work on, and what can I reuse?`) and orders/highlights relevant items, while keeping `focused_work_id`, linked product/capability selection, and `WorkActorSummary` permissions strictly invariant across switches.
  - Unified `Action items` panel shows connected work items (when configured) alongside `Stuck` / `Off plan` runs (or fallback open PRs when no work source is configured), with one primary action per item and a detail panel for the focused work item linking its Product, Capability, Component, effective Policy summary, and any linked PRD/ADR documents.
  - Clicking a linked PRD, ADR, or charter document opens it directly in `Knowledge` via existing `open_kb_document_from_elsewhere` even when the workspace has zero delivery runs, pushing a history entry so `< Back` returns to `Today`.
- **Products (`Catalog | Capabilities`)**:
  - Add `ProductsMode` (`Catalog` | `Capabilities`) with an accessible `tablist` / segmented control (`Catalog`, `Capabilities`) in `Products`, plus a `SelectedCapability(String, String)` selection variant keyed by `(bundle_label, document_path)`.
  - In `Capabilities` mode, show all declared capabilities with `available` / `proposed` badges and contributing component counts; selecting one displays its outcome, contributing components (clickable into `Catalog`), declared source paths, linked documents (clickable into `Knowledge`), and effective Policy & Applicability summary.
  - In `Catalog` mode, add a Policy & Applicability section to Suite, Product, and Component detail views showing declared ownership vs discovered links, shared component badge, inherited minimum assurance, mandatory conditions, and any `Unknown` classification or conflict warnings.
  - When arriving in `Products` from a focused work item in `Today`, display `< Back · <ID> in focus` returning to `Today` with the same work item selected and focus restored.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Adding canonical keys (`components`, `availability`, `sources`, `risk_policy`, `risk_classification`) to `ProductProfile` could collide with existing custom-attribute tests | Check all existing `okf/product` and `products-laws` tests; keep `x-*` keys parsed via adapter without marking them invalid, and ensure reserved-key guard tests remain explicit and green. |
| Calling `gh` during `list_workspace_work` on CI runners without auth or network could slow down or break tests | Cache source results per workspace with short TTL, respect existing `GitHubSource` injection for tests, and return `Unavailable` immediately on missing binary or auth error. |
| Late `list_workspace_work` replies overwriting a newer refresh on the same workspace | Dedicated monotonic `work_epoch` checked before applying any work reply, tested in `apps/web/state` and `tests/web-laws/`. |
| Persona switcher accidentally changing action availability or dropping selection | Keep `WorkActorSummary` completely separate from `HomePersona`, never gate permissions on `HomePersona`, and verify invariance with property laws in `tests/web-laws/` and Playwright tests. |
| Existing `app/home` browser tests asserting `Today` and `Reviewer` (`No view yet`) regress | Preserve `Today` as initial view, preserve all existing four counters, `Work in flight`, `Parked (N)`, `Recent`, and `Reviewer` (`No view yet`) while layering personas and work items cleanly. |

## Migration Plan

1. **Trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`)**:
   - Deploy the read adapter first so existing trial catalogs (such as the Mission Control trial catalog) project capabilities, source paths, and risk policies with zero file edits required.
   - To migrate a document to canonical keys (`components`, `sources`, `availability`, `risk_policy`, `risk_classification`), add the canonical key, verify `mission-control product list --format jsonl` matches the expected projection, then remove the `x-*` alias.
   - **Rollback**: Re-add the `x-*` key (or `git checkout` the document); because unknown attributes and untouched keys are preserved byte-identically, no data is lost.
2. **Trial dictionary concepts (`.mission-control/dictionary/local.ttl`)**:
   - Install the governance standards bundle (`mission-control-tools standards install`).
   - Add `skos:exactMatch` statements on each trial local concept (`local:capability`, `local:independence-assurance-level`, `local:participation-rule`, `local:raci-assignment`, `local:reviewer`, `local:risk-classification`, `local:separation-of-duties`) pointing to its `https://moonrockz.org/standards/governance#<slug>` IRI without deleting the local concept.
   - Run `mission-control dictionary format` and verify zero ambiguous-label diagnostics.
   - **Rollback**: Remove the `skos:exactMatch` triples or restore the previous `.mission-control/standards.lock.json` and `.mission-control/dictionary/local.ttl`; local concepts and identifiers remain intact throughout.
