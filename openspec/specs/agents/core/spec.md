# agents/core Specification

## Purpose

Provide the pure four-target domain model for AI agent enlistment in `moonrockz/mission-control-agents`, including validated identifiers, capability-tiered mutation policies, open provider and action traits, delta-normalized usage accounting, crash-recoverable event-sourced `AgentSession` decider, proposal admission states, and watermarked session projections.

## Requirements

### Requirement: Validated agent domain identifiers and wrappers
The agent core SHALL validate `ProviderId` (non-empty lowercase ASCII letters, digits, and hyphens up to 64 characters), `ModelFamily`, `ModelVersion`, `SessionId`, `TurnId`, `ClientRequestId`, `TurnOwner`, `WorktreeBinding`, and `ExternalSessionHandle` through smart constructors, and SHALL reject empty or malformed inputs with typed errors.

#### Scenario: Valid provider identifier parses cleanly
- **WHEN** a caller constructs `ProviderId("claude")` or `ProviderId("github-copilot")`
- **THEN** construction succeeds and preserves the canonical identifier text

#### Scenario: Invalid provider identifier fails with a typed error
- **WHEN** a caller constructs `ProviderId("")` or `ProviderId("Claude Code!")`
- **THEN** construction raises a typed validation error

#### Scenario: Valid model family and version parse cleanly
- **WHEN** a caller constructs `ModelFamily("claude")` and `ModelVersion("4.6")`
- **THEN** construction succeeds and preserves the canonical family and version text

#### Scenario: Invalid model family or version fails with a typed error
- **WHEN** a caller constructs `ModelFamily("Claude Sonnet")` or `ModelVersion(" 4.6 ")`
- **THEN** construction raises a typed validation error

### Requirement: Capability-tiered mutation policy and streaming granularity
The agent core SHALL define `MutationPolicy` (`ReadOnly`, `WorkspaceWrite`, `IsolatedWorktree`) defaulting to `ReadOnly`, SHALL declare each provider's supported mutation policies and `StreamGranularity` (`TokenDeltas`, `ItemUpdates`, `CompletedOnly`) inside an immutable `CapabilitySet`, and SHALL reject any session whose policy exceeds either the provider's `CapabilitySet` or the effective trusted ceiling.

#### Scenario: Provider refuses unsupported mutation policy
- **WHEN** a caller attempts to start a session with `MutationPolicy::IsolatedWorktree` on a provider whose `CapabilitySet` permits only `ReadOnly` and `WorkspaceWrite`
- **THEN** the `AgentSession` decider rejects the command with `UnsupportedMutationPolicy` and emits zero events

### Requirement: Event-sourced AgentSession decider with crash recovery
The agent core SHALL model each session as a pure `moonrockz/eventing` `Decider` over `SessionCommand` and `SessionEvent`, SHALL record `TurnOwner` on `TurnSubmitted`, SHALL settle each `TurnId` with at most one terminal event across `Running` and `Cancelling` (including `RecoverOrphanedTurn` -> `TurnInterrupted` for a dead owner), SHALL reject stale callbacks with `StaleTurn`, and SHALL reject commands after `SessionClosed`.

#### Scenario: Concurrent turn submission is rejected while a turn is active
- **WHEN** a caller sends `SubmitTurn` with a distinct `ClientRequestId` while a previous turn is `Running` or `Cancelling`
- **THEN** the decider rejects the command with `TurnAlreadyActive` and leaves the active turn unchanged

#### Scenario: Orphaned active turn recovers cleanly after runtime restart
- **WHEN** a replayed session is in `Running` or `Cancelling` for a dead `TurnOwner` and the runtime dispatches `RecoverOrphanedTurn`
- **THEN** the decider emits `TurnInterrupted`, returns the session to `Ready`, rejects late callbacks for the old `TurnId` with `StaleTurn`, and admits a subsequent `SubmitTurn`

#### Scenario: Completion racing cancellation produces exactly one terminal event
- **WHEN** a session is in `Cancelling` and `CompleteTurn` arrives before `CompleteCancel`
- **THEN** the decider emits `TurnCompleted`, returns the session to `Ready`, and rejects a subsequent `CompleteCancel` for that `TurnId` with `StaleTurn`

#### Scenario: Closed session rejects further commands
- **WHEN** a session emits `SessionClosed` and a caller sends `SubmitTurn`
- **THEN** the decider rejects the command with `SessionAlreadyClosed`

### Requirement: ClientRequestId turn submission idempotency
WHEN a caller submits `StartSession` or `SubmitTurn` with a `ClientRequestId` that already committed on the session, the decider SHALL return the previously committed identifier without emitting duplicate events.

#### Scenario: Duplicate ClientRequestId is idempotent
- **WHEN** a caller retries `SubmitTurn` with a `ClientRequestId` that already committed on the session
- **THEN** the decider returns the existing `TurnId` without emitting a second `TurnSubmitted` event

### Requirement: Scope-aware usage normalization
The agent core SHALL tag provider-reported `Usage` with `UsageReportScope` (`TurnDelta` or `CumulativeSessionSnapshot`), SHALL normalize cumulative provider snapshots against the session's prior committed baseline into per-turn deltas without double-counting, SHALL record a typed baseline-reset notice if a cumulative counter decreases below the prior baseline, and SHALL retain observed usage on completed, failed, cancelled, and interrupted turns.

#### Scenario: Resumed cumulative usage snapshots do not double-count tokens
- **WHEN** turn 1 commits a `CumulativeSessionSnapshot` of 100 input tokens and turn 2 commits a `CumulativeSessionSnapshot` of 300 input tokens on the same resumed thread
- **THEN** turn 1 records 100 input tokens, turn 2 records a delta of 200 input tokens, and the session total equals 300 input tokens after replay

### Requirement: Proposal lifecycle and watermarked session projections
The agent core SHALL track each proposal's replayable `ProposalAdmissionState` (`PendingVerification`, `Eligible`, `BlockedByVerification`, `Applying`, `Applied`, `Stale`, `Superseded`) keyed by `(turn_id, proposal_id, content_digest)`, and SHALL provide pure `moonrockz/eventing` `View` projections (`SessionSummaryView`, `SessionTranscriptView`) carrying a `last_committed_sequence` watermark and folding events idempotently by sequence across all four targets.

#### Scenario: Late verification attaches to its owning turn after a later turn starts
- **WHEN** turn A completes, turn B starts, and `VerificationAttached` arrives referencing turn A's `turn_id` and `proposal_id`
- **THEN** `SessionTranscriptView` attaches the verification report and updated admission state to turn A without mutating turn B

#### Scenario: Replaying an overlapping event batch does not duplicate text or usage
- **WHEN** a projection with `last_committed_sequence = 4` receives events 3, 4, and 5
- **THEN** events 3 and 4 are ignored idempotently and the resulting projection equals a single ordered fold of events 1 through 5

### Requirement: Open AgentProvider and AgentAction traits
The agent core SHALL expose a provider-neutral open `AgentProvider` trait returning normalized `TurnOutcome` (carrying optional `structured_output : Json?` and `effective_working_dir`) and an open `AgentAction` trait with a built-in `GeneralAction` for packing typed `SubjectRef` targets into a pure `ContextPacket`.

#### Scenario: GeneralAction builds a context packet for a workspace target
- **WHEN** a caller invokes `GeneralAction` with a `SubjectRef::Workspace` target and a user prompt
- **THEN** `GeneralAction` returns a `ContextPacket` containing the prompt and target binding with default policy `ReadOnly`

### Requirement: Structured model descriptor with raw identifier fallback
The agent core SHALL provide an immutable `ModelDescriptor` carrying `provider : ProviderId`, optional `family : ModelFamily?`, optional `version : ModelVersion?`, and `id : ModelName`. WHEN a custom or uncataloged model has only a provider and raw model identifier, the agent core SHALL construct a valid descriptor with `family = None` and `version = None` without synthesizing unverified metadata.

#### Scenario: Cataloged model carries structured provider, family, version, and identifier
- **WHEN** a trusted catalog constructs a `ModelDescriptor` with provider `claude`, family `claude`, version `4.6`, and identifier `claude-sonnet-4.6`
- **THEN** the descriptor exposes all four immutable fields and preserves equality across JSON round-trips

#### Scenario: Uncataloged custom model falls back to raw identifier
- **WHEN** a caller constructs a `ModelDescriptor` from provider `custom-local` and raw model identifier `my-finetuned-v1` without family or version metadata
- **THEN** construction succeeds with `family = None` and `version = None`, preserving `provider` and `id`

### Requirement: Session provenance and reasoning-free review evidence
The agent core SHALL record structured `SessionProvenance` (session, provider, optional `ModelDescriptor`, `ContextPreparation`, supervisor, authored revisions, and restricted evidence references) via additive `ProvenanceRecorded` (`agent.provenance.recorded`). The agent core SHALL require an explicit non-empty proof reference for `FreshContext` and SHALL exclude every `ReasoningChunkRecorded` chunk from `AgentReviewEvidence`.

#### Scenario: Fresh context proof is captured without leaking private reasoning
- **WHEN** a session records `ProvenanceRecorded` with `FreshContext(proof_ref="isolation-proof-1")` alongside `ReasoningChunkRecorded("private chain of thought")` and completes its turn
- **THEN** `review_evidence_packet()` returns `AgentReviewEvidence` preserving session, provider, model, fresh-context proof, supervisor, and restricted references while its fields and serialized JSON contain zero text from `ReasoningChunkRecorded`

#### Scenario: Inherited and unknown context provenance stay distinct from fresh context
- **WHEN** one session records `InheritedContext(parent_session=Some(parent))` and another records `UnknownContext` (or no provenance event)
- **THEN** neither session projects `FreshContext`, and existing sessions without `ProvenanceRecorded` replay cleanly with `UnknownContext`
