# Spec Delta

## MODIFIED Requirements

### Requirement: Owner attestation trust boundary
The ledger SHALL require a parsed non-empty `OwnerIdentity` and reason for `AdditionalReviewAuthorized`, `WaivedByOwner`, and `ExceptionRecorded`, and SHALL surface those records visibly in `ResumeBrief` and `PrSummary` as auditable trusted-writer attestations rather than cryptographic signatures.

#### Scenario: Waiver without valid owner identity is rejected
- **WHEN** a caller submits `WaivedByOwner`, `AdditionalReviewAuthorized`, or `ExceptionRecorded` with an empty owner identity
- **THEN** parsing or transition fails with a typed error

### Requirement: Landing readiness evaluation
WHEN a caller evaluates landing readiness against `RequiredCheckSet`, `CurrentInputs`, and `now_ms`, the ledger SHALL report `Blocked` listing every active reason whenever any `Blocker` finding is open without an `Active` exception, any closed finding's closing evidence is `Stale` or failed, any `Blocker` or escalated situation is active, or any required check is not `Fresh`.

#### Scenario: Missing required check blocks landing
- **WHEN** a change declares required check `test:wasm` and no evidence has been recorded for `test:wasm`
- **THEN** landing readiness reports `Blocked` including `MissingCheck(test:wasm)`

#### Scenario: Ready when blockers are closed and required checks are fresh
- **WHEN** all findings and situations are closed (or covered by an `Active` exception), all closing evidence is fresh, and every required check is `Passed` and `Fresh`
- **THEN** landing readiness reports `Ready`

## ADDED Requirements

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
