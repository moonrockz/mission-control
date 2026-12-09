# tools/factory-commands Specification

## Purpose

Expose the situation and verification ledger through the portable `mission-control-tools factory` command group so Mission Control and consumer repositories can record facts, resolve current input digests independently, query compact resume briefs, and safely sync a dedicated `factory-ledger` branch across platforms without modifying working branch commits or CI runs.

## Requirements

### Requirement: Factory command group and exit codes
The tools CLI SHALL provide a `factory` command group alongside `openspec` and `version`. WHEN arguments name an unknown subcommand, unknown option, or malformed domain identifier, the tools CLI SHALL print usage or parse diagnostics to standard error and exit with `2` before performing storage I/O. WHEN a domain rule rejects a command or storage fails, the tools CLI SHALL report the typed reason and exit with `1`.

#### Scenario: Unknown factory subcommand
- **WHEN** a user runs `mission-control-tools factory unknown`
- **THEN** the tools CLI prints usage to standard error and exits with `2` without touching the ledger store

#### Scenario: Domain rejection returns exit code 1
- **WHEN** a user runs `mission-control-tools factory close-finding` with evidence that does not address the finding
- **THEN** the tools CLI prints `EvidenceDoesNotAddressFinding` and exits with `1`

### Requirement: Ledger write commands and atomic loop escalation
The tools CLI SHALL provide write subcommands under `factory` to open and close changes, record reviews and scope-bound owner authorizations, close findings, record evidence, check pre-flight attempt admissibility, and open, attempt, escalate, and resolve situations. WHEN `record-attempt` reaches the configured failure threshold on an unchanged input digest, the tools CLI SHALL persist both `AttemptRecorded` and `SituationEscalated` in one atomic batch.

#### Scenario: Record a review and finding
- **WHEN** an author runs `mission-control-tools factory record-review` for an open change and review scope
- **THEN** the tools CLI appends `ReviewRecorded` to that change's stream and exits with `0`

#### Scenario: Second identical failed attempt persists atomically
- **WHEN** an author runs `mission-control-tools factory record-attempt` and records the second consecutive failure on the same input digest
- **THEN** the tools CLI persists both `AttemptRecorded` and `SituationEscalated` in one batch so an immediate process restart still blocks a third attempt on that digest

### Requirement: Independent input-digest resolution and read views
The tools CLI SHALL provide `factory brief <change>`, `factory summary <change>`, and `factory health` subcommands in text and `--json` formats. WHEN evaluating `brief`, `close-finding`, or `resolve-situation`, the tools CLI SHALL resolve `CurrentInputs` independently from the repository Git tree, index, and pinned toolchain/configuration files (with optional explicit per-check `--input-digest` overrides) and SHALL evaluate all required checks declared for the change.

#### Scenario: Config edit invalidates check digest automatically
- **WHEN** evidence passed on digest `d1`, the author edits a tracked source or toolchain configuration file, and runs `mission-control-tools factory brief add-widget`
- **THEN** the tools CLI computes the updated current digest `d2` independently and reports the check as `Stale`

#### Scenario: Missing required check blocks brief readiness
- **WHEN** a change declares required check `test:wasm` with no recorded evidence and an agent runs `mission-control-tools factory brief add-widget --json`
- **THEN** standard output is one valid JSON object reporting `Missing` for `test:wasm` and `Blocked` landing readiness

### Requirement: Configurable storage modes with portable path containment
The tools CLI SHALL store each change in its own `SingleLog` JSONL file at `changes/<change-id>/events.jsonl` under the resolved store root, SHALL verify canonical containment inside `<store-root>/changes/` (rejecting symbolic links or paths that escape the store root), and SHALL support three storage modes: `branch` (default), `local`, and `in-tree`.

#### Scenario: Local mode for offline or fork use
- **WHEN** a contributor selects `--storage local --store-path .dev/factory`
- **THEN** the tools CLI reads and writes `.dev/factory/changes/<change-id>/events.jsonl` without creating or pushing a Git branch

#### Scenario: Symlink escape rejected
- **WHEN** a change directory entry inside `<store-root>/changes/` is a symbolic link pointing outside the store root
- **THEN** the tools CLI rejects the operation with a containment error and reads or writes nothing outside the store

### Requirement: Dedicated orphan branch anchored off git-common-dir
WHEN storage mode is `branch`, the tools CLI SHALL resolve the absolute `git-common-dir`, SHALL check out the dedicated orphan branch (default `factory-ledger`) once per clone under `git-common-dir`, and SHALL NOT modify any working branch HEAD or working tree.

#### Scenario: Parallel worktrees share local ledger state
- **WHEN** an agent in worktree A records a review in `branch` mode and an agent in worktree B runs `factory brief`
- **THEN** worktree B sees the review immediately and both working branch HEADs and statuses remain unchanged

### Requirement: Isolated hooks and Git environment for ledger commands
WHEN the tools CLI invokes Git for the dedicated ledger branch, the tools CLI SHALL configure an empty portable `core.hooksPath` directory so repository product hooks never execute in the orphan checkout, and SHALL strip repository-local `GIT_*` environment variables before invoking Git.

#### Scenario: Product hooks do not run in the orphan ledger checkout
- **WHEN** repository `lefthook` hooks are installed and an author commits a ledger update in `branch` mode
- **THEN** no repository hook executes inside the ledger checkout

#### Scenario: Ledger commands invoked inside a Git hook environment
- **WHEN** a `factory` command runs while `GIT_DIR` and `GIT_INDEX_FILE` point to a hook context
- **THEN** the tools CLI strips repository-local `GIT_*` variables and acts only on the dedicated ledger checkout

### Requirement: Locked 4-phase sync with bootstrap handling
WHEN a user runs `mission-control-tools factory sync`, the tools CLI SHALL coordinate local writers and sync through one shared worktree lock using a 4-phase protocol (commit local appends under lock, fetch remote without lock, merge under lock, push explicit commit SHA). The tools CLI SHALL support first publication when the remote ref is missing, adoption of an existing remote branch, and reconciliation of unrelated offline roots.

#### Scenario: First publication and fresh clone adoption
- **WHEN** clone A initializes `factory-ledger` before the remote ref exists and runs `factory sync`, and clone B later initializes and runs `factory sync`
- **THEN** clone A publishes `origin/factory-ledger` and clone B adopts the remote history cleanly without creating an unrelated root

#### Scenario: Concurrent sibling write during sync is preserved
- **WHEN** worktree B appends a new event while worktree A is syncing or hits a rejected push
- **THEN** every accepted local event remains readable exactly once after sync or retry completes

### Requirement: Domain-validated same-change merge
WHEN `factory sync` reconciles two offline histories that both modified the same change file, the tools CLI SHALL auto-merge ONLY if replaying the combined events through the domain decider succeeds without violation and SHALL assign valid monotonic stream versions through the adapter. IF replay violates a domain invariant, THEN the tools CLI SHALL abort the merge cleanly and preserve both local and remote streams for recovery.

#### Scenario: Competing offline closes preserve conflict safely
- **WHEN** clone A closes `add-widget` as `Merged` and clone B independently closes `add-widget` as `Abandoned` from the same open prefix and runs `factory sync`
- **THEN** `factory sync` rejects automatic merge with a typed conflict error, leaves no invalid history on the branch, and preserves both local and remote records for recovery

### Requirement: Repository mise tasks, cross-platform smoke checks, and factory guide entry
The repository configuration SHALL expose thin `factory:*` mise tasks in `.config/mise/config.toml` that invoke `apps/tools` from source. The tools release workflow SHALL smoke-check real-binary `mission-control-tools factory` write, reopen, and sync behavior on Linux, macOS, and Windows alongside `version` and `openspec check`, and the software factory guide `SOFTWARE_FACTORY.md` SHALL list the situation ledger in its table of factory parts with its source of truth.

#### Scenario: Local repository task runs tools from source
- **WHEN** a contributor runs the Mission Control mise task for `factory brief`
- **THEN** mise invokes `apps/tools` from source with the configured arguments

#### Scenario: Cross-platform binary smoke check
- **WHEN** the tools release workflow builds native binaries for Linux, macOS, and Windows
- **THEN** each platform runner verifies a real-binary `mission-control-tools factory` write, brief, and sync round-trip in a temporary repository
