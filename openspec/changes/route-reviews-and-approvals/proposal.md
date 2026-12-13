# Proposal: Route reviews and approvals (Campaign #184, Wave 6)

Track this change in [issue #184](https://github.com/moonrockz/mission-control/issues/184) under the approved Campaign #184 seven-wave landing plan (Wave 6: tasks `6.1–6.4`, remainder of `8.2`, approval in `8.3`, and UI guide/screenshot/browser verification in `8.4`).

## Why

Wave 5 connected products, capabilities, risk policies, and personal work sources into `Home / Today`, leaving `Home / Reviewer` disabled (`No view yet`). Today, Mission Control can tell a team what assurance tier a policy requires (separate actors, independent review, or independent human approval), but it cannot:

- Resolve scoped RACI assignments (`Responsible`, `Accountable`, `Consulted`, `Informed`) for a specific workflow activity, artifact, and revision across people, teams, organizational roles, delegation chains, and AI agents.
- Record AI agent session provenance (`provider`, `model`, `family`, `context_preparation`, `supervisor`, authored revisions) for review independence without leaking private reasoning text.
- Enforce participation rules (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, `RoleCombination` with distinct-actor matching), independence conditions, revision binding, authority re-checking at response time, and duplicate-response idempotence.
- Record finding exceptions in the append-only factory verification ledger (`pkgs/factory` and `mission-control-tools factory`) with independent approval, expiry, scope-change invalidation, and deterministic offline replay.
- Let a person inspect `Home / My reviews`, distinguish advice, review verdicts, explicit approvals, and information-only notices, compare revisions, submit authorized responses, and recover cleanly from stale revisions.

## What Changes

1. **Scoped RACI routing, participation, and independence engine (`pkgs/factory`)**
   - Add pure four-target domain types with smart constructors for RACI roles, participant targets (`NamedPerson`, `Team`, `OrganizationalRole`, `AiAgent`), participant directories, scoped delegation, participation rules (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, `RoleCombination`), distinct-actor matching, three-valued independence verification (`Verified`, `Failed`, `Unverified`), revision-bound responses, and duplicate-response idempotence.
   - Preserve exact producer matching in `pkgs/okf/workflows/evaluate.mbt` while attaching explicit delegation evidence when authorized representation applies.
2. **Agent review provenance without private reasoning (`pkgs/agents/core`)**
   - Add `ContextPreparation` (`FreshContext`, `InheritedContext`, `UnknownContext`), `SessionProvenance`, and additive `ProvenanceRecorded` event (`agent.provenance.recorded.v1`) on `AgentSession`.
   - Project a pure `ReviewAgentEvidence` packet from session history that guarantees zero private reasoning (`ReasoningChunkRecorded`) ever enters review packets or serialized JSON.
3. **Verification ledger exceptions and replay (`pkgs/factory`, `apps/tools`)**
   - Add additive `ExceptionRecorded` (`factory.exception.recorded.v1`) and `ExceptionInvalidated` (`factory.exception.invalidated.v1`) events to the situation and verification ledger, enforcing independent approver checks, time expiry, and scope-digest invalidation while preserving full history.
   - Extend `mission-control-tools factory` with `record-exception`, `invalidate-exception`, and deterministic `--now` replay on `brief` and `summary`, and update `docs/guides/factory-ledger.md`.
4. **Workspace review contracts, persistence, and server RPCs (`pkgs/contracts/app`, `pkgs/server/core`, `pkgs/server`)**
   - Decode `[reviews]` from layered `mission-control.toml` / `mission-control.local.toml` (supporting workspace-confined `reviews_fixture` JSON and inline `[reviews]` rules; never touching `.mission-control/workflow.toml`).
   - Persist live review response history in workspace-confined `.mission-control/reviews-history.jsonl` with symlink rejection and bounded reads.
   - Register `list_workspace_reviews` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `reviews`) and `submit_review_response` (`WorkspaceMutation`, `WorkspaceScoped`, `InternalRpcOnly`, namespace `reviews`) in `server_commands` and `tool_registry` (82 total commands).
5. **Web UI: `Home / My reviews` and Approval revision comparison (`apps/web`, `pkgs/server/ui`, `docs/guides`, `site/assets/screenshots`)**
   - Replace the disabled `Reviewer (No view yet)` sidebar entry with live selectable `My reviews` (with pending count badge and top `Today | My reviews` roving-focus tabs).
   - Deliver `My reviews` (pending review requests with distinct `Advise`, `Review`, `Decide` actions, expandable assignment details, and separate `Recent` section for `Informed` notices with zero pending actions) and the approval/revision-comparison view (`< All reviews`, previous vs requested change, linked capability/component cards, prior-revision decision history, response actions, and stale-revision recovery).
   - Update `docs/guides/web-ui.md`, `docs/guides/factory-ledger.md`, `docs/guides/tool-registry.md`, `docs/guides/domain-terms.md`, and `.mission-control/dictionary/local.ttl`, capture real `home-my-reviews.png` and `home-review-approval.png` screenshots, rebuild `pkgs/server/ui/bundle.mbt`, and verify across Chromium, WebKit, and Firefox.

## Capabilities

### New Capabilities
- `app/review-assurance`: Scoped RACI routing, participation and authority verification, reviewer independence with three-valued evidence, and revision-bound decision history.

### Modified Capabilities
- `agents/core`: Session provenance recording (`ContextPreparation`, model/provider/supervisor/authored revisions) and reasoning-free review evidence projection.
- `tooling/situation-ledger`: Finding exception recording, independent approval check, expiry/scope invalidation, and deterministic offline replay.
- `app/home`: Replace disabled `Reviewer` placeholder with live `My reviews`, review detail and approval comparison view, informed notices, persona-switch preservation, and stale-revision recovery.
- `contracts/tool-registry`: Register `list_workspace_reviews` (`ExternalOnly`, `ReadOnly`) and `submit_review_response` (`InternalRpcOnly`, `WorkspaceMutation`).
- `contracts/commands`: Add `list_workspace_reviews` and `submit_review_response` to shared app commands.

## Impact

- **Pure domain**: `pkgs/factory/` (4-target, zero I/O), `pkgs/agents/core/` (4-target, zero I/O).
- **Contracts & server**: `pkgs/contracts/app/`, `pkgs/server/moon.mod` (+ `apps/desktop-host/moon.work` listing `../../pkgs/factory`), `pkgs/server/core/`, `pkgs/server/`.
- **Tools CLI**: `apps/tools/` (`factory` subcommands for exceptions and `--now` replay).
- **Web UI**: `apps/web/state/`, `apps/web/home/`, `apps/web/chrome/`, `apps/web/connection/`, `apps/web/theme/`, `pkgs/server/ui/bundle.mbt`.
- **Tests**: `tests/factory-acceptance/`, `tests/factory-laws/`, `tests/agents-acceptance/`, `tests/tool-registry-laws/`, `tests/web-laws/`, `tests/launch-browser/`.
- **Docs & dictionary**: `docs/guides/web-ui.md`, `docs/guides/factory-ledger.md`, `docs/guides/tool-registry.md`, `docs/guides/domain-terms.md`, `.mission-control/dictionary/local.ttl`, `site/assets/screenshots/home-my-reviews.png`, `site/assets/screenshots/home-review-approval.png`.
