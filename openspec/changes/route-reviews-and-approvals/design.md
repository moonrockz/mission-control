# Design: Route reviews and approvals (Wave 6)

## Context

Campaign #184 Wave 6 delivers review routing, participation and independence verification, ledger-backed exceptions, and the `Home / My reviews` and approval UI journeys (`REV-1`, `GOV-1`, exception binding from `POL-1`, and the `My reviews` / `Approval` paths of `UI-1`).

Key existing boundaries verified on `main` (`149879ff`):
- `pkgs/factory` (`moonrockz/mission-control-factory`) is a pure 4-target event-sourced domain module importing only `moonbitlang/core/{debug,json}` and `moonrockz/eventing`. Adding `"moonrockz/mission-control-factory@0.16.0"` to `pkgs/server/moon.mod` requires also listing `"../../pkgs/factory"` in `apps/desktop-host/moon.work` (`scripts/validate-packages.mbtx`).
- `pkgs/okf/workflows/evaluate.mbt` checks exact `Producer` equality on `ArtifactFact`. We preserve that exact behavior and carry delegation as explicit `DelegationEvidence` alongside workflow evaluation rather than weakening `ArtifactFact` producer matching.
- `pkgs/server/core/policy_config.mbt` reads layered workspace configuration from `mission-control.toml` and `mission-control.local.toml` (never `.mission-control/workflow.toml`, which `save_workspace_workflow` overwrites).
- `pkgs/server/comments.mbt` stores workspace-local append-only JSONL under `.mission-control/comments.jsonl` with `RealPath` containment and bounded reads.
- `apps/web/state/home.mbt` currently defines `HomeView::{Today, PersonaView(Reviewer)}` with `HomeView::is_ready` returning `false` for `Reviewer`, and `openspec/specs/app/home/spec.md` explicitly states `Reviewer` stays disabled until Wave 6 delivers `My reviews`.

## Goals / Non-Goals

### Goals
- Resolve scoped RACI assignments (`Responsible`, `Accountable`, `Consulted`, `Informed`) for people, teams, organizational roles, delegations, and AI agents with workflow-owner fallback for unresolved assignments.
- Recheck actor authority at response time, enforce distinct-actor participation rules (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, `RoleCombination`), enforce cumulative assurance tiers and additional independence conditions with three-valued results (`Verified`, `Failed`, `Unverified`), bind responses to revisions, and guarantee duplicate-response idempotence.
- Record AI agent provenance in `pkgs/agents/core` without ever exposing `ReasoningChunkRecorded` text in review packets.
- Bind finding exceptions and invalidation (expiry, scope digest change, revocation) into the `pkgs/factory` verification ledger and `mission-control-tools factory` CLI with deterministic offline replay.
- Deliver `Home / My reviews` and the approval revision-comparison view with keyboard access, narrow-layout (390 px) support, persona-switch context preservation, informed notices separated from pending actions, and stale-revision recovery.

### Non-Goals
- Rego transition gate evaluation and CLI/server transition replay (Wave 7, tasks `7.1–7.2`).
- DRY finding detail, source comparison, and scoring rubric UI screens (Wave 7, remainder of `8.3`).
- Cryptographic signature verification for human identities (trusted-writer audit trail only during trial, consistent with `tooling/situation-ledger`).

## Decisions

### REV-1. Pure RACI routing, participation, and authority model (`pkgs/factory`)

Keep all review routing, participation, authority re-checking, and independence evaluation in pure 4-target MoonBit under `pkgs/factory/` (new files `review_types.mbt`, `review_routing.mbt`, `review_independence.mbt`, `review_test.mbt`) with smart constructors rejecting empty or control-character strings:

- **Identifiers**: `ActorId`, `TeamId`, `OrgRoleId`, `ActivityId`, `ArtifactRef`, `ArtifactRevision`, `ReviewRequestId`, `IdempotencyKey`, `DelegationId`, `PolicyVersion`, `ExceptionId`.
- **Roles and expected responses**:
  - `RaciRole::Responsible` -> `RequestedResponse::ReviewVerdict` (accepts `Approve`, `RequestChanges`)
  - `RaciRole::Accountable` -> `RequestedResponse::ExplicitApproval` (accepts `Approve`, `ReturnForRevision`)
  - `RaciRole::Consulted` -> `RequestedResponse::Advice` (accepts `Advise`)
  - `RaciRole::Informed` -> `RequestedResponse::NoticeOnly` (produces a notice in `recent_notices`; never creates a pending action and rejects response submissions with `NoticeOnlyRole`)
- **Participant targets & directory (`ParticipantDirectory`)**:
  - `ParticipantTarget`: `NamedPerson(ActorId)` | `Team(TeamId)` | `OrganizationalRole(OrgRoleId)` | `AiAgent(ActorId)`.
  - Each `ActorRecord` carries `id : ActorId`, `display_name : String`, `kind : ActorKind` (`Human` | `AiAgent`), `active : Bool`.
  - Team memberships record `(team : TeamId, actor : ActorId, is_designated_contact : Bool)`.
  - Organizational role holders record `(role : OrgRoleId, actor : ActorId, scope : AssignmentScope)` where `AssignmentScope` filters optional `organization`, `suite`, `product`, `component`, `capability`, `stage`, `step`, `artifact_kind`, and `artifact_ref`.
  - Delegations record `DelegationRecord { id : DelegationId, principal : ActorId, delegate : ActorId, role_filter : OrgRoleId?, scope : AssignmentScope, valid_until_ms : Int64? }`.
  - **Assignment resolution (`resolve_raci_assignments`)**: matches all scoped RACI rules whose `scope` matches the target context, resolves eligible actors (direct members + active in-scope delegates), records the exact `selection_reason` and `policy_version`, and routes any target resolving to zero active eligible actors to `directory.workflow_owner` with `AssignmentResolution::UnresolvedFallback(owner~, reason~)`.
- **Participation rules & distinct-actor matching (`evaluate_participation`)**:
  - `ParticipationRule`:
    - `Designated`: requires at least 1 response from a designated contact (or their active delegate).
    - `AnyMember`: requires at least 1 response from any eligible actor.
    - `AllMembers`: requires responses from every currently eligible actor.
    - `Quorum(required~ : Int32)`: requires at least `required` distinct eligible actors (`required >= 1`).
    - `RoleCombination(required_roles~ : ReadOnlyArray[OrgRoleId], require_distinct_actors~ : Bool)`: when `require_distinct_actors` is `true`, computes a maximum matching between responding eligible actors and required role slots so **one actor holding two roles fills at most one slot**; unfilled slots are returned in `outstanding_roles`.
  - **Authority re-check at response time**: every `ReviewResponse` carries `actual_actor`, optional `represented_principal`, optional `delegation_id`, `artifact_revision`, `idempotency_key`, `response_kind`, `recorded_at_ms`, and optional `agent_evidence`. `evaluate_participation` re-checks `actual_actor` against the **current** `ParticipantDirectory` at `recorded_at_ms` (inactive actor, removed team/role membership, or expired/out-of-scope delegation yields `ResponseStatus::AuthorityLost(reason~)` — preserved in history, never credited).
  - **Revision binding**: any response with `response.artifact_revision != request.active_revision` is marked `ResponseStatus::SupersededRevision(recorded_revision~)` — preserved in history, never credited to `active_revision`.
  - **Duplicate-response idempotence**: `record_review_response` checks `idempotency_key` before appending. Replaying an identical `(idempotency_key, request_id, artifact_revision, actual_actor, response_kind, note)` returns `RecordOutcome::Duplicate(existing)` with zero state change; reusing the same `idempotency_key` with different parameters returns `RecordOutcome::Rejected(IdempotencyConflict)`.

### GOV-1. Agent provenance without private reasoning (`pkgs/agents/core` + `pkgs/factory`)

In `pkgs/agents/core`:
- Add `ContextPreparation`:
  - `FreshContext(proof_ref~ : NonEmptyToken)` — requires an explicit non-empty isolation/fresh-context proof reference. A new `SessionId` alone never constructs `FreshContext`.
  - `InheritedContext(parent_session~ : SessionId?)` — explicitly inherited or resumed context.
  - `UnknownContext` — no context preparation proof was captured.
- Add `SessionProvenance` (immutable struct) carrying `session_id : SessionId`, `provider_id : ProviderId`, `model : ModelDescriptor?`, `context_preparation : ContextPreparation`, `supervisor : String?`, `authored_revisions : ReadOnlyArray[String]`, and `restricted_evidence_refs : ReadOnlyArray[String]`.
- Add additive `SessionCommand::RecordProvenance(provenance~ : SessionProvenance)` and `SessionEvent::ProvenanceRecorded(provenance~ : SessionProvenance)` (wire type `"agent.provenance.recorded.v1"`, leaving all existing session events unchanged).
- Add pure projection `SessionTranscriptView::review_evidence_packet()` returning `AgentReviewEvidence` containing session/provider/model/context/supervisor/authored-revision facts and restricted evidence references, **strictly excluding every `ReasoningChunkRecorded` chunk**.

In `pkgs/factory/review_independence.mbt`:
- `evaluate_independence(required_tier, extra_conditions, author_context, reviewer_evidence)` evaluates:
  - Tier 1 (`SeparateActors`): `reviewer.actor_id != author.actor_id` (and for AI reviewers, `active_revision` not in `authored_revisions` — even across different sessions!).
  - Tier 2 (`IndependentReview`): Tier 1 + for AI reviewers, `context_preparation` must be `FreshContext(proof_ref~)` (`InheritedContext` -> `Failed`, `UnknownContext` -> `Unverified`; different model without fresh-context proof stays `Unverified`!).
  - Tier 3 (`IndependentHumanApproval`): Tier 2 + `reviewer.actor_kind == Human` and response kind is `ExplicitApproval` (`AiAgent` -> `Failed`).
  - Additional conditions (`SeparateModelFamily`, `SeparateProvider`, `SeparateSupervisor`, `RequireHumanApproval`): compare author vs reviewer metadata; known equality -> `Failed`, missing metadata on either side -> `Unverified`, distinct verified values -> `Verified(evidence_ref~)`.
  - Overall independence status is `Verified` if and only if every required condition is `Verified`; any `Failed` yields `Failed`; otherwise any `Unverified` yields `Unverified`. Neither `Failed` nor `Unverified` can satisfy a required review or approval.

### POL-1 (Wave 6 slice). Ledger exceptions and deterministic offline replay (`pkgs/factory`, `apps/tools`)

Extend `pkgs/factory/model.mbt`, `codec.mbt`, `decider.mbt`, and `views.mbt` additively:
- New smart constructor: `ExceptionId` (lowercase ASCII kebab-case or alphanumeric+hyphen/underscore token, max 64 chars, no whitespace/separators).
- New `FactoryEvent` variants:
  - `ExceptionRecorded(exception_id~, finding_id~, scope~, rationale~, authorized_by~, author_actor~, input_digest~, recorded_at_ms~, expires_at_ms~)` — wire event type `"factory.exception.recorded.v1"`.
  - `ExceptionInvalidated(exception_id~, reason~, invalidated_at_ms~)` — wire event type `"factory.exception.invalidated.v1"`, with `ExceptionInvalidationReason::{ Expired, ScopeChanged(new_digest~), Revoked(by~, note~) }`.
- Validation rules in `factory_decider`:
  - `RecordException` requires open change, unique `exception_id`, existing `finding_id`, valid `OwnerIdentity` permitted by `OwnerPolicy`, `expires_at_ms > recorded_at_ms` when present, and independent approver (`author_actor` != `Some(authorized_by)` when `author_actor` is provided; otherwise rejected with `ExceptionRequiresIndependentApprover`).
  - `InvalidateException` requires open change and existing `exception_id` not already invalidated.
- Replay evaluation (`evaluate_exceptions(state, current_inputs, now_ms~)`):
  - Classifies each recorded exception as `Active`, `Expired(expired_at_ms~)`, `InvalidatedByScopeChange(recorded_digest~, current_digest~)`, or `Revoked(by~, note~)` while preserving every exception in `ResumeBrief.exceptions` and `PrSummary`.
  - `evaluate_readiness(state, current_inputs, now_ms~)`: an `Active` exception waives the finding's `OpenBlockerFinding` block; once `Expired`, `InvalidatedByScopeChange`, or `Revoked`, the open blocker finding blocks landing again with explicit reason `ExpiredException(exception_id~, finding_id~)` or `InvalidatedException(exception_id~, finding_id~)`.
- CLI additions in `apps/tools/factory_cli.mbt` and `apps/tools/factory_host.mbt`:
  - `mission-control-tools factory record-exception <change-id> --exception-id <id> --finding-id <fid> --scope <text> --rationale <text> --authorized-by <owner> [--author <actor>] [--input-digest <digest>] [--recorded-at <ms>] [--expires-at <ms>]`
  - `mission-control-tools factory invalidate-exception <change-id> --exception-id <id> --reason expired|scope-changed|revoked [--new-digest <digest>] [--by <owner>] [--note <text>] [--at <ms>]`
  - Optional `--now <epoch-ms>` on `brief` and `summary` for deterministic offline replay of active vs expired exceptions.

### Workspace review configuration, fixture format, and live history persistence (`pkgs/server/core`, `pkgs/server`)

- **Configuration**: `[reviews]` table in layered `mission-control.toml` / `mission-control.local.toml` (never in `.mission-control/workflow.toml`):
  ```toml
  [reviews]
  reviews_fixture = "fixtures/reviews.json"   # optional workspace-relative JSON file (confined via RealPath, <= 1 MiB)
  actor = "ada"                                # optional actor override when GitHub login is unavailable (falls back to [work] actor)
  ```
- **Fixture JSON schema (`reviews_fixture`)**:
  ```json
  {
    "workflow_owner": "owner-id",
    "directory": {
      "actors": [{"id": "ada", "display_name": "Ada", "kind": "human", "active": true}],
      "teams": [{"id": "workspace", "name": "Workspace", "members": [{"actor": "ada", "designated": true}]}],
      "roles": [{"id": "component-architect", "name": "Component architect", "holders": [{"actor": "ada", "component": "Software factory"}]}],
      "delegations": [{"id": "del-1", "principal": "alex", "delegate": "ada", "role": "component-architect", "valid_until_ms": 1800000000000}]
    },
    "requests": [
      {
        "id": "rev-prd-12",
        "artifact_id": "PRD-12",
        "artifact_title": "Show dependencies across products",
        "artifact_kind": "Product requirements document",
        "artifact_path": "kb/prd-12.md",
        "revision": "v3",
        "previous_revision_summary": "...",
        "requested_change_summary": "...",
        "workflow_trail": "PDLC › Discovery › Check feasibility",
        "raci_role": "Consulted",
        "target": {"Team": "workspace"},
        "participation": "Designated",
        "required_tier": 1,
        "requester": "Kim",
        "question": "Can we show dependencies across repositories when a linked product is offline?",
        "progress_effect": "Kim can continue discovery while waiting for your advice.",
        "linked_product": {"title": "Mission Control", "subtitle": "Workspace server", "path": "/product.md"},
        "linked_capability": {"title": "Set up a software factory", "path": "/capabilities/factory.md"},
        "linked_component": {"title": "Software factory", "path": "/components/factory.md"},
        "history": []
      }
    ],
    "notices": [
      {
        "id": "notice-adr-05",
        "artifact_id": "ADR-05",
        "title": "ADR-05 published",
        "detail": "Port management · No response needed",
        "target": {"NamedPerson": "ada"},
        "recorded_at": "2026-12-13T10:00:00Z"
      }
    ]
  }
  ```
- **Live response persistence**: `.mission-control/reviews-history.jsonl` inside the workspace root (created on first accepted response, verified via `RealPath` containment before read/write, max 4 MiB, append-only JSONL records of `PersistedReviewResponse` containing `request_id`, `artifact_revision`, `idempotency_key`, `actual_actor`, `represented_principal`, `delegation_id`, `response_kind`, `note`, `recorded_at_ms`).
- **Actor resolution**: reuses the same authenticated/configured actor precedence as `[work]` (`[reviews] actor` -> `[work] actor` -> `gh api user` when `github_assignments = true` -> `ReadOnly` when unknown). When actor is `ReadOnly`, pending items show `can_respond = false` with an explicit explanation and `submit_review_response` refuses with `AuthorityDenied`.
- **Contract commands & Tool Registry**:
  - `list_workspace_reviews` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `"reviews"`): returns `WorkspaceReviewsReport`.
  - `submit_review_response` (`WorkspaceMutation`, `WorkspaceScoped`, `InternalRpcOnly`, namespace `"reviews"`): validates actor authority against current directory, checks `expected_revision == active_revision` (else returns `StaleRevision` with refreshed report), checks `idempotency_key` (returning `Duplicate` if already recorded), appends to `.mission-control/reviews-history.jsonl`, and returns `Accepted` with refreshed `WorkspaceReviewsReport`.

### UI-1 (Wave 6 slice). `Home / My reviews` and Approval View (`apps/web`)

- **Navigation & Sidebar (`apps/web/state/home.mbt`, `apps/web/chrome/list_column.mbt`)**:
  - Replace `HomeView::PersonaView(Reviewer)` with `HomeView::MyReviews` (`label = "My reviews"`, `is_ready() = true`, badge showing pending review count when > 0).
  - Show `Today` and `My reviews` tabs at the top of Home (`role="tablist"` with `ArrowLeft`/`ArrowRight`/`Home`/`End` roving focus) and in the Home sidebar list column.
  - Keep `HomePersona` switcher preserving `selected_review_id`, `selected_review_revision`, `approval_view_open`, and actor permissions across persona changes.
- **`My reviews` view (`apps/web/home/reviews.mbt`)**:
  - Header question: `"What changed, and what evidence supports it?"`
  - Left column: selectable **Review requests** cards (PRD, engineering requirements, ADR, PR), each showing artifact ID + revision, distinct action badge (`Advise`, `Review`, `Decide`), title, workflow trail + RACI role, and assignment source badge; below it, **Recent** section for `Informed` notices (`No response needed`, zero action buttons).
  - Right detail panel: RACI badge, artifact ID + revision, artifact kind, workflow trail, requester, assignment badge & reason, expandable **Assignment details** disclosure (`aria-expanded`), prompt/question, progress-effect callout, primary action button (`Compare revisions` / `Open decision` -> opens Approval view), and linked product/component navigation card (opens Products/Knowledge with `< Back` returning to the same review & revision).
- **Approval / Revision Comparison view (`apps/web/home/reviews.mbt`)**:
  - `< All reviews` back button restoring list selection and focus.
  - Left column: artifact title, kind, question, **Previous revision** box, **`<rev> · Requested change`** highlighted diff box, linked **Capability** and **Component** navigation cards, and **Decision history** showing earlier-revision responses clearly marked as historical (`Does not fulfill <active_rev>`).
  - Right column: RACI badge, `Your response`, workflow trail, requester, role/delegation authorization notice, expandable **Assignment details**, participation & independence summary, progress-effect callout, optional response note textarea, and role-appropriate actions (`Approve` + `Return for revision` for `Accountable`; `Approve` + `Request changes` for `Responsible`; `Send advice` for `Consulted`), disabled with reason when `can_respond == false`.
  - **Stale revision recovery**: on `StaleRevision(expected~, received~, updated_report~)`, updates the request to `expected`, preserves the user's draft note, displays a prominent stale-revision alert naming `received` vs `expected`, and requires explicit re-submission on `expected`.
  - **Responsive layout**: two-column CSS grid above `860px`, single-column stacked layout at `390px` with zero horizontal overflow.

### Domain terminology decisions

Add these settled terms to `.mission-control/dictionary/local.ttl` (via `dictionary add` + `dictionary format`):
- **Review request** (`local:review-request`): A revision-bound workflow request assigning a participant target (`Responsible`, `Accountable`, `Consulted`, or `Informed`) to an artifact and workflow activity.
- **Participation rule** (`local:participation-rule`): The rule (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, or `RoleCombination`) determining which eligible distinct actors satisfy a review request.
- **Finding exception** (`local:finding-exception`): An independently approved, time-bounded or scope-bound exception recorded in the verification ledger that temporarily waives a finding while preserving full invalidation history.

## Risks / Trade-offs

- **Adding `pkgs/factory` to `pkgs/server`**: increases server dependency graph by one pure 4-target module; mitigated by updating `apps/desktop-host/moon.work` simultaneously and running `mise run validate:packages` and desktop syntax checks.
- **Per-project review loading on Home**: follows the exact per-project `reviews_epoch` pattern established for `work_loads` in Wave 5 so out-of-order replies are discarded per project and `ReviewsFailed` preserves the last loaded report without triggering retry loops.
- **Backward compatibility of `FactoryEvent` and `SessionEvent`**: all new variants use brand-new wire event types (`factory.exception.recorded.v1`, `factory.exception.invalidated.v1`, `agent.provenance.recorded.v1`) so every existing stream replays identically.

## Migration Plan

1. Additive event types in `pkgs/factory` and `pkgs/agents/core` require zero migration of existing ledger branches or agent session logs.
2. Workspaces without `[reviews]` in `mission-control.toml` show a clean empty state in `Home / My reviews` with setup guidance and zero behavior change to `Home / Today`.
3. Rollback removes `[reviews]` from `mission-control.toml`; any historical `.mission-control/reviews-history.jsonl` remains readable archival JSONL without affecting existing workflows or `workflow.toml`.
