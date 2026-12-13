# Design: Route reviews and approvals (Wave 6)

## Context

Campaign #184 Wave 6 delivers review routing, participation and independence verification, ledger-backed exceptions, and the `Home / My reviews` and approval UI journeys (`REV-1`, `GOV-1`, exception binding from `POL-1`, and the `My reviews` / `Approval` paths of `UI-1`).

Key verified boundaries on `main` (`149879ff`):
- **Publish boundary (`scripts/publish.mbtx:48`)**: `pkgs/server` is published on mooncakes.io, whereas `pkgs/factory` is intentionally excluded while its opt-in trial runs (`docs/guides/product-layout.md`). Therefore `pkgs/server` MUST NOT depend on `pkgs/factory`. Instead, the pure four-target review routing, participation, authority, and independence domain lives in **`pkgs/okf/reviews`** inside the already-published `moonrockz/okf` module (ordered before `pkgs/server` in `publish_list`), where it directly imports `@product.AssuranceTier` and sits beside `pkgs/okf/workflows`. `pkgs/factory` continues to own only the situation and verification ledger consumed by `apps/tools` and `tests/factory-*`.
- **Workflow producer matching (`pkgs/okf/workflows/evaluate.mbt:128`)**: Exact `Producer` equality on `ArtifactFact` stays unchanged; authorized delegation is carried alongside as explicit `DelegationEvidence`.
- **Actor precedence (`pkgs/server/core/work_sources.mbt:884,918-931`)**: Authenticated login ALWAYS takes precedence over configured fallback actors (`gh` login -> `[reviews] actor` -> `[work] actor` -> `ReadOnly`).
- **Workspace persistence (`pkgs/server/comments.mbt`, `pkgs/server/comments_files.mbt`)**: Workspace JSONL logs require a per-workspace lock, no-follow file-kind check (to catch dangling symlinks before open), pre-append size limit check, and torn-last-line tolerance.
- **Tool exposure vs workspace files (`pkgs/server/core/tool_dispatch.mbt:55`, `pkgs/agents/providers/*/`)**: `InternalRpcOnly` removes a command from `/api/tools/*`, `mission-control tool`, and `mission-control mcp`. Because `WorkspaceWrite` agents can edit workspace files, `.mission-control/reviews-history.jsonl` is an auditable **trusted-writer attestation trail** (identical to `comments.jsonl` and `tooling/situation-ledger`), not a cryptographic guarantee against local filesystem edits.

## Goals / Non-Goals

### Goals
- Resolve scoped RACI assignments (`Responsible`, `Accountable`, `Consulted`, `Informed`) for people, teams, organizational roles, delegations, and AI agents with workflow-owner fallback for unresolved or emptied targets.
- Evaluate actor authority at response time and persist the authority snapshot on each recorded response, enforce creditable vs blocking response kinds, distinct-actor and distinct-principal matching, three-valued independence verification (`Verified`, `Failed`, `Unverified`), revision binding, and idempotency-first duplicate handling.
- Record AI agent provenance from real hosted sessions in `pkgs/agents/core` + `pkgs/server/agents.mbt` without ever exposing `ReasoningChunkRecorded` text in `AgentReviewEvidence`.
- Bind finding exceptions (with required author, evidence reference, and `(check_name, input_digest)` scope) into `pkgs/factory` (both `factory_decider` and `validate_replayed_event`) and `apps/tools` with deterministic offline replay.
- Deliver `Home / My reviews` and the approval revision-comparison view with keyboard access, 390 px mobile layout, Home persona switcher across `Today` and `My reviews`, informed notices separated from pending actions, and stale-revision recovery.

### Non-Goals
- Rego transition gate evaluation and CLI/server transition replay (Wave 7, tasks `7.1–7.2`).
- DRY finding detail, source comparison, and scoring rubric UI screens (Wave 7, remainder of `8.3`).
- Cryptographic signatures or out-of-workspace HSM storage for human approvals (trusted-writer audit trail during trial).

## Decisions

### REV-1. Pure RACI routing, participation, and authority model (`pkgs/okf/reviews`)

Place the pure four-target review domain in `pkgs/okf/reviews` (`moon.pkg` importing only `moonbitlang/core/{debug,json}` and `moonrockz/okf/product`) with smart constructors rejecting empty or control-character strings:

- **Identifiers**: `ActorId`, `TeamId`, `OrgRoleId`, `ActivityId`, `ArtifactRef`, `ArtifactRevision`, `ReviewRequestId`, `IdempotencyKey`, `DelegationId`, `PolicyVersion`.
- **Roles, requested responses, and creditable vs blocking response kinds**:
  - `RaciRole::Responsible` -> `RequestedResponse::ReviewVerdict`: creditable = `Approve`; blocking = `RequestChanges`.
  - `RaciRole::Accountable` -> `RequestedResponse::ExplicitApproval`: creditable = `Approve`; blocking = `ReturnForRevision`.
  - `RaciRole::Consulted` -> `RequestedResponse::Advice`: creditable = `Advise`; never blocking and never discharges a Tier 2 or Tier 3 approval gate.
  - `RaciRole::Informed` -> `RequestedResponse::NoticeOnly`: produces a notice in `recent_notices`; never creates a pending action and rejects response submissions with `NoticeOnlyRole`.
  - Any response kind incompatible with the request's `RaciRole` (e.g. `Advise` on an `Accountable` request) is rejected with `IncompatibleResponseKind`.
  - **Latest-response precedence per actor**: For a given `(request_id, active_revision, actual_actor)`, the actor's latest valid response supersedes their earlier response on that revision (so a later `Approve` from the same actor clears their prior `RequestChanges`). If **any** eligible actor's latest valid response on the active revision is blocking (`RequestChanges` or `ReturnForRevision`), the request outcome is `BlockedByResponse` (never `Satisfied`), even if quorum of other actors approved!
- **Participant targets, directory, and scoped RACI rules (`ParticipantDirectory`, `RaciRule`)**:
  - `ParticipantTarget`: `NamedPerson(ActorId)` | `Team(TeamId)` | `OrganizationalRole(OrgRoleId)` | `AiAgent(ActorId)`.
  - `ActorRecord`: `id : ActorId`, `display_name : String`, `kind : ActorKind` (`Human` | `AiAgent`), `active : Bool`.
  - Team memberships: `(team : TeamId, actor : ActorId, is_designated_contact : Bool)`.
  - Organizational role holders: `(role : OrgRoleId, actor : ActorId, scope : AssignmentScope)` where `AssignmentScope` filters optional `organization`, `suite`, `product`, `component`, `capability`, `stage`, `step`, `artifact_kind`, and `artifact_ref`.
  - Delegations: `DelegationRecord { id : DelegationId, principal : ActorId, delegate : ActorId, role_filter : OrgRoleId?, scope : AssignmentScope, valid_until_ms : Int64? }`.
  - **Assignment resolution (`resolve_raci_assignments`)**: matches every `RaciRule` whose `scope` matches the activity/artifact context, resolves direct active members + active in-scope delegates (at `at_ms`), records `selection_reason` and `policy_version`, and routes any target whose active direct-member set (and delegate set) is empty to `directory.workflow_owner` as `AssignmentResolution::UnresolvedFallback(owner~, reason~)`. An empty eligible set NEVER satisfies `AllMembers`, `AnyMember`, or `Quorum` with zero responses.
- **Response-time authority snapshot & delegation bounds**:
  - Authority is evaluated **at response time** (`recorded_at_ms`) against the directory snapshot in effect at submission and persisted on the `ReviewResponse` as `AuthoritySnapshot::{ Authorized(basis~, principal~, delegation_id~), AuthorityDenied(reason~) }`. Subsequent departure of an already-authorized approver does NOT retroactively invalidate their previously accepted approval on that revision; losing authority *before* responding rejects the submission with `AuthorityDenied` while leaving the assignment visible in history.
  - **Distinct-actor and distinct-principal matching (`evaluate_participation`)**:
    - `Designated`: satisfied by a creditable response from a designated contact or their active delegate.
    - `AnyMember`: satisfied by >= 1 creditable response from an eligible actor (or active delegate).
    - `AllMembers`: requires every direct active member of the target to be covered (by themselves or their active delegate) — never waits on extra non-member delegates, and never passes on an empty member set (which falls back to `workflow_owner`).
    - `Quorum(required~ : Int32)`: requires at least `required` (`>= 1`) creditable responses with **both** distinct `actual_actor` AND distinct `represented_principal` (so a principal and their own delegate cannot fill two quorum slots).
    - `RoleCombination(required_roles~ : ReadOnlyArray[OrgRoleId], require_distinct_actors~ : Bool)`: when `require_distinct_actors` is `true`, computes a maximum matching over creditable responses where each `actual_actor` AND each `represented_principal` can fill **at most one** required role slot; unfilled slots are reported in `outstanding_roles`.
- **Idempotency-first response admission (`record_review_response`)**:
  - Step 1: Check existing recorded responses for `idempotency_key` **FIRST** (before revision and authority checks). An exact match on `(request_id, expected_revision, actual_actor, response_kind, note)` returns `RecordOutcome::Duplicate(existing)` even if the active revision has since advanced (e.g. lost-reply retry after `v3` -> `v4`). Reusing the same `idempotency_key` with different fields returns `RecordOutcome::Rejected(IdempotencyConflict)`.
  - Step 2: Check `expected_revision == request.active_revision`; mismatch returns `RecordOutcome::StaleRevision(expected~, received~)` without mutating state.
  - Step 3: Check role compatibility and actor authority against the current directory at `recorded_at_ms`; failure returns `RecordOutcome::AuthorityDenied(reason~)`.
  - Step 4: Evaluate independence for the response and record `PersistedReviewResponse` with its `AuthoritySnapshot` and `IndependenceEvaluation`.

### GOV-1. Agent provenance without private reasoning (`pkgs/agents/core`, `pkgs/server/agents.mbt`, `pkgs/okf/reviews`)

In `pkgs/agents/core`:
- Add `ContextPreparation`:
  - `FreshContext(proof_ref~ : NonEmptyToken)` — requires an explicit non-empty proof reference; a new `SessionId` alone never constructs `FreshContext`.
  - `InheritedContext(parent_session~ : SessionId?)` — explicitly resumed or forked context.
  - `UnknownContext` — no context preparation proof was captured.
- Add `SessionProvenance` (immutable struct) carrying `session_id : SessionId`, `provider_id : ProviderId`, `model : ModelDescriptor?`, `context_preparation : ContextPreparation`, `supervisor : String?`, `authored_revisions : ReadOnlyArray[String]`, and `restricted_evidence_refs : ReadOnlyArray[String]`.
- Add additive `SessionCommand::RecordProvenance(provenance~ : SessionProvenance)` and `SessionEvent::ProvenanceRecorded(provenance~ : SessionProvenance)` with wire event type **`"agent.provenance.recorded"`** (matching existing `agent.session.started` convention in `pkgs/agents/core/codec.mbt:782`).
- Add pure projection `SessionTranscriptView::review_evidence_packet()` returning **`AgentReviewEvidence`** containing session/provider/model/context/supervisor/authored-revision facts and restricted references while **strictly excluding every `ReasoningChunkRecorded` chunk**.
- **Host capture (`pkgs/server/agents.mbt`)**: When starting or submitting a turn on a hosted session, emit `RecordProvenance` capturing `provider_id`, resolved `ModelDescriptor`, `ContextPreparation` (`FreshContext` with host-generated isolation proof when starting a fresh unresumed session, `InheritedContext` when resuming an existing external handle), `supervisor` (when known), and any revisions authored by that session.

In `pkgs/okf/reviews`:
- Represent authorship explicitly as `AuthorshipEvidence::{ VerifiedAuthor(actor~ : ActorId, revision~ : ArtifactRevision, model_family~ : String?, provider_id~ : String?, supervisor~ : ActorId?), UnknownAuthor }`.
- `evaluate_independence(required_tier, extra_conditions, authorship, response)` evaluates:
  - **Unknown authorship**: When `authorship` is `UnknownAuthor`, Tier 1+ separation of duties yields `Unverified("Artifact authorship is unknown")` — NEVER `Verified`.
  - **Tier 1 (`SeparateActors`)**: checks BOTH `response.actual_actor != author.actor` AND `response.represented_principal != author.actor` (so an author's delegate cannot approve the author's own work!), and for AI reviewers checks `active_revision` is not in `agent_evidence.authored_revisions` (even from a new session ID). Any match -> `Failed`.
  - **Tier 2 (`IndependentReview`)**: Tier 1 + for AI reviewers, `context_preparation` MUST be `FreshContext(proof_ref~)` (`InheritedContext` -> `Failed`, `UnknownContext` -> `Unverified`; a different model without fresh-context proof stays `Unverified`).
  - **Tier 3 (`IndependentHumanApproval`)**: Tier 2 + `reviewer_kind == Human` + creditable response (`Approve` for `Accountable` or `Responsible`; `Consulted` advice is advisory and cannot discharge Tier 2/3 gates). An AI agent submitting an approval at Tier 3 -> `Failed`.
  - **Extra conditions** (`SeparateModelFamily`, `SeparateProvider`, `SeparateSupervisor`, `RequireHumanApproval`): compare author vs reviewer metadata; known equality -> `Failed`, missing metadata on either side -> `Unverified`, verified distinct values -> `Verified(evidence_ref~)`.
  - Overall independence status is `Verified` iff every required condition is `Verified`; any `Failed` -> `Failed`; else any `Unverified` -> `Unverified`. Neither `Failed` nor `Unverified` credits a response toward satisfying a request.

### POL-1 (Wave 6 slice). Ledger exceptions, replay admission, and deterministic CLI replay (`pkgs/factory`, `apps/tools`)

Extend `pkgs/factory` (`model.mbt`, `identifiers.mbt`, `codec.mbt`, `decider.mbt`, `merge.mbt`, `views.mbt`):
- New smart constructor: `ExceptionId` (lowercase ASCII `[a-z0-9][a-z0-9-_]*`, max 64 chars, no whitespace or path separators).
- New `FactoryEvent` variants:
  - `ExceptionRecorded(exception_id~ : ExceptionId, finding_id~ : FindingId, scope~ : NonEmptyText, rationale~ : NonEmptyText, evidence_ref~ : NonEmptyText, authorized_by~ : OwnerIdentity, author_actor~ : ReviewerIdentity, check_name~ : CheckName, input_digest~ : InputDigest, recorded_at_ms~ : Int64, expires_at_ms~ : Int64?)` — wire type `"factory.exception.recorded.v1"`.
  - `ExceptionInvalidated(exception_id~ : ExceptionId, reason~ : ExceptionInvalidationReason, invalidated_at_ms~ : Int64)` — wire type `"factory.exception.invalidated.v1"`, where `ExceptionInvalidationReason` is `Expired` | `ScopeChanged(new_digest~ : InputDigest)` | `Revoked(by~ : OwnerIdentity, note~ : NonEmptyText)`.
- Validation enforced in **BOTH** `factory_decider` AND `validate_replayed_event` (`pkgs/factory/merge.mbt`):
  - Open change, unique `exception_id`, existing `finding_id`, valid `OwnerIdentity` passing `OwnerPolicy`, required `author_actor` and `evidence_ref`, required `(check_name, input_digest)` scope binding, independent approver (`authorized_by.to_string() != author_actor.to_string()`, else `ExceptionRequiresIndependentApprover`), and `expires_at_ms > recorded_at_ms` when `expires_at_ms` is present (else `InvalidExceptionExpiry`).
  - `InvalidateException` requires open change and existing `exception_id` not already invalidated (competing offline invalidations on the same `exception_id` are resolved deterministically during merge while keeping the first valid invalidation).
- **Permanent explicit invalidation & scope/time evaluation (`evaluate_exceptions(state, current_inputs, now_ms~)`)**:
  - Once an `ExceptionInvalidated` event is recorded, the exception is **permanently** invalidated (`Revoked` / `InvalidatedByScopeChange` / `Expired`) — reverting inputs to the older digest NEVER reactivates a permanently invalidated exception; a new exception ID must be recorded.
  - Otherwise, if `expires_at_ms` is `Some(exp)` and `now_ms >= exp` -> `Expired(expired_at_ms=exp)`.
  - Otherwise, look up `current_inputs.get(exception.check_name)`:
    - `None` -> `UnknownInputs(check_name~)` (NOT active; blocks landing!).
    - `Some(curr)` if `curr != exception.input_digest` -> `InvalidatedByScopeChange(recorded_digest~, current_digest=curr)` (NOT active; blocks landing!).
    - `Some(curr)` if `curr == exception.input_digest` -> `Active`.
  - In `evaluate_readiness(state, current_inputs, now_ms~)`: an `Active` exception waives the finding's `OpenBlockerFinding` block; any non-active exception (`Expired`, `InvalidatedByScopeChange`, `UnknownInputs`, `Revoked`) keeps the blocker open with an explicit `ReadinessBlocker` (`ExpiredException`, `InvalidatedException`, or `ExceptionInputsUnknown`) and preserves the exception in `ResumeBrief.exceptions` and `PrSummary`.
- **CLI additions (`apps/tools/factory_cli.mbt`, `factory_host.mbt`)**:
  - `mission-control-tools factory record-exception <change-id> --exception-id <id> --finding-id <fid> --scope <text> --rationale <text> --evidence <ref> --authorized-by <owner> --author <actor> --check <check-name> [--input-digest <digest>] [--recorded-at <ms>] [--expires-at <ms>]` (computes `--input-digest` from Git for `--check` if omitted; rejects missing `--author`, `--evidence`, or `--check` with exit code 2).
  - `mission-control-tools factory invalidate-exception <change-id> --exception-id <id> --reason expired|scope-changed|revoked [--new-digest <digest>] [--by <owner>] [--note <text>] [--at <ms>]`.
  - Optional `--now <epoch-ms>` on `brief` and `summary`. When `--now` is omitted, uses the host UTC wall clock (`now_ms`) and prints `evaluated_at_ms` explicitly in both text and `--json` output.

### Workspace review configuration, fixture format, and live history persistence (`pkgs/server/core`, `pkgs/server`)

- **Configuration (`pkgs/server/core/policy_config.mbt`)**: Decode `[reviews]` from layered `mission-control.toml` / `mission-control.local.toml` (never `.mission-control/workflow.toml`):
  ```toml
  [reviews]
  reviews_fixture = "fixtures/reviews.json"   # workspace-relative JSON file (RealPath confined, <= 1 MiB)
  actor = "ada"                                # optional fallback actor ONLY when no authenticated login exists
  ```
- **Actor precedence (P1-2)**:
  1. Authenticated GitHub login (`gh api user --jq .login` when `[work] github_assignments = true`) -> `Authenticated(login~, sources=[GitHub])`.
  2. `[reviews] actor` -> `ConfiguredActor(actor~)` (explicitly marked configured in report and persisted history).
  3. `[work] actor` -> `ConfiguredActor(actor~)`.
  4. Otherwise -> `ReadOnly(reason~)` (response actions disabled; `submit_review_response` returns `AuthorityDenied`).
- **Fixture JSON schema (`reviews_fixture`)**:
  - Includes `workflow_owner`, `directory` (`actors`, `teams`, `roles`, `delegations`), `rules` (array of scoped `RaciRule` declarations resolved via `@reviews.resolve_raci_assignments`), `requests` (each with `id`, `artifact_id`, `artifact_title`, `artifact_kind`, `artifact_path`, `revision`, `author` (optional — missing gives `Unverified`!), `authored_revision`, `author_model_family`, `author_provider`, `author_supervisor`, `policy_version`, `required_tier`, `extra_conditions`, `activity`, `previous_revision_summary`, `requested_change_summary`, `workflow_trail`, `scope`, `requester`, `question`, `progress_effect`, `linked_product`, `linked_capability`, `linked_component`, `history`), and `notices` (for `Informed` targets).
  - **Policy floor enforcement (P1-6)**: When evaluating each request, the server ALSO runs the Wave 5 product/policy evaluator (`evaluate_policy_across_targets`) for the request's linked product/component/capability/activity and enforces `effective_tier = max(request.required_tier, policy_eval.effective_minimum)` plus union of mandatory policy conditions — so a request can never declare a weaker assurance tier than effective workspace policy.
- **Live response persistence (`.mission-control/reviews-history.jsonl`, P2-6)**:
  - Reuses the `pkgs/server/comments_files.mbt` / `pkgs/server/comments.mbt` file safeguards: per-workspace async lock, no-follow file-kind check (catching dangling symlinks), workspace containment via `RealPath`, pre-append 4 MiB size check, and torn-last-line tolerance with visible diagnostics.
  - Each JSONL line is a versioned `PersistedReviewResponse` (`schema_version = 1`): `request_id`, `artifact_revision`, `policy_version`, `idempotency_key`, `actual_actor`, `actor_authority_kind` (`Authenticated` | `Configured`), `represented_principal`, `delegation_id`, `selection_reason`, `authority_basis`, `response_kind`, `independence_verdict`, `agent_evidence`, `note`, `recorded_at_ms`.
  - Externally appended lines (including hand-edited lines) are validated on load through the same schema/integrity parser: valid lines appear clearly attributed as trusted-writer history entries and malformed/corrupt lines surface as visible problems without crashing reads.
- **Contract commands & Tool Registry (`pkgs/contracts/app/reviews.mbt`, `tool_registry.mbt`)**:
  - `list_workspace_reviews` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `"reviews"`): returns `WorkspaceReviewsReport`.
  - `submit_review_response` (`WorkspaceMutation`, `WorkspaceScoped`, `InternalRpcOnly`, namespace `"reviews"`): checks `idempotency_key` first, then `expected_revision`, then actor authority & role compatibility, evaluates independence, persists under the workspace lock, and returns `Accepted` | `Duplicate` | `StaleRevision` | `IdempotencyConflict` | `AuthorityDenied` | `Unavailable`.

### UI-1 (Wave 6 slice). `Home / My reviews` and Approval View (`apps/web`)

- **Navigation & Home header (`apps/web/state/home.mbt`, `apps/web/chrome/list_column.mbt`, `apps/web/home/`)**:
  - Replace `HomeView::PersonaView(Reviewer)` with `HomeView::MyReviews` (`label = "My reviews"`, `is_ready() = true`, badge showing pending review count when > 0).
  - Render `Today | My reviews` sub-tabs (`role="tablist"`, `ArrowLeft`/`ArrowRight`/`Home`/`End` roving focus) and the `HomePersona` perspective switcher in the shared Home header so switching persona from either `Today` or `My reviews` preserves `selected_review_id`, `selected_review_revision`, `approval_view_open`, and actor permissions.
  - Guard per-project `list_workspace_reviews` loads with `reviews_epochs` and `ReviewsLoad::{ ReviewsWaiting, ReviewsReady, ReviewsFailed(seq, reason, last_report) }`, preserving the last report across refresh failures without retry loops.
- **`My reviews` view (`apps/web/home/reviews.mbt`)**:
  - Header question: `"What changed, and what evidence supports it?"`
  - Left column: selectable **Review requests** list with artifact ID + revision, distinct action badge (`Advise`, `Review`, `Decide`), title, workflow trail + RACI role, and assignment source badge; separate **Recent** section below for `Informed` notices (`No response needed`, zero action controls).
  - Right detail panel: RACI badge, artifact ID + revision, workflow trail, requester, assignment reason + expandable **Assignment details** disclosure (`aria-expanded`), question, progress-effect callout, primary button opening the comparison/decision view, and linked product/component card.
- **Approval / Revision Comparison view (`apps/web/home/reviews.mbt`)**:
  - `< All reviews` back button restoring list selection and keyboard focus.
  - Left column: artifact title, kind, question, **Previous revision** box, **`<rev> · Requested change`** box, linked **Capability** and **Component** navigation cards, and **Decision history** showing prior-revision decisions marked historical (`Does not fulfill <active_rev>`).
  - Right column: RACI badge, `Your response`, workflow trail, requester, role/delegation authorization statement, expandable **Assignment details**, participation & independence status card (citing `Verified` / `Failed` / `Unverified` conditions), progress-effect callout, response note textarea, and role-appropriate buttons (`Approve` + `Return for revision` for `Accountable`; `Approve` + `Request changes` for `Responsible`; `Send advice` for `Consulted`), disabled with explanation when `can_respond == false`.
  - **Stale revision recovery**: on `StaleRevision(expected~, received~, updated_report~)`, keeps the user's draft note, refreshes the request to `expected`, displays a prominent stale-revision alert naming `received` and `expected`, and requires explicit confirmation on `expected`.
  - **Responsive layout**: two-column grid above `860px`, single-column stacked layout at `390px` with zero horizontal overflow.

### Domain terminology decisions

Add settled terms to `.mission-control/dictionary/local.ttl` via `dictionary add` + `dictionary format`:
- **Review request** (`local:review-request`): A revision-bound workflow request assigning a participant target (`Responsible`, `Accountable`, `Consulted`, or `Informed`) to an artifact and workflow activity.
- **Participation rule** (`local:participation-rule`): The rule (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, or `RoleCombination`) determining which eligible distinct actors and principals satisfy a review request.
- **Finding exception** (`local:finding-exception`): An independently approved, scope-bound and optionally time-bounded exception recorded in the verification ledger that temporarily waives a finding while preserving full invalidation history.

## Risks / Trade-offs

- **Forward compatibility of new ledger and agent event types**: New readers decode all older ledger and agent streams unchanged (`v1` backward compatible). Older `mission-control-tools` or server binaries reject the new wire event types (`factory.exception.recorded.v1`, `factory.exception.invalidated.v1`, `agent.provenance.recorded`) with `UnknownEventType` without mutating stored bytes, so streams containing exceptions or provenance require Wave 6+ binaries.
- **Trusted-writer boundary for workspace history**: `.mission-control/reviews-history.jsonl` lives in the workspace and is guarded against tool/MCP forgery (`InternalRpcOnly`), path traversal, dangling symlinks, concurrent writes, and size limits, while remaining a trusted-writer attestation trail for local filesystem writes.

## Migration Plan

1. New readers replay existing ledger branches and agent session streams with zero migration; teams opting into exceptions or provenance upgrade to the Wave 6+ binary first.
2. Workspaces without `[reviews]` in `mission-control.toml` see a clean empty state in `Home / My reviews` with zero behavior change to `Home / Today`.
3. Rollback removes `[reviews]` from `mission-control.toml`; streams that have already recorded new exception events remain readable only by Wave 6+ `mission-control-tools` binaries (existing pre-exception streams stay compatible with earlier versions).
