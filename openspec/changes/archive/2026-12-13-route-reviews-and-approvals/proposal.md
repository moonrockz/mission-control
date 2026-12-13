# Proposal: Route reviews and approvals (Campaign #184, Wave 6)

Track this change in [issue #184](https://github.com/moonrockz/mission-control/issues/184) under the approved Campaign #184 seven-wave landing plan (Wave 6: tasks `6.1–6.4`, remainder of `8.2`, approval in `8.3`, and UI guide/screenshot/browser verification in `8.4`).

## Why

Wave 5 connected products, capabilities, risk policies, and personal work sources into `Home / Today`, leaving `Home / Reviewer` disabled (`No view yet`). Today, Mission Control can compute what assurance tier a policy requires (separate actors, independent review, or independent human approval), but it cannot:

- Resolve scoped RACI assignments (`Responsible`, `Accountable`, `Consulted`, `Informed`) for a specific workflow activity, artifact, and revision across people, teams, organizational roles, delegation chains, and AI agents.
- Record AI agent session provenance (`provider`, `model`, `family`, `context_preparation`, `supervisor`, authored revisions) from real hosted sessions without leaking private reasoning text.
- Enforce participation rules (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, `RoleCombination` with distinct-actor and distinct-principal matching), creditable vs blocking response kinds, three-valued independence verification (`Verified`, `Failed`, `Unverified`), response-time authority snapshots, revision binding, and duplicate-response idempotence.
- Record finding exceptions in the append-only factory verification ledger (`pkgs/factory` and `mission-control-tools factory`) with required author and evidence references, independent approval, check/digest scope binding, time expiry, permanent explicit invalidation, sync/replay admission checks, and deterministic offline replay.
- Let a person inspect `Home / My reviews`, distinguish advice, review verdicts, explicit approvals, and information-only notices, compare revisions, submit authorized responses, and recover cleanly from stale revisions.

## What Changes

1. **Scoped RACI routing, participation, and independence engine (`pkgs/okf/reviews`)**
   - Place the pure four-target review routing, participation, authority, and independence domain inside `pkgs/okf/reviews` (part of the already-published `moonrockz/okf` module, directly reusing `@product.AssuranceTier` without adding any dependency from published `pkgs/server` to unpublished `pkgs/factory`).
   - Implement smart-constructed identifiers, scoped RACI rule resolution, participant directories, delegation, workflow-owner fallback for unresolved or emptied targets, response-time authority snapshots, creditable vs blocking response evaluation, distinct-actor and distinct-principal matching, three-valued independence verification (`Verified`, `Failed`, `Unverified`), revision binding, and idempotency-first duplicate handling.
   - Preserve exact producer matching in `pkgs/okf/workflows/evaluate.mbt` while attaching explicit `DelegationEvidence` when authorized representation applies.
2. **Agent review provenance without private reasoning (`pkgs/agents/core`, `pkgs/server`)**
   - Add `ContextPreparation` (`FreshContext`, `InheritedContext`, `UnknownContext`), `SessionProvenance`, additive `ProvenanceRecorded` event (`agent.provenance.recorded`, matching `agent.session.started`), and reasoning-free `AgentReviewEvidence` projection in `pkgs/agents/core`.
   - Emit `RecordProvenance` from `pkgs/server/agents.mbt` on real hosted sessions so session, provider, model, context preparation, supervisor, and authored-revision evidence are captured automatically without private reasoning.
3. **Verification ledger exceptions and replay (`pkgs/factory`, `apps/tools`)**
   - Add `ExceptionId`, `ExceptionRecorded` (`factory.exception.recorded.v1`), and `ExceptionInvalidated` (`factory.exception.invalidated.v1`) to `pkgs/factory` with required `author_actor`, `evidence_ref`, and `(check_name, input_digest)` scope binding, rejecting self-approval and non-increasing expiry in both `factory_decider` and `validate_replayed_event`.
   - Extend `mission-control-tools factory` with `record-exception`, `invalidate-exception`, and `--now <epoch-ms>` replay (defaulting to host UTC clock and printing the evaluation timestamp), update `docs/guides/factory-ledger.md`, and compare replayed expired-exception output against the guide.
4. **Workspace review contracts, persistence, and server RPCs (`pkgs/contracts/app`, `pkgs/server/core`, `pkgs/server`)**
   - Decode `[reviews]` (`reviews_fixture`, optional `actor`) from layered `mission-control.toml` / `mission-control.local.toml` (never `.mission-control/workflow.toml`), keeping authenticated login ahead of configured actor (`gh` login -> `[reviews] actor` -> `[work] actor` -> `ReadOnly`).
   - Evaluate effective assurance tier as the stricter of each request's declared tier and Wave 5 product/policy evaluation, resolve RACI rules from the fixture directory, and evaluate independence on read and submit.
   - Persist live review response history in `.mission-control/reviews-history.jsonl` reusing the `comments` file layer (per-workspace lock, no-follow kind check catching dangling symlinks, pre-append 4 MiB bound, torn-last-line diagnostics) as an auditable trusted-writer attestation trail.
   - Register `list_workspace_reviews` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `reviews`) and `submit_review_response` (`WorkspaceMutation`, `WorkspaceScoped`, `InternalRpcOnly`, namespace `reviews`) in `server_commands` and `tool_registry` (82 total commands).
5. **Web UI: `Home / My reviews` and Approval revision comparison (`apps/web`, `pkgs/server/ui`, `docs/guides`, `site/assets/screenshots`)**
   - Replace disabled `Reviewer (No view yet)` with live selectable `My reviews` (with pending count badge, top `Today | My reviews` roving-focus tabs, and Home header persona switcher available on both `Today` and `My reviews`).
   - Deliver `My reviews` (pending requests with distinct `Advise`, `Review`, `Decide` actions, expandable assignment details, separate `Recent` section for `Informed` notices with zero pending actions) and the approval revision-comparison view (`< All reviews`, previous vs requested change, linked capability/component cards, prior-revision decision history, participation/independence card, role-appropriate actions, and stale-revision recovery).
   - Add settled domain terms (`Review request`, `Participation rule`, `Finding exception`) to `.mission-control/dictionary/local.ttl`, update `docs/guides/web-ui.md`, `docs/guides/factory-ledger.md`, `docs/guides/tool-registry.md`, and `docs/guides/domain-terms.md`, capture `home-my-reviews.png` and `home-review-approval.png`, rebuild `pkgs/server/ui/bundle.mbt`, and verify across Chromium, WebKit, and Firefox.

## Capabilities

### New Capabilities
- `app/review-assurance`: Scoped RACI routing, participation and response-time authority verification, three-valued reviewer independence, and revision-bound decision history.

### Modified Capabilities
- `agents/core`: Session provenance recording (`ContextPreparation`, model/provider/supervisor/authored revisions) and reasoning-free `AgentReviewEvidence` projection.
- `tooling/situation-ledger`: Finding exception recording, independent approval and scope/expiry bounds, replay/sync admission validation, updated landing readiness and owner attestation requirements, and deterministic offline replay.
- `app/home`: Replace disabled `Reviewer` placeholder with live `My reviews`, Home persona switcher across `Today` and `My reviews`, approval comparison view, informed notices, and stale-revision recovery.
- `contracts/tool-registry`: Update canonical command-parity rule (removing stale hardcoded 56 count) and register `list_workspace_reviews` (`ExternalOnly`, `ReadOnly`) and `submit_review_response` (`InternalRpcOnly`, `WorkspaceMutation`).
- `contracts/commands`: Add `list_workspace_reviews` and `submit_review_response` to shared app commands.

## Impact

- **Pure review domain**: `pkgs/okf/reviews/` (4-target, inside already-published `moonrockz/okf`, zero I/O, zero publish-list or `apps/desktop-host/moon.work` changes).
- **Ledger & agent domain**: `pkgs/factory/` (4-target, consumed by `apps/tools` and `tests/factory-*`), `pkgs/agents/core/` (4-target).
- **Contracts & server**: `pkgs/contracts/app/`, `pkgs/server/core/`, `pkgs/server/` (reusing `comments_files.mbt` safeguards and emitting agent provenance from `pkgs/server/agents.mbt`).
- **Tools CLI**: `apps/tools/` (`factory` subcommands for exceptions and `--now` replay).
- **Web UI**: `apps/web/state/`, `apps/web/home/`, `apps/web/chrome/`, `apps/web/connection/`, `apps/web/theme/`, `pkgs/server/ui/bundle.mbt`.
- **Tests**: `tests/factory-acceptance/`, `tests/factory-laws/`, `tests/agents-acceptance/`, `tests/tool-registry-laws/`, `tests/web-laws/`, `tests/launch-browser/`.
- **Docs & dictionary**: `docs/guides/web-ui.md`, `docs/guides/factory-ledger.md`, `docs/guides/tool-registry.md`, `docs/guides/domain-terms.md`, `.mission-control/dictionary/local.ttl`, `site/assets/screenshots/home-my-reviews.png`, `site/assets/screenshots/home-review-approval.png`.
