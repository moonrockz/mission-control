# Spec Delta

## ADDED Requirements

### Requirement: Verification ledger finding exceptions and deterministic replay
The ledger SHALL record finding exceptions via additive `ExceptionRecorded` and `ExceptionInvalidated` events, rejecting self-approval and non-increasing expiry timestamps. WHEN replaying readiness at `now_ms`, the ledger SHALL preserve all exception history and SHALL treat an exception as `Active` only while unrevoked, matching the current digest, and before `expires_at_ms`.

#### Scenario: Active exception waives finding until expiry and blocks after expiry on replay
- **WHEN** an open blocker finding receives an independently approved exception with `recorded_at_ms = 1000` and `expires_at_ms = 5000` on digest `d1`
- **THEN** replaying readiness at `now_ms = 4000` with digest `d1` treats the exception as `Active`, and replaying the exact same ledger at `now_ms = 5000` reports the exception as `Expired`, preserves it in history, and blocks landing

#### Scenario: Self-approved exception is rejected
- **WHEN** an author submits `RecordException` with `authorized_by = "ada"` and `author_actor = Some("ada")`
- **THEN** the decider rejects the command with `ExceptionRequiresIndependentApprover` and appends no event

#### Scenario: Scope digest change invalidates an active exception
- **WHEN** an exception is recorded against `input_digest = d1` and current inputs move to `d2`
- **THEN** replay marks the exception `InvalidatedByScopeChange`, retains the historical record in `ResumeBrief` and `PrSummary`, and restores the open blocker finding in readiness evaluation
