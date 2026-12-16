# app/feature-flags Specification

## Purpose

Store and evaluate out-of-band runtime feature flags in `flags/ledger` on `__mission-control__` outside `main`, enabling fast releases with progressive capability enablement backed by read-verified attestations, immediate kill-switch disablement, and fail-closed offline fallback.

## Requirements

### Requirement: Typed out-of-band feature flag model
The feature flag service SHALL parse each flag key as lowercase ASCII (`[a-z][a-z0-9.-]*`, 1 to 64 characters, no consecutive dots or leading/trailing separators) and SHALL represent flag rules as a discriminated union (`Disabled`, `EnabledForAll`, or `Scoped` by channels, optional platforms, optional minimum version, and `require_verified_release`).

#### Scenario: Invalid flag key is rejected at parse boundary
- **WHEN** a caller supplies `Desktop..Update` or `../evil` as a flag key
- **THEN** parsing fails with a typed invalid-flag-key error before any evaluation or storage I/O

#### Scenario: Scoped flag rule serializes with constructor-wrapper JSON
- **WHEN** a scoped flag rule is encoded and decoded across `wasm`, `wasm-gc`, `js`, and `native`
- **THEN** all four targets produce identical canonical JSON and round-trip to the exact original rule

### Requirement: Read-verified progressive enablement evaluation
WHEN evaluating a flag in `flags/ledger`, the feature flag service SHALL verify on read that each decision-bearing `FlagRuleUpdated` event affecting `Production` or enabling a gated flag references a valid verified attestation in `attest/<YYYY>`, and for `require_verified_release = true` SHALL require read-verified `Passed` verification for `(version, platform)` or a verified signed `flag:<key>` attestation.

#### Scenario: Forged unsigned flag or verification event never enables a flag
- **WHEN** a rogue writer pushes `FlagRuleUpdated(EnabledForAll)` to `flags/ledger` or unsigned `Passed` to `release/ledger` directly via Git without a valid signed or CI-verified attestation
- **THEN** the evaluator ignores the forged event on read and keeps the flag `Disabled`

#### Scenario: Verified post-release smoke enables flag automatically
- **WHEN** `desktop.auto-update` is scoped to `Stable` with `require_verified_release = true` under a signed rule and `release/ledger` has a read-verified `Passed` record for `(0.19.0, darwin-arm64)`
- **THEN** evaluating `desktop.auto-update` for `(Stable, darwin-arm64, 0.19.0)` returns `Enabled`

### Requirement: Kill-switch and Production flag authorization
The feature flag service SHALL require a verified signed owner `Attestation` (`flag:<key>`) or verified CI completion to enable a flag rule affecting a `Production` channel. WHEN an authorized owner publishes a signed `Disabled` kill-switch event in `flags/ledger`, the feature flag service SHALL disable the flag immediately on the next read without rebuilding binaries.

#### Scenario: Unsigned attempt to enable a Production flag is refused
- **WHEN** an unverified writer proposes enabling `desktop.auto-update` on `Stable` without a verified `flag:desktop.auto-update` attestation
- **THEN** the service rejects the change with `UnauthorizedFlagChange`

#### Scenario: Kill-switch disables a capability out of band
- **WHEN** an owner publishes a signed `Disabled(reason: "MSI path regression")` event for `desktop.auto-update` to `flags/ledger`
- **THEN** clients reading the updated snapshot evaluate `desktop.auto-update` as `Disabled` without a new release

### Requirement: Fail-closed offline fallback and override precedence
IF the `__mission-control__` branch is unreachable, absent, corrupted, or fails history verification (`HistoryReplaced`), THEN the feature flag service SHALL fall back to compiled-in safe defaults (`Disabled` for gated capabilities). The feature flag service SHALL apply local overrides in `mission-control.local.toml` only when the resolved effective channel is `NonProduction` or when explicitly permitted by CLI flag.

#### Scenario: Corrupted or missing state store falls back safely
- **WHEN** a client evaluates a gated flag while offline with no cached `__mission-control__` snapshot or after a `HistoryReplaced` error
- **THEN** evaluation returns the compiled-in `Disabled` default with freshness status reporting the fallback reason

#### Scenario: Local override ignored on Production channel by default
- **WHEN** `mission-control.local.toml` enables `desktop.auto-update` and the binary's resolved effective channel is `Stable` without explicit override opt-in
- **THEN** evaluation ignores the local override and follows verified `flags/ledger` state or the compiled-in default
