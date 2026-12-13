# tooling/situation-ledger Specification

## Purpose

Provide an event-sourced change verification and delivery-situation ledger whose pure transition rules enforce review budgets, concrete finding-closure targets, required-check and content-addressed input-digest freshness, blocker protection, and atomic non-converging loop escalation, and project compact summaries for agents, reviewers, and factory health measurement.

## Requirements

### Requirement: Change stream lifecycle
The ledger SHALL start each tracked change with a `ChangeOpened` event carrying its base branch, optional OpenSpec change name, and configured `RequiredCheckSet`, and SHALL treat `ChangeClosed` (`Merged` or `Abandoned`) as terminal. WHEN a command targets a closed change or attempts to open an already open change, the ledger SHALL reject the command with a typed error.

#### Scenario: Open and close a change
- **WHEN** an author opens change `add-widget` on base branch `main` with required checks `[lint, test:wasm]` and later closes the change as `Merged` at commit `8cc9c3a`
- **THEN** the ledger records `ChangeOpened` and `ChangeClosed` and marks the change terminal

#### Scenario: Write after close
- **WHEN** an author attempts to record evidence or open a situation on a closed change
- **THEN** the ledger rejects the command and appends no event

### Requirement: Portable identifiers and domain values
The ledger SHALL parse all identifiers, revisions, input digests, owner identities, and check names at the boundary. The ledger SHALL restrict `ChangeId` to lowercase ASCII kebab-case (`[a-z][a-z0-9-]*`, maximum 64 characters, no consecutive or trailing hyphens, no dots or separators, and no Windows reserved device names).

#### Scenario: Case aliases and dot components rejected
- **WHEN** a caller supplies `ChangeA`, `..`, `.hidden`, `a/b`, or `con` as a `ChangeId`
- **THEN** parsing fails with a typed error before any transition or path resolution runs

#### Scenario: Valid lowercase kebab-case change identifier
- **WHEN** a caller supplies `add-factory-situation-ledger` as a `ChangeId`
- **THEN** parsing succeeds and yields the canonical lowercase identifier

### Requirement: Scope-bound one-review limit
The ledger SHALL track completed `Adversarial` and `Code` reviews by logical `ReviewScopeId` independently of revision SHA. WHEN a review targets a `(kind, scope_id)` that already completed, the ledger SHALL reject the command unless an unconsumed `AdditionalReviewAuthorized` event matching that exact `(kind, scope_id)` and a non-empty `OwnerIdentity` exists.

#### Scenario: Duplicate review in same scope after correction
- **WHEN** a `Code` review completed for scope `stage-1` at revision `rev-1`, a correction moves the branch to `rev-2` in the same scope `stage-1`, and another agent submits a second `Code` review for `stage-1` without authorization
- **THEN** the ledger rejects the command with `ReviewBudgetReached`

#### Scenario: Authorization is scope-bound and single-use
- **WHEN** an owner records `AdditionalReviewAuthorized` for `(Code, stage-1)`
- **THEN** one second `Code` review for `stage-1` is accepted, a `Code` review for `stage-2` cannot consume that authorization, and a third `Code` review for `stage-1` is rejected with `ReviewBudgetReached`

#### Scenario: Added work in a new scope receives its first review
- **WHEN** an author adds new work under a new `ReviewScopeId` `stage-2` and submits a `Code` review for `stage-2`
- **THEN** the ledger accepts the review without requiring an extra-round authorization

### Requirement: Owner attestation trust boundary
The ledger SHALL require a parsed non-empty `OwnerIdentity` and reason for `AdditionalReviewAuthorized`, `WaivedByOwner`, and `ExceptionRecorded`, and SHALL surface those records visibly in `ResumeBrief` and `PrSummary` as auditable trusted-writer attestations rather than cryptographic signatures.

#### Scenario: Waiver without valid owner identity is rejected
- **WHEN** a caller submits `WaivedByOwner`, `AdditionalReviewAuthorized`, or `ExceptionRecorded` with an empty owner identity
- **THEN** parsing or transition fails with a typed error

### Requirement: Finding closure bound to concrete condition and fresh passing evidence
Each finding SHALL declare its severity, concrete closure condition, required evidence (`Structural`, `Behavioral`, or `Proof(obligation)`), and optional `expected_check`. WHEN `FindingClosed` closes a finding, the ledger SHALL require fresh passing evidence whose `addresses_findings` contains that `finding_id`, whose check matches `expected_check` when set, and whose kind satisfies the required evidence.

#### Scenario: Unrelated passing behavioral check cannot close a parser finding
- **WHEN** finding `F1` requires `Behavioral` evidence on `expected_check: test:parser` and an author tries to close `F1` with passing `Behavioral` evidence from `test:cli` or evidence that does not address `F1`
- **THEN** the ledger rejects `FindingClosed` with `EvidenceDoesNotAddressFinding`

#### Scenario: Undischarged proof cannot close a proof finding
- **WHEN** finding `F2` requires `Proof(obligation: inv-1)` and an author supplies proof evidence whose outcome is `Unresolved` or whose obligation is `inv-2`
- **THEN** the ledger rejects `FindingClosed` with `InsufficientEvidenceKind`

#### Scenario: Matching fresh regression evidence closes finding and tracks staleness
- **WHEN** finding `F1` is closed with fresh passing `Behavioral` evidence addressing `F1` (with prior reproduction reference) and later the current input digest for `F1`'s closing check changes
- **THEN** `FindingClosed` succeeds initially, and landing readiness later reports `Blocked` with `StaleClosureEvidence` until fresh passing evidence supersedes it

### Requirement: Content-addressed evidence freshness and latest-result precedence
The ledger SHALL record check results through `EvidenceRecorded` with check name, kind, revision, input digest, target environment, command or location, addressed findings, and outcome. WHEN evaluating a check against `CurrentInputs`, the ledger SHALL classify the latest recorded evidence as `Missing`, `Failed`, `Unresolved`, `UnknownInputs`, `Stale`, or `Fresh`.

#### Scenario: Later failure supersedes earlier pass on same digest
- **WHEN** `test:wasm` records `Passed` on digest `d1` and subsequently records `Failed` on `d1`
- **THEN** check evaluation reports `Failed` rather than `Fresh`

#### Scenario: Content-addressed revert restores freshness
- **WHEN** `test:wasm` records `Passed` on `d1`, current inputs move to `d2` (`Stale`), and then inputs revert to `d1` with no intervening failure
- **THEN** check evaluation reports `Fresh` because the latest evidence digest equals `d1`

### Requirement: Situation tracking and blocker protection
The ledger SHALL track delivery situations through `SituationOpened`, `AttemptRecorded`, `SituationEscalated`, and `SituationResolved`. WHEN a situation has kind `Blocker`, the ledger SHALL reject `SituationResolved` unless resolution supplies fresh passing evidence addressing the blocker or an explicit `WaivedByOwner` attestation.

#### Scenario: Blocker resolved by mitigation note alone
- **WHEN** an author tries to resolve an open `Blocker` situation with `Mitigated` and no fresh passing evidence or owner waiver
- **THEN** the ledger rejects the command with `BlockerRequiresEvidenceOrWaiver`

#### Scenario: Non-blocker situation mitigated
- **WHEN** an author resolves a `FlakyCheck` or `EnvironmentFault` situation with a mitigation record
- **THEN** the ledger appends `SituationResolved` and clears the active situation

### Requirement: Atomic non-converging loop escalation and pre-flight check
WHEN `RecordAttempt` brings consecutive failures for `(situation_id, input_digest)` to `LoopThreshold` (default `2`), the ledger SHALL emit `AttemptRecorded` and `SituationEscalated(NonConvergingLoop)` in one atomic batch. WHILE a situation is escalated on that digest, the ledger SHALL reject retries on that digest and SHALL expose a pure `can_attempt` pre-flight check.

#### Scenario: Second identical failure atomically emits attempt and escalation
- **WHEN** a situation already has one `Failed` attempt on digest `d3` under threshold `2` and receives a second `Failed` attempt on `d3`
- **THEN** the decider emits `[AttemptRecorded, SituationEscalated(NonConvergingLoop)]` in one batch and blocks a third attempt on `d3` even immediately after reload

#### Scenario: Pre-flight check stops wasted execution
- **WHEN** a caller checks `can_attempt(state, S1, d3)` after `S1` is escalated on `d3`
- **THEN** `can_attempt` returns `Blocked(LoopBlockedUntilInputsChange)` before any command executes

#### Scenario: Changed input digest resumes progress
- **WHEN** a situation is escalated for `NonConvergingLoop` on `d3` and a code fix produces new digest `d4`
- **THEN** `can_attempt(state, S1, d4)` allows the attempt and `RecordAttempt` on `d4` succeeds

### Requirement: Stateless escalation reactor
WHEN a `SituationEscalated` event is passed to the ledger's stateless reactor, the ledger SHALL emit a deterministic advisory reaction identifying the situation and escalation reason without requiring external state.

#### Scenario: Escalated situation emits advisory reaction
- **WHEN** `SituationEscalated(S1, NonConvergingLoop)` is fed to the reactor
- **THEN** the reactor emits `PauseAndNotifyOwner(S1, NonConvergingLoop)`

### Requirement: Landing readiness evaluation
WHEN a caller evaluates landing readiness against `RequiredCheckSet`, `CurrentInputs`, and `now_ms`, the ledger SHALL report `Blocked` listing every active reason whenever any `Blocker` finding is open without an `Active` exception, any closed finding's closing evidence is `Stale` or failed, any `Blocker` or escalated situation is active, or any required check is not `Fresh`.

#### Scenario: Missing required check blocks landing
- **WHEN** a change declares required check `test:wasm` and no evidence has been recorded for `test:wasm`
- **THEN** landing readiness reports `Blocked` including `MissingCheck(test:wasm)`

#### Scenario: Ready when blockers are closed and required checks are fresh
- **WHEN** all findings and situations are closed (or covered by an `Active` exception), all closing evidence is fresh, and every required check is `Passed` and `Fresh`
- **THEN** landing readiness reports `Ready`

### Requirement: Verification ledger finding exceptions and deterministic replay
The ledger SHALL record finding exceptions via additive `ExceptionRecorded` and `ExceptionInvalidated` events with required `author_actor`, `evidence_ref`, and `(check_name, input_digest)` scope binding, rejecting self-approval and invalid expiry in both live commands and replay admission. WHEN replaying at `now_ms`, the ledger SHALL preserve all history and treat explicit invalidation as permanent.

#### Scenario: Active exception waives finding until expiry and blocks after expiry on replay
- **WHEN** an open blocker finding receives an independently approved exception with `recorded_at_ms = 1000`, `expires_at_ms = 5000`, `check_name = "test:wasm"`, and `input_digest = d1`
- **THEN** replaying readiness at `now_ms = 4000` with `test:wasm -> d1` treats the exception as `Active`, and replaying the exact same ledger at `now_ms = 5000` reports the exception as `Expired`, preserves it in history, and blocks landing

#### Scenario: Self-approved or missing-author exception is rejected in live and replay paths
- **WHEN** a caller or synced event submits `ExceptionRecorded` with `authorized_by` equal to `author_actor` or omits `author_actor` or `evidence_ref`
- **THEN** both `factory_decider` and `validate_replayed_event` reject the exception with a typed error

#### Scenario: Scope digest change or missing current inputs invalidates an active exception
- **WHEN** an exception is bound to `(test:wasm, d1)` and `CurrentInputs` either moves `test:wasm` to `d2` or omits `test:wasm`
- **THEN** replay marks the exception `InvalidatedByScopeChange` or `UnknownInputs`, retains the historical record, and blocks landing; once an explicit `ExceptionInvalidated` event is recorded, reverting to `d1` does not reactivate it

### Requirement: Projected read models
The ledger SHALL provide three pure read-model projections over stored event streams: `ResumeBrief` for a compact agent handoff summary, `PrSummary` for a Markdown verification summary, and `FactoryHealth` for cross-change counts strictly derivable from stored events.

#### Scenario: Fresh context reads resume brief
- **WHEN** an agent requests `ResumeBrief` for an active change with completed review scopes, one open finding, one missing check, and one stale check
- **THEN** the projection returns completed review scopes, open findings with closure targets, active situations, check statuses, and `Blocked` reasons

#### Scenario: Cross-change health fold uses stored events only
- **WHEN** `FactoryHealth` folds two identical event streams from fresh processes after different rejected or read CLI calls
- **THEN** both folds return identical stream-derived metrics without inventing unpersisted rejection counts

### Requirement: Versioned wire event types and upcasting
The ledger SHALL encode and decode all events with externally tagged JSON using constructor names without synthetic discriminator fields and versioned wire `EventType` names (such as `factory.evidence.recorded.v1`). The ledger SHALL route older wire `EventType` versions through an upcaster pipeline and SHALL reject unsupported newer versions with `UnknownEventType` without mutating stored bytes.

#### Scenario: Event codec round-trip
- **WHEN** any valid ledger event is encoded and decoded through the event codec
- **THEN** the decoded event equals the original event

#### Scenario: Old version upcasts and unknown future version fails cleanly
- **WHEN** a reader decodes a `v1` payload registered in the upcaster pipeline and then encounters an unsupported `v99` wire event type
- **THEN** the `v1` payload upgrades to the current domain event, the `v99` payload raises `UnknownEventType`, and stored bytes remain unchanged
