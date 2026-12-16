# Spec Delta

## MODIFIED Requirements

### Requirement: Configurable storage modes with portable path containment
The tools CLI SHALL store each change in its own `SingleLog` JSONL file at `changes/<change-id>/events.jsonl` with canonical containment inside `<store-root>/changes/` for `branch`, `local`, and `in-tree` modes, and SHALL support four storage modes: `branch` (default, legacy `factory-ledger`), `journal` (`factory/` streams on `__mission-control__` via `eventing-git`), `local`, and `in-tree`.

#### Scenario: Local mode for offline or fork use
- **WHEN** a contributor selects `--storage local --store-path .dev/factory`
- **THEN** the tools CLI reads and writes `.dev/factory/changes/<change-id>/events.jsonl` without creating or pushing a Git branch

#### Scenario: Symlink escape rejected
- **WHEN** a change directory entry inside `<store-root>/changes/` is a symbolic link pointing outside the store root
- **THEN** the tools CLI rejects the operation with a containment error and reads or writes nothing outside the store

#### Scenario: Journal mode writes to consolidated state branch
- **WHEN** a contributor selects `--storage journal` on a native host with default branch `__mission-control__`
- **THEN** the tools CLI reads and writes quarterly `factory/<YYYY>-q<1..4>` streams via `eventing-git` without creating a `factory-ledger` worktree

## ADDED Requirements

### Requirement: Verified migration from legacy factory-ledger to consolidated state store
WHEN a user runs `mission-control-tools factory migrate --from-branch factory-ledger --to-branch __mission-control__`, the tools CLI SHALL read every change stream from `factory-ledger`, SHALL assign deterministic event IDs into quarterly `factory/<YYYY>-q<1..4>` streams on `__mission-control__`, SHALL verify identical `ResumeBrief`, `PrSummary`, and `FactoryHealth` projections before reporting success, and SHALL leave `factory-ledger` unmodified.

#### Scenario: Idempotent verified migration preserves legacy branch
- **WHEN** a repository with three tracked changes on `factory-ledger` runs `mission-control-tools factory migrate` twice
- **THEN** the first run migrates all events to `factory/` on `__mission-control__` with verified projection equivalence, the second run is an idempotent no-op, and `factory-ledger` retains its original commits

#### Scenario: Non-native target refuses journal storage cleanly
- **WHEN** a `wasm` build of `mission-control-tools` runs with `--storage journal`
- **THEN** the tools CLI prints a typed `AdapterUnavailable` diagnostic and exits with `1` without mutating any store
