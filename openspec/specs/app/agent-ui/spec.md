# app/agent-ui Specification

## Purpose

Provide an accessible layer-4 Rabbita Web and Desktop UI for enlisting AI agents, reconciling watermarked live-streaming session transcripts across reconnects, launching server-resolvable contextual authoring actions, rendering independent verification and proposal apply controls, and invalidating cached Rules views on apply.

## Requirements

### Requirement: Layered pure agent UI boundary
The web UI module SHALL place `apps/web/agents` at layer 4 and agent state reducers in `apps/web/state` free of `extern "js"` bindings and network transport imports, SHALL compose the drawer in `apps/web/app.mbt` routing shared actions through `ActionChosen`, and SHALL isolate all agent RPC calls and `agent_session_event` SignalR subscriptions inside `apps/web/connection`.

#### Scenario: Pure agent sub-packages compile without JS FFI
- **WHEN** `apps/web` is checked and tested
- **THEN** `apps/web/agents` and `apps/web/state` contain zero `extern "js"` declarations and zero imports from `apps/web/connection` or `apps/web/browser`

### Requirement: Agent Sessions drawer and effective-policy composer
WHEN an open project is connected, the UI SHALL provide an Agent Sessions drawer and composer that filters `MutationPolicy` strictly by `effective_allowed_mutations` (defaulting to `ReadOnly`, resetting invalid modes on provider switch, and rechecking on submit), disables unavailable providers with hints, and disables mutations while `Reconnecting…` (retaining pending `client_request_id` drafts for reconnect reconciliation).

#### Scenario: Trusted policy ceiling disables provider write mode in composer
- **WHEN** the server reports `claude` as `Available` with declared `WorkspaceWrite` capability under a workspace ceiling of `effective_allowed_mutations = [ReadOnly]`
- **THEN** the composer enables `ReadOnly` and disables `WorkspaceWrite` and `IsolatedWorktree` for `claude`

#### Scenario: Disconnected state disables agent mutations and reconciles pending requests via ClientRequestId
- **WHEN** the connection drops after submitting `Start` or `Send` with `client_request_id` before a reply arrives
- **THEN** the UI retains the draft in `PendingReconciliation`, disables duplicate submission while `Reconnecting…`, reconciles against server sessions on reconnect, and never launches a duplicate turn

### Requirement: Watermark-reconciled live transcript and session switching
WHILE an agent session is open, the UI SHALL reconcile `read_agent_session` (`last_committed_sequence`) with live `agent_session_event` items by buffering live events during in-flight reads, skipping sequences `<= last_committed_sequence`, re-fetching once on a sequence gap, discarding obsolete replies via `(session_id, read_generation)`, and attaching late `(turn_id, proposal_id)` events to their owning turn.

#### Scenario: Permuted snapshot and live events reproduce an exact ordered fold without duplicates
- **WHEN** the UI receives live event 4 while a reconnect `read_agent_session` (covering through `last_committed_sequence = 3`) is in flight, or switches to another session before an old read reply arrives
- **THEN** the reducer applies events 1 through 4 exactly once in order for the active session and discards obsolete replies from the prior session

#### Scenario: Late verification for Turn A attaches to Turn A after Turn B starts
- **WHEN** Turn A completes, Turn B starts, and `VerificationAttached(turn_id = A, proposal_id = P)` arrives over SignalR
- **THEN** the transcript attaches the verification report to Turn A without modifying Turn B

### Requirement: Server-resolvable contextual authoring triggers
The UI SHALL provide `Enlist agent` actions binding writable workspace documents (`AuthorDocument`), exact `FindingRef` items (`ResolveFindings`), editable Data Dictionary targets (`AuthorDataDictionary`), and editable workspace rule packs (`AuthorRegoRule`), and SHALL disable contextual authoring (emitting no authoring RPC) for mounted documents, built-in rule sets, `All rules`, and read-only gates.

#### Scenario: Enlisting an agent from one of two findings on the same line binds the exact FindingRef
- **WHEN** a user clicks `Enlist agent` on the second of two findings from the same rule on the same line in Scoring
- **THEN** the composer opens pre-bound to `ResolveFindings` with that exact `FindingRef` (`document_fingerprint`, `part_id_or_ordinal`, `occurrence_index`) in `ReadOnly` mode

#### Scenario: Unsupported mounted document or built-in rule selection emits no authoring RPC
- **WHEN** a user views a mounted external Knowledge Base document or selects a built-in rule set in Rules
- **THEN** contextual authoring (`AuthorDocument` / `AuthorRegoRule`) is disabled with an explanatory hint and no authoring RPC is dispatched for that target

### Requirement: Independent verification rendering, gated proposal apply, and Rules cache invalidation
WHEN an authoring turn produces a `VerificationReport`, the UI SHALL render checks and optional `ScoreDelta` independently of apply eligibility, SHALL show `Apply proposal` ONLY for an `Eligible` `ReadOnly` proposal, SHALL handle typed `ApplyAgentProposalReply` variants cleanly, and SHALL invalidate all cached `read_rule_plan` scopes for that workspace on `Applied`.

#### Scenario: Direct-write VerificationReport without a proposal or score delta shows no Apply button
- **WHEN** a `WorkspaceWrite` Data Dictionary turn commits a `VerificationReport` with no `ReadOnly` proposal and `score_delta = None`
- **THEN** the UI renders the verification checks and omits the `Apply proposal` button

#### Scenario: Applying a rule-pack proposal invalidates all cached Rules scopes for the workspace
- **WHEN** a user has loaded both the policy root and a bundle scope in Rules and `apply_agent_proposal` returns `Applied` for a root-pack edit
- **THEN** the UI reloads the currently visible Rules scope and clears cached replies for all other scopes of that workspace so revisiting the bundle scope fetches fresh data

#### Scenario: Typed StaleConflict reply shows non-fatal recovery notice
- **WHEN** `apply_agent_proposal` returns `ApplyAgentProposalReply::StaleConflict`
- **THEN** the UI displays a non-fatal stale-conflict recovery notice without clearing the transcript
