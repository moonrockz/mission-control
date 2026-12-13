# Design

## Context

See [proposal.md](proposal.md) for the Wave 5 motivation and scope inside campaign #184.

Today:
- `pkgs/okf/fields.mbt` owns the built-in OKF provenance key `sources` (validated by `source-incomplete` in `pkgs/okf/rules.mbt`). `pkgs/okf/product/profile.mbt` defines `ProductDocType` (`Product`, `ProductSuite`, `Component`, `Charter`, `Requirements`) and validates charters, versions, suites, and connections.
- `pkgs/server/core/products.mbt` and `pkgs/server/core/products_authoring.mbt` project suites, products, and owned `components`, where `active_descendants_of` treats every entry in `product.components` as an owned child for `Cascade` and `RefuseIfActiveChildren`.
- `pkgs/server/core/dictionary.mbt` treats any item in `dictionary.problems` as a fatal load error for `dictionary show`, `add`, and `format`, and `merge_local_concept_turtle` replaces all prior quads of an upserted subject.
- `pkgs/server/operations.mbt` (`save_workspace_workflow`) rewrites `.mission-control/workflow.toml` with only `[workflow]` keys, whereas `mission-control.toml` and `mission-control.local.toml` hold layered workspace settings via `moon-lander-config`.
- `pkgs/contracts/app/tool_registry.mbt` registers all 55 server commands with `ToolEffect`, `ToolScope`, and fail-closed `ToolExposure`.
- `apps/web/state/home.mbt` has `HomeView::all() = [Today, PersonaView(Owner), PersonaView(Reviewer)]`, and `apps/web/state/runs.mbt` queues per-project calls with concurrency limit 4.

## Goals / Non-Goals

**Goals:**
- Model capabilities, declared source paths, risk policies, risk classifications, and policy inheritance as pure four-target algebraic types in `pkgs/okf/product` and `pkgs/contracts/app`.
- Keep `DeclaredProduct.components` strictly for owned children and expose shared component references separately so cascade archive/bin never affects shared components.
- Connect opt-in GitHub assignments and a workspace-confined Jira fixture behind an open-closed `WorkSource` port configured in `mission-control.toml` / `mission-control.local.toml`, registered as `ExternalOnly` in the tool registry, with explicit outage handling, actor filtering, deduplication, and per-project `work_epoch` guards.
- Deliver the five `Today` persona perspectives and `Products` (`Catalog | Capabilities`) views in `apps/web` while keeping all seven strip items, existing Today tables, and `Reviewer` (`No view yet`) intact.

**Non-Goals:**
- `My reviews` approval routing, RACI delegation, quorum evaluation, or sign-off mutations (Wave 6).
- Authoring/mutating `type: Capability` via `save_product_resource` (capabilities are read-only in Wave 5).
- DRY source comparison UI, scoring rubric panel, or Rego transition replay (Wave 7).
- Live Jira HTTP/OAuth client or hosted registry.

## Decisions

### Worked Flow

The [Wave 5 data flow](#wave-5-data-flow) traces a work item (`MC-214`) from its configured work source through catalog resolution and policy inheritance into `Today` and `Products`.

#### Wave 5 data flow

```mermaid
flowchart TD
  CFG[mission-control.toml: work and policy.baseline] --> WS[WorkSource port: GitHub CLI + Jira Fixture]
  CFG --> POL[Pure policy engine: authority + category/scope selectors]
  WS --> WF[Pure work fold: actor filter, same/cross-source dedup, outages]
  CAT[OKF ProductProfile + trial x-* adapter] --> POL
  CAT --> PR[list_products: suites, products, owned components, shared_components, capabilities, policy]
  WF --> WR[list_workspace_work: ExternalOnly RPC, actor, sources, items]
  POL --> PR
  POL --> WR
  PR --> UIP[Products: Catalog and Capabilities views + Policy card]
  WR --> UIT[Home / Today: 5 Personas, Action items, Focused work card]
  UIT -- "Focus work item -> Capability / Component / Doc" --> UIP
  UIP -- "< Back · ID in focus" --> UIT
```

### CAT-1. Capabilities, `source_paths`, shared components, and trial adapter in `okf/product`

Extend `ProductDocType` with `Capability` (matching `type: Capability` or `type: Product Capability`, case-insensitive).

- **Recognized vocabulary keys**: Add `components`, `availability`, `source_paths`, `risk_policy`, and `risk_classification` to `ProductProfile::vocabulary()`. Do NOT use `sources`, because OKF core already owns `sources` for document provenance (`source-incomplete`). Compatibility note: because these five keys become recognized `ProductProfile` keys, custom attributes with those exact names are no longer projected into raw `attributes` or allowed as arbitrary custom keys, whereas trial `x-*` keys (`x-components`, `x-availability`, `x-source`, `x-risk-policy`, `x-risk-classification`) remain preserved in `attributes` AND read via `CatalogFieldAdapter`.
- **Precedence and lossless round trip**: When both a canonical key and its trial `x-*` key appear on one document, the canonical key wins. Untouched trial keys and unknown `x-*` attributes stay byte-identical on lossless patches in `pkgs/okf/product/authoring.mbt`. A document using OKF provenance `sources:` declares zero `source_paths`.
- **Capability validation and archive**: `ProductProfile` resolves every target in `components` / `x-components` via `resolve_path_ref`, emits link-graph relations (`capability_component`), and emits `capability-invalid-component` (Warning) for unresolved, archived, or non-component targets. A `type: Capability` document with `archived: true` skips active validation and is projected into `archived_capabilities` rather than active `capabilities`. Capabilities are read-only in Wave 5 (`ProductResourceKind` remains `Product | Suite | Component`).
- **Owned vs shared components**: Keep `DeclaredProduct.components` strictly for **owned child components** (invariant: every active component appears in at most one `DeclaredProduct.components` list, so `active_descendants_of` on `Cascade` / `RefuseIfActiveChildren` never touches a shared component). Add `shared_components : ReadOnlyArray[ProductRef]` on `DeclaredProduct` (defaulting to `[]` in `FromJson`) for suite-owned components referenced by a member product's capabilities or connections.
- **Declared ownership vs discovered links**: Tag links with closed `LinkProvenance` (`Declared` | `Discovered`). Multiple repositories (`repository: [...]`) and multiple products sharing one repository keep `source_paths` (`source_paths` / `x-source`) strictly `Declared` and never infer declared ownership from a shared repository URL alone.

### POL-1. Pure policy inheritance, concrete formats, and applicability engine

Implement a pure, four-target policy engine in `pkgs/okf/product/policy.mbt` with DMMF domain types:

- **Frontmatter formats (`risk_policy` / `x-risk-policy` and `risk_classification` / `x-risk-classification`)**:
  - `risk_policy` / `x-risk-policy` mapping:
    - `status`: `"active"` (default) or `"proposed"` (`PolicyStatus::Active | Proposed`). Proposed policies are evaluated and reported with `Proposed` status without changing the enforced `Active` floor.
    - `scheme`: non-empty scheme identifier (for example `"mission-control-impact-v1"`).
    - `requires_classification`: optional boolean (default `false`).
    - `minimum-assurance` (or `minimum_assurance`): mapping from category name (such as `local`, `shared`, `critical`) to tier (`1` / `"separate-actors"`, `2` / `"independent-review"`, `3` / `"independent-human-approval"`), OR a single tier when unscoped by category.
    - `mandatory-conditions` (or `mandatory_conditions`): optional list of obligations (`"quorum"`, `"require:quorum"`, `"prohibit:self-merge"`) or category-keyed map of obligation lists.
  - `risk_classification` / `x-risk-classification` mapping:
    - `status`: `"active"` (default) or `"proposed"`.
    - `scheme`: non-empty scheme identifier.
    - `category`: non-empty category name (such as `"shared"`).
    - `reason`: optional explanation text.
- **Baseline configuration format**: Read `[policy.baseline]` and optional `[[policy.activities]]` from layered `mission-control.toml` / `mission-control.local.toml`:
  - `[policy.baseline]`: `scheme` (default `"default"`), `minimum_assurance` (default `"separate-actors"`), `requires_classification` (default `false`), `mandatory_conditions` (default `[]`).
  - `[[policy.activities]]`: `activity`, `scheme` (optional), `minimum_assurance`, `requires_classification` (optional), `mandatory_conditions` (optional).
- **Domain types**:
  - `AssuranceTier`: `SeparateActors` (rank 1) < `IndependentReview` (rank 2) < `IndependentHumanApproval` (rank 3).
  - `PolicyObligation`: `Require(ConditionId)` | `Prohibit(ConditionId)` where `ConditionId` is a smart-constructed non-empty trimmed identifier.
  - `AuthorityScope`: `OrganizationBaseline` (rank 5) | `WorkflowAuthority(String)` (rank 5) | `SuiteAuthority(ProductRef)` (rank 4) | `ProductAuthority(ProductRef)` (rank 3) | `ComponentAuthority(ProductRef)` (rank 2) | `CapabilityAuthority(ProductRef)` (rank 2) | `InstalledBundle(String)` (rank 1).
  - `PolicySelector`: optional `suite`, `product`, `component`, `capability`, `source_prefix`, `activity`, and `categories : ReadOnlyArray[String]` (empty matches any category; non-empty matches the target's classification category under `rule.scheme`).
  - `RiskClassificationState`: `Classified(scheme~, category~, reason~, status~, provenance~)` | `MissingRequired(scheme~, reason~)` | `NotRequired`.
- **Combination laws** (proved with QuickCheck in `tests/products-laws/`):
  - **Monotone join**: `effective_minimum = max(r.minimum)` over all matching `Active` rules (and separately computed `proposed_minimum` when `Proposed` rules raise the floor). Commutative, associative, and idempotent.
  - **Obligation union**: `effective_obligations = union(r.obligations)` in canonical sorted order. A higher tier never drops a mandatory obligation from another matching rule.
  - **Non-weakening across overlapping scopes**: Whenever a matching lower-authority rule (for example `ComponentAuthority` or `InstalledBundle`) specifies a `minimum` strictly lower than a matching higher-authority rule (for example `SuiteAuthority`, `ProductAuthority`, or `OrganizationBaseline`) for the same evaluated target, evaluation retains the higher minimum and records `PolicyConflict::WeakeningAttempted`.
  - **Precise contradictions**: Evaluation records `PolicyConflict::Contradiction` when (a) two matching active rules specify `Require(c)` and `Prohibit(c)` for the same `ConditionId`, OR (b) two active classifications for the same target and `scheme` assign different categories.
  - **Catalog-free fallback and unknown classification**: With zero catalog bundles, `[policy.baseline]` applies. When any matching rule has `requires_classification = true` and the target lacks an active classification for that `scheme`, evaluation reports `ClassificationState::MissingRequired` (`Unknown`) and flags review pending rather than assuming low risk.

### MIG-1. Non-fatal dictionary ambiguity, `skos:exactMatch`, and `owl:differentFrom`

In `pkgs/server/core/dictionary.mbt` and `pkgs/server/core/standards_dictionary.mbt`:
- Expose `exact_matches : ReadOnlyArray[String]` and `different_from : ReadOnlyArray[String]` on `WireDictionaryConcept` (both defaulting to `[]` in `FromJson`), parsed from `skos:exactMatch` and `owl:differentFrom` quads.
- Add a dedicated non-fatal `ambiguities : ReadOnlyArray[WireDictionaryAmbiguity]` field on `WorkspaceDictionary` (defaulting to `[]` in `FromJson`). Never push same-label pairs into `dictionary.problems`, so `dictionary show`, `add`, and `format` exit 0 and remain writable even when unmapped pairs exist (such as `role#reviewer` alongside `governance#reviewer`).
- When a local graph and an installed standards graph both define concepts with the same case-folded preferred label and different IRIs:
  - If either concept declares `skos:exactMatch` OR `owl:differentFrom` referencing the other IRI, emit no ambiguity entry for that pair.
  - Otherwise, emit one `WireDictionaryAmbiguity` naming the label and both `(iri, graph_id, origin)` entries without deleting or hiding either term.
- Update `merge_local_concept_turtle` so upserting an existing local concept by `pref_label` preserves existing `skos:exactMatch`, `owl:differentFrom`, and `dcterms:isReplacedBy` quads on that subject instead of dropping them.

### CLI-1. Backward-compatible CLI product and JSONL schemas

- Keep `apps/cli/schemas/product/0.2.json` backward-compatible by adding optional `shared_components` and `policy_summary` to `product` records and optional `attributes`, `source_paths`, and `policy_summary` to nested `ProductComponentSummary` objects.
- Add `apps/cli/schemas/product.capability/0.2.json` (`product.capability` record at `v: "0.2.0"`) emitted after products and standalone components when a workspace declares active capabilities.
- Add `apps/cli/schemas/product.policy_baseline/0.2.json` (`product.policy_baseline` record at `v: "0.2.0"`), emitted ONLY when `--include-baseline` is passed to `mission-control product list`. Without `--include-baseline`, a workspace with zero products, zero standalone components, and zero capabilities writes zero JSONL lines (preserving `cli/product` "Empty JSONL list").

### WRK-1. Open-closed `WorkSource` contract, `[work]` config, exposure, and deduplication

Add `pkgs/contracts/app/work.mbt` and `pkgs/server/core/work_sources.mbt`, wired via `list_workspace_work`:

- **Configuration location**: Read `[work]` from layered **`mission-control.toml` / `mission-control.local.toml`** (never `.mission-control/workflow.toml`, which `save_workspace_workflow` overwrites):
  - `github_assignments : Bool` (default `false` — opt-in so existing workspaces keep their open-PR `Action items` feed until enabled).
  - `jira_fixture : String?` (optional workspace-relative path to a JSON fixture file; default `None`).
  - `actor : String?` (optional explicit actor identifier such as `"ada"` or `"human:ada@example.org"` for offline/fixture-only filtering when GitHub login is absent).
- **Tool registry registration**: Register `list_workspace_work` in `pkgs/contracts/app/tool_registry.mbt` (total 56 commands) with `effect: ReadOnly`, `scope: WorkspaceScoped`, `exposure: ExternalOnly` (fail-closed: personal login and assignments are not exposed to hosted agents), `namespace: "work"`.
- **Open-closed port**: `pub(open) trait WorkSource` with `source_kind`, `source_label`, and `fetch_work(FolderPath, WorkQueryContext) -> Inquiry[WorkSourceFetchResult]`.
- **GitHub adapter (`GhWorkSource`)**: Active only when `github_assignments = true`. Reads active login via `gh api user --jq .login`, assigned open issues via `gh issue list --assignee @me --json number,title,url,state,updatedAt,labels,body,assignees`, and assigned/review-requested open PRs via `gh pr list --search "is:open assignee:@me" --json number,title,url,state,updatedAt,headRefOid,headRefName,isDraft,labels,body`. Maps GitHub PRs to `activity = Some("pull-request-review")`, `revision = Some(headRefOid)`, and GitHub issues to `activity = Some("issue-assignment")`, `revision = None`. On missing binary, auth failure, or CLI error, returns `Unavailable(reason~)`.
- **Jira fixture adapter (`JiraFixtureWorkSource`)**: Active only when `jira_fixture` is configured. Enforces strict workspace containment via `RealPath` + `containment_root.contains(real)` and a 1 MiB read limit. Symlink escapes, `..` traversal, missing files, or invalid JSON return `Unavailable(reason~)` without reading outside the workspace. Each fixture entry declares `id`, `title`, `summary`, `status`, optional `assignee`, optional `assignee_github`, optional `url`, optional `activity`, optional `revision`, optional `external_links`, optional `product_path`, optional `capability_path`, optional `component_path`, and optional `linked_documents`.
- **Actor filtering & outage safety**:
  - Resolve actor from authenticated `gh` login (preferred) or `[work] actor`.
  - When actor is **Known**: keep items assigned to that actor (`assignee` or `assignee_github` matches case-insensitively) and tag `WorkActorSummary::Authenticated(login~, sources~)` or `WorkActorSummary::ConfiguredActor(actor~)`.
  - When actor is **Unknown** (e.g. `gh` unavailable and `[work] actor` unset): tag `WorkActorSummary::ReadOnly(reason~)`, include only fixture items marked `assigned_to_actor: true` or `unassigned_visible: true` as read-only items with an explicit unverified-actor banner, and enable zero mutating/privileged actions.
  - One source's outage never hides another available source's items and never invents an empty queue.
- **Deduplication**:
  - **Same-source deduplication** (including across multiple workspaces of one repository): items with equal `(source_kind, external_id)` merge into one item keeping the freshest `updated_at` and union of source links.
  - **Cross-source deduplication**: items from different sources merge ONLY when one carries an explicit `external_links` entry matching the other's canonical `external_id`, AND both carry `Some(activity)` that match AND `Some(revision)` that match. An absent `activity` or `revision` never cross-source merges.
- **Single unambiguous fallback rule**:
  - When **zero personal work sources are configured** (`github_assignments = false` and `jira_fixture = None`), `Action items` retains existing non-draft open PRs from `list_runs` alongside `Stuck`/`Off plan` runs.
  - When **one or more personal work sources are configured**, `Action items` displays connected work items alongside `Stuck`/`Off plan` runs and displays outage banners for any unavailable configured source (never falling back to all open PRs).
- **Per-project reply ordering**: `apps/web/state` stores `work_epoch : Map[@app.ProjectId, Int32]` (keyed per project, NOT a single global counter). Home issues at most one `list_workspace_work` per project with a registered workspace (using its active or default workspace) and discards any reply whose `(project_id, seq)` does not match `work_epoch[project_id]`.

### UI-1. Today perspectives, Products Capabilities, and direct document opening

- **Seven strip items unchanged**: `Home` (`1`), `Products` (`2`), `Intent` (`3`), `Delivery` (`4`), `Knowledge` (`5`), `Agents` (`6`), `Process` (`7`).
- **Home list column & five perspectives**:
  - `HomeView::all()` becomes `[Today, PersonaView(Reviewer)]`: `Today` is selected by default, `Reviewer` stays `No view yet` / `aria-disabled="true"` until Wave 6, and the obsolete `Owner` placeholder is removed because `Product owner` is now a live perspective.
  - Add `HomePersona` (`ProductOwner`, `EngineeringDirector`, `Architect`, `EngineeringLead`, `Engineer`), default `Engineer`, switchable in the `Today` header and via `@state.Action` in the command palette.
  - Each persona renders its starting question and emphasizes its relevant slice (intent/charters for Product owner, risks/off-plan/policy gaps for Engineering director, architecture connections/shared components for Architect, blocked/stuck work for Engineering lead, assigned tasks & reuse paths for Engineer) while preserving `focused_work_id`, linked resource selection, and `WorkActorSummary` permissions across switches.
  - Preserve existing `Today` four counters, `Work in flight` table, `Parked (N)` disclosure folder, `Recent` panel, `Discover repository activity`, and the `Open` (external host) / `Show` (Delivery) controls on action items.
  - Opening a linked PRD, ADR, or charter document from a focused work item or product opens it directly in `Knowledge` via `open_kb_document_from_elsewhere` even with zero delivery runs, with `< Back` returning to `Today`.
- **Products (`Catalog | Capabilities`)**:
  - Add `ProductsMode` (`Catalog` | `Capabilities`) with an accessible segmented `tablist` in `Products` and `SelectedCapability(String, String)` keyed by `(bundle_label, document_path)`.
  - In `Capabilities` mode, list active capabilities with `available`/`proposed` badges and component counts; selecting one shows outcome, contributing components (clickable into `Catalog`), declared `source_paths`, linked documents (clickable into `Knowledge`), and effective Policy & Applicability summary.
  - In `Catalog` mode, add a Policy & Applicability card and Contributing Capabilities section to Suite, Product, and Component detail views (showing `shared_components` separately from owned `components`).
  - When navigating from a focused work item in `Today`, display `< Back · <ID> in focus` returning to `Today` with the same work item selected and focus restored.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Promoting `components`, `availability`, `source_paths`, `risk_policy`, `risk_classification` to `ProductProfile` vocabulary reserves those exact names against custom-attribute authoring | Avoided `sources` (which OKF owns); explicitly documented compatibility effect and added a regression test covering reserved-key enforcement and `x-*` preservation. |
| Shared component mistakenly archived/binned when cascading a member product | Separate `shared_components` references from owned `components`; enforce invariant and test cascade archive/bin leaving shared components active. |
| Workflow settings save overwriting `[work]` or `[policy]` config | Place `[work]` and `[policy.baseline]` in layered `mission-control.toml` / `mission-control.local.toml`, never `workflow.toml`, and add a server test verifying `save_workspace_workflow` leaves `[work]` intact. |
| Multi-project Home dropping valid replies under concurrency limit 4 | Key `work_epoch` per `ProjectId` instead of one global counter; test 5 projects with out-of-order replies in `apps/web/state` and `tests/web-laws/`. |
| Personal login/assignments exposed to hosted agents | Register `list_workspace_work` as `ExternalOnly` in `tool_registry.mbt` and pin with a registry test. |

## Migration Plan

1. **Trial catalog fields (`x-components`, `x-source`, `x-availability`, `x-risk-policy`, `x-risk-classification`)**:
   - Deploy the read adapter first so existing trial catalogs (such as the Mission Control trial catalog) project capabilities, source paths, and proposed risk policies with zero file edits required.
   - To migrate a document to canonical keys (`components`, `source_paths`, `availability`, `risk_policy`, `risk_classification`), add the canonical key, run `mission-control kb validate --use product --strict` and `mission-control product list --format jsonl` to verify zero warnings and identical projection, then remove the `x-*` alias. Never rename `x-source` to `sources` (OKF reserves `sources` for document provenance).
   - **Rollback**: Re-add the `x-*` key (or `git checkout` the document); untouched attributes and keys remain byte-identical.
2. **Trial dictionary concepts (`.mission-control/dictionary/local.ttl`)**:
   - Install the governance standards bundle (`mission-control-tools standards install`).
   - Add `skos:exactMatch` statements on equivalent trial concepts (`local:capability`, `local:independence-assurance-level`, `local:participation-rule`, `local:raci-assignment`, `local:risk-classification`, `local:separation-of-duties`) pointing to `https://moonrockz.org/standards/governance#<slug>`, and add `owl:differentFrom` on intentionally distinct same-label terms (such as `role:reviewer` vs `governance:reviewer`), without deleting local concepts.
   - Run `mission-control dictionary format` (which succeeds even before mappings are added because ambiguities are non-fatal) and verify `mission-control dictionary show` reports no `Ambiguity:` lines after mapping.
   - **Rollback**: Remove the `skos:exactMatch` / `owl:differentFrom` triples or restore the previous `.mission-control/standards.lock.json` and `.mission-control/dictionary/local.ttl`; local concepts and identifiers remain intact.

## Domain Terminology Decisions

The following settled Wave 5 terms are recorded in `.mission-control/dictionary/local.ttl`:

- **Product capability** (`https://mission-control.local/dict/product-capability`): A user-facing outcome declared in a product catalog that spans one or more components and inherits their effective assurance policy.
- **Work source** (`https://mission-control.local/dict/work-source`): A configured upstream tracker adapter such as GitHub CLI or a workspace-confined Jira fixture that supplies personal work items to Today.
- **Assurance tier** (`https://mission-control.local/dict/assurance-tier`): A monotone verification floor requiring separate actors (tier 1), independent review (tier 2), or independent human approval (tier 3).
