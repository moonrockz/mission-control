# app/state-store Specification

## Purpose

Consolidate Mission Control's out-of-band state onto one `moonrockz/eventing-git`-backed orphan branch (`__mission-control__`) organized into disjoint stream namespaces (`wf/`, `attest/`, `flags/`, `release/`, and `factory/`) with a reserved governance capacity quota, local-first private storage, and fail-closed integrity checks.

## Requirements

### Requirement: Consolidated orphan branch name rules
The state store SHALL default its opt-in orphan branch to `__mission-control__` and SHALL accept portable branch names of 1 to 128 ASCII letters, digits, hyphens, and underscores that start with an ASCII letter or underscore. The state store SHALL reject leading hyphens, non-ASCII characters, and reserved branches (`main`, `master`, `head`, `develop`, `trunk`, `factory-ledger`) case-insensitively.

#### Scenario: Default consolidated branch is accepted
- **WHEN** a repository enables `[state_store]` without overriding `branch`
- **THEN** the state store resolves the branch name `__mission-control__` and passes validation

#### Scenario: Leading hyphen and reserved branch names are rejected
- **WHEN** a caller supplies `-evil`, `MAIN`, or `factory-ledger` as the state store branch name
- **THEN** parsing fails with a typed invalid-branch error before any Git operation runs

### Requirement: Disjoint stream namespaces
The state store SHALL isolate each subsystem into a disjoint stream namespace on `__mission-control__`: `wf/` for workflow ledger streams, `attest/<YYYY>` for yearly attestation shards, `flags/ledger` for feature flags, `release/ledger` for release channel state, and `factory/<YYYY>-q<1..4>` for quarterly factory ledger shards.

#### Scenario: Concurrent writers to distinct namespaces do not collide
- **WHEN** a CI job appends to `release/ledger` while an owner publishes to `attest/2026` on `__mission-control__`
- **THEN** both writes reconcile cleanly via retry without stream conflict or merge commits

#### Scenario: Cross-namespace stream write is rejected
- **WHEN** the feature flag publisher attempts to write to a stream outside `flags/`
- **THEN** the state store rejects the batch with a typed namespace violation error and writes nothing

### Requirement: Reserved governance capacity quota and fail-closed limits
The state store SHALL reserve at least 64 files and 4 MiB of the `eventing-git` budget (`1024` files, `8 MiB` per blob, `32 MiB` total) exclusively for `attest/`, `flags/`, and `release/`, capping `wf/` and `factory/` combined at 960 files and 28 MiB. The state store SHALL emit a capacity warning at 75 percent usage and SHALL fail closed before exceeding any quota or limit.

#### Scenario: Full non-governance namespaces cannot block kill switch or revocation
- **WHEN** `wf/` and `factory/` reach the 960-file or 28 MiB cap
- **THEN** further `wf/` or `factory/` writes fail with `NamespaceQuotaExceeded`, while a `flags/ledger` kill switch and an `attest/` revocation still publish cleanly

#### Scenario: Capacity warning emitted above threshold
- **WHEN** the `__mission-control__` tree reaches 75 percent of file or byte limits
- **THEN** status inspection reports a capacity warning naming the current usage, limit, and epoch rollover guidance

### Requirement: Local-first storage and explicit publication
The state store SHALL persist local state outside Git repositories by default and SHALL require an explicit read-only preview followed by a SHA-256 `selection_digest` confirmation before pushing to `__mission-control__`. The state store SHALL NOT write Git refs or trigger implicit pushes during read operations.

#### Scenario: Local writes stay outside Git until confirmed
- **WHEN** a user records an attestation or feature flag change with `[state_store]` disabled or before running `publish confirm`
- **THEN** the record exists only in private outside-Git storage and no Git ref is created or updated

#### Scenario: Digest mismatch refuses publication
- **WHEN** local state or the remote branch tip changes between `publish preview` and `publish confirm`
- **THEN** confirmation fails with `SelectionDigestMismatch` and writes nothing to Git

### Requirement: Configuration precedence and conflict refusal
IF `[state_store]` is enabled and `[workflow_ledger].branch` is explicitly configured to a branch different from `[state_store]`'s effective branch (explicit or default `__mission-control__`), THEN the configuration loader SHALL fail closed with `ConflictingJournalBranchConfig`.

#### Scenario: Default state store branch conflicts with explicit workflow-ledger branch
- **WHEN** `mission-control.toml` sets `[state_store] enabled = true` (no explicit branch) and `[workflow_ledger] branch = "workflow-ledger"`
- **THEN** configuration validation fails closed with `ConflictingJournalBranchConfig` and performs zero silent redirects

### Requirement: History integrity and target availability
IF the remote `__mission-control__` branch history is rewritten non-fast-forward or contains non-canonical objects, THEN the state store SHALL fail closed with `HistoryReplaced` or `InvalidObject` without overwriting shared history. WHERE a target runtime lacks native Git journal support, the state store SHALL return `AdapterUnavailable` with zero fallback writes.

#### Scenario: External force-push triggers fail-closed refusal
- **WHEN** an external actor replaces the remote `__mission-control__` ref with an unrelated commit
- **THEN** sync fails with `HistoryReplaced` and preserves the local pending queue for recovery

#### Scenario: Non-native target refuses Git publication cleanly
- **WHEN** a `wasm` runtime invokes publication to `__mission-control__`
- **THEN** the adapter returns `AdapterUnavailable` without mutating any local or remote store
