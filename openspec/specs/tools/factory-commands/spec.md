# tools/factory-commands Specification

## Purpose

Expose the situation and verification ledger through the portable `mission-control-tools factory` command group so Mission Control and consumer repositories can record facts, resolve current input digests independently, query compact resume briefs, and safely sync a dedicated `factory-ledger` branch across platforms without modifying working branch commits or CI runs.

## Requirements

### Requirement: Factory command group and exit codes
The tools CLI SHALL provide a `factory` command group alongside `openspec` and `version`. WHEN arguments name an unknown subcommand, unknown option, or malformed domain identifier, the tools CLI SHALL print usage or parse diagnostics to standard error and exit with `2` before performing storage I/O. WHEN a domain rule rejects a command, storage fails, or `factory converge` finds an exceeded budget or a Git error, the tools CLI SHALL report the typed reason and exit with `1`.

#### Scenario: Unknown factory subcommand
- **WHEN** a user runs `mission-control-tools factory unknown`
- **THEN** the tools CLI prints usage to standard error and exits with `2` without touching the ledger store

#### Scenario: Domain rejection returns exit code 1
- **WHEN** a user runs `mission-control-tools factory close-finding` with evidence that does not address the finding
- **THEN** the tools CLI prints `EvidenceDoesNotAddressFinding` and exits with `1`

#### Scenario: Exceeded budget returns exit code 1
- **WHEN** a user runs `mission-control-tools factory converge` on a branch whose requirement lines after the last delivery commit are more than the line budget
- **THEN** the tools CLI prints the report, names the line budget, and exits with `1`

#### Scenario: Missing subcommand names both kinds
- **WHEN** a user runs `mission-control-tools factory`
- **THEN** the message names the bundle verbs `install` and `check`, `converge`, and each ledger subcommand, and the command exits with `2`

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

### Requirement: Delivery convergence subcommand
The tools CLI SHALL provide `factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]`. WHEN a user runs `factory converge`, the tools CLI SHALL read only the Git repository of the current folder, and SHALL not read, create or change the ledger store, the `factory-ledger` branch or the owner policy of the repository. The subcommand SHALL accept no storage option (`--repo`, `--storage`, `--branch`, `--store-path`).

#### Scenario: Repository without a ledger
- **WHEN** a user runs `mission-control-tools factory converge` in a repository that has no `factory-ledger` branch and no `.dev/factory` folder
- **THEN** the tools CLI prints the report, and the repository still has no `factory-ledger` branch, no `.dev/factory` folder and no change to its files

#### Scenario: Ledger settings of the repository that are not valid
- **WHEN** a user runs `mission-control-tools factory converge` in a repository whose `.config` is a symbolic link, or whose `.config/factory-owners.json` is not valid
- **THEN** the tools CLI prints the report and exits with `0`

#### Scenario: Storage option
- **WHEN** a user runs `mission-control-tools factory converge --storage local`
- **THEN** the tools CLI prints usage to standard error and exits with `2`

### Requirement: Usage of the delivery convergence subcommand
The usage of the tools CLI SHALL list `factory converge` with its four options. WHEN a user runs `mission-control-tools factory help`, the tools CLI SHALL print that usage. IF `factory` has no subcommand, THEN the usage error SHALL name `converge` among the factory commands.

#### Scenario: Help lists the subcommand
- **WHEN** a user runs `mission-control-tools factory help`
- **THEN** the tools CLI prints its usage, which lists `factory converge` with its four options, and exits with `0`

#### Scenario: Factory group without a subcommand
- **WHEN** a user runs `mission-control-tools factory`
- **THEN** the tools CLI prints a usage error that names `converge` among the factory commands, and exits with `2`

#### Scenario: Unknown option of the subcommand
- **WHEN** a user runs `mission-control-tools factory converge --head topic`
- **THEN** the tools CLI prints the unknown option `--head` and its usage, which lists `factory converge`, to standard error, and exits with `2`

### Requirement: Real-binary smoke check of factory converge
WHEN the tools release workflow smoke-checks a native binary, the smoke check SHALL run `mission-control-tools factory converge` in a temporary repository with isolated Git settings, with `GIT_ATTR_NOSYSTEM=1`, and with one `PATH` key whose only folder has `git` and no `moon` or `moonx` program, and SHALL check the text report, the JSON report and the exit codes 0 and 1. The smoke check SHALL not use `mise`.

#### Scenario: Converge smoke round-trip
- **WHEN** the smoke check makes a branch with one commit that adds 3 requirement lines, and runs the binary with `--base main` and then with `--base main --max-lines 2 --json`
- **THEN** the first run exits with `0` and reports 3 requirement lines, and the second run exits with `1` and prints one JSON line with `"exceeded":[{"LineBudget":{"lines":3,"budget":2}}]`

#### Scenario: MoonBit on the path of the smoke check
- **WHEN** the `PATH` that the smoke check makes for the binary has a folder with a `moon` or `moonx` program
- **THEN** the smoke check fails before it runs the binary

### Requirement: Bundle verbs apart from ledger subcommands
The tools CLI SHALL treat `install` and `check` after `factory` as bundle verbs that take no change identifier, open no ledger store, and refuse the ledger options `--storage`, `--branch` and `--store-path` with exit code 2, and the help text SHALL list the bundle verbs and the ledger subcommands in two separate sections.

#### Scenario: Ledger option on a bundle verb
- **WHEN** a user runs `mission-control-tools factory check --storage local`
- **THEN** the command prints `unknown option '--storage'` and the usage to standard error and exits with `2`

#### Scenario: Change named like a bundle verb
- **WHEN** a user runs `mission-control-tools factory open install --base-branch main`
- **THEN** the command opens the ledger of the change `install`, because a change identifier comes after the subcommand

#### Scenario: Help sections
- **WHEN** a user runs `mission-control-tools factory help`
- **THEN** the output has a section for the factory bundle with `install` and `check` and a section for the factory ledger with the ledger subcommands

### Requirement: Verified migration from legacy factory-ledger to consolidated state store
WHEN a user runs `mission-control-tools factory migrate --from-branch factory-ledger --to-branch __mission-control__`, the tools CLI SHALL read every change stream from `factory-ledger`, SHALL assign deterministic event IDs into quarterly `factory/<YYYY>-q<1..4>` streams on `__mission-control__`, SHALL verify identical `ResumeBrief`, `PrSummary`, and `FactoryHealth` projections before reporting success, and SHALL leave `factory-ledger` unmodified.

#### Scenario: Idempotent verified migration preserves legacy branch
- **WHEN** a repository with three tracked changes on `factory-ledger` runs `mission-control-tools factory migrate` twice
- **THEN** the first run migrates all events to `factory/` on `__mission-control__` with verified projection equivalence, the second run is an idempotent no-op, and `factory-ledger` retains its original commits

#### Scenario: Non-native target refuses journal storage cleanly
- **WHEN** a `wasm` build of `mission-control-tools` runs with `--storage journal`
- **THEN** the tools CLI prints a typed `AdapterUnavailable` diagnostic and exits with `1` without mutating any store
