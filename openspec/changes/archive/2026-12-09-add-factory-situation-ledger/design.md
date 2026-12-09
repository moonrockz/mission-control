# Design

## Context

See [proposal.md](proposal.md) for the problem and scope. This design builds on observed repository constraints verified against revision `f698f58`:

- Mission Control, `moonrockz/eventing` (`v0.1.0`), and `moonrockz/moon-lander` (`v0.20.0`) pin the same MoonBit toolchain (`1.0.0-rc1+3c0520448`).
- `moonrockz/eventing@0.1.0` builds on all four targets (`wasm`, `wasm-gc`, `js`, `native`) with zero external module dependencies. In `v0.1.0`, `Decider::decide` returns `Result[ReadOnlyArray[E], R]` (persisted in one atomic `EventStore::append` batch), `Reactor::react` takes only `E`, and `EventCodec::with_upcaster` forwards `(EventType, Payload)` without `SchemaVersion`.
- `moonrockz/eventing-sqlite@0.1.0` declares `+native+js` only and cannot run on `apps/tools`'s `wasm+native` targets. `moonrockz/eventing-jsonl` is not yet published on mooncakes.io; Stage 2 (Tasks 4–6) is gated on a pinned, published `eventing-jsonl` release.
- `tests/okf-openspec-acceptance` walks the entire `openspec/` tree and round-trips every file through OKF import/export, so runtime ledger files must not live under `openspec/`.
- `.github/workflows/ci.yml` push/PR triggers target `main` (alongside `merge_group` and `workflow_dispatch`), and `scripts/ci-scope.mbtx` treats files outside `openspec/changes/`, `openspec/specs/`, and `openspec/ears.yaml` as code.
- `git rev-parse --path-format=absolute --git-common-dir` returns one shared absolute `.git` directory across primary and sibling worktrees of a clone.
- `scripts/versions.mbtx` tests `set-tools` using a fixture copy of `apps/tools` and its workspace dependencies; adding `pkgs/factory` to `apps/tools` requires updating that fixture or deriving copied members from `apps/tools`'s dependency graph.

## Goals / Non-Goals

**Goals:**

- Separate pure domain rules (`pkgs/factory`, four targets, zero I/O) from Git, filesystem, and CLI orchestration (`apps/tools`, `wasm+native`).
- Close every domain invariant in [specs/tooling/situation-ledger/spec.md](specs/tooling/situation-ledger/spec.md) deterministically with `InMemoryEventStore`, Given-When-Then BDD scenarios, and QuickCheck laws before any storage adapter runs.
- Keep `Decider` and `View` directly wrappable by `moonrockz/moon-lander-eventing/actors` (`DeciderActor`, `ProjectionActor`) and importable by `apps/web` (`js`) in a future phase without rewriting domain code.
- Guarantee crash-safe atomic loop escalation, shared worktree locking across local writers and sync, Decider-validated offline merges, and zero mutations to product working branch `HEAD`s or hooks.

**Non-Goals:**

- Long-running actor hosts, background daemons, or SignalR UI streaming.
- Cryptographic owner authentication (owner overrides and waivers are explicit, auditable trusted-writer attestations during this trial).
- Replacing Git check stages (`checks/drafts/`, `checks/baseline/`), OpenSpec artifacts, or Beads issues.
- Rewriting existing `tasks.md` files in `openspec/changes/archive/`.
- Automatic event capture inside `scripts/check.mbtx` or GitHub Actions workflows during this initial trial.

## Decisions

Follow one concrete journey through the decisions below: an agent delivers `add-widget`, runs an adversarial review for scope `proposal-v1` that raises behavioral finding `F1` bound to `test:parser`, corrects the code (still in scope `proposal-v1`), records a passing regression addressing `F1`, hits a situation `S1` that fails twice on input digest `d3` (atomically escalating on the second failure), fixes `S1` on `d4`, and hands off to a fresh agent context to verify readiness and merge.

### LED-1. Pure four-target domain in `pkgs/factory`, CLI boundary in `apps/tools`

The pure domain lives in `pkgs/factory` (`moonrockz/mission-control-factory`, registered in `moon.work` and excluded from the mooncakes.io publish list until promoted) and depends only on `moonrockz/eventing@0.1.0`. The CLI command group lives in `apps/tools` (`mission-control-tools factory ...`), importing `pkgs/factory` and (once published) a pinned `moonrockz/eventing-jsonl`. Thin `factory:*` tasks in `.config/mise/config.toml` invoke `moon run -q apps/tools -- factory ...`.

When `apps/tools` imports `pkgs/factory`, `scripts/versions.mbtx`'s `set-tools` fixture is updated (deriving workspace members from `apps/tools`'s dependency graph or adding `pkgs/factory`) so `set-tools to a new version keeps the tools tests green` stays green.

See [Ledger module and storage flow](#ledger-module-and-storage-flow) for how pure domain code, CLI host code, and future actor/UI consumers connect.

#### Ledger module and storage flow

```mermaid
flowchart LR
  Core["pkgs/factory (4 targets, zero I/O)"]
  Tools["apps/tools (factory CLI, wasm+native)"]
  Jsonl["Pinned eventing-jsonl SingleLog"]
  Branch["Absolute git-common-dir checkout of factory-ledger"]
  Tests["tests/factory-laws and tests/factory-acceptance"]
  Phase2["Future: pkgs/server DeciderActor + apps/web UI"]

  Core --> Tools
  Core --> Tests
  Core -.-> Phase2
  Tools --> Jsonl
  Jsonl --> Branch
```

**Why:** `apps/tools` already ships pinned, attested binaries for consumer repositories such as `moon-lander`. Keeping `pkgs/factory` pure across all four targets allows Stage 1 implementation and testing on `moonrockz/eventing@0.1.0` immediately while Stage 2 waits cleanly for a pinned `moonrockz/eventing-jsonl` release.

**Alternatives considered:**
- *Standalone `.mbtx` script under `scripts/`*: fails cross-repo distribution and cannot be imported by `pkgs/server` or `apps/web`.
- *Inside `apps/cli` (`mission-control`)*: couples repository-maintainer tooling to the end-user product CLI.

### LED-2. Ten-event model, scope-bound reviews, concrete closure targets, and atomic loop escalation

Each change is one event stream (`StreamId` derived from canonical lowercase kebab-case `ChangeId`: `[a-z][a-z0-9-]*`, max 64 chars, no dots/separators/double hyphens/Windows reserved device names).

Events (10 variants, encoded with externally tagged JSON and versioned wire `EventType`s like `factory.evidence.recorded.v1`):
- Lifecycle: `ChangeOpened(base_branch, openspec_change?, required_checks)`, `ChangeClosed(Merged | Abandoned)` (`is_terminal = true`)
- Reviews and findings:
  - `ReviewRecorded(review_id, kind, scope_id: ReviewScopeId, revision, reviewer, findings)` — each finding carries `finding_id`, `severity: Blocker | Normal`, `closure_condition`, `required_evidence: Structural | Behavioral(require_reproduction?) | Proof(obligation)`, and optional `expected_check: CheckName?`.
  - `AdditionalReviewAuthorized(kind, scope_id: ReviewScopeId, authorized_by: OwnerIdentity, reason)` — bound to `(kind, scope_id)` and consumed once per extra review round.
  - `FindingClosed(finding_id, evidence_id, note)` — requires `evidence_id` to have `outcome == Passed`, include `finding_id` in `addresses_findings`, match `expected_check` when declared, satisfy `required_evidence` (including exact `Discharged(obligation)` for proofs), and match `CurrentInputs` for its check.
- Evidence: `EvidenceRecorded(evidence_id, check_name, kind, revision, input_digest, target_env, command_or_location, addresses_findings, outcome)`
- Situations: `SituationOpened`, `AttemptRecorded`, `SituationEscalated`, `SituationResolved`

**Trust boundary for overrides and waivers:** During this local/CLI trial, `AdditionalReviewAuthorized` and `WaivedByOwner` validate a non-empty `OwnerIdentity` against optional repo owner config and surface the attestation visibly in `ResumeBrief` and `PrSummary`. They are auditable trusted-writer attestations, not cryptographic signatures.

**Computed content-addressed freshness and required checks:** The ledger never appends `EvidenceInvalidated` events. Evaluating a change against `RequiredCheckSet` and `CurrentInputs` inspects the **latest** `EvidenceRecorded` per check and classifies each required check as `Missing`, `Failed`, `Unresolved`, `UnknownInputs`, `Stale`, or `Fresh`. A later `Failed` result on `d1` supersedes an earlier `Passed` result on `d1`; reverting inputs `d1 -> d2 -> d1` with no intervening failure restores `Fresh` by content-addressed digest equality. Landing readiness also checks every closed finding's `closing_evidence_id` and blocks with `StaleClosureEvidence` if that closing evidence became `Stale` or was superseded by a failure.

**Atomic loop-breaker in `Decider` + stateless `Reactor`:** Because `moonrockz/eventing@0.1.0`'s `Reactor::react` takes only `E` and two separate appends would leave a crash window, `Decider::decide(RecordAttempt(...), state)` inspects the folded consecutive failure count for `(situation_id, input_digest)`. When a `Failed` attempt reaches `LoopThreshold` (default `2`), `Decider::decide` returns **`[AttemptRecorded(...), SituationEscalated(NonConvergingLoop(...))]` in one atomic `ExpectedVersion` batch**. A pure pre-flight function `can_attempt(state, situation_id, input_digest)` lets callers check before running a retry. A stateless `@eventing.Reactor[FactoryEvent, FactoryReaction]` maps `SituationEscalated` events to downstream advisory reactions (for example, `PauseAndNotifyOwner`).

See [Situation and loop-breaker lifecycle](#situation-and-loop-breaker-lifecycle) for the state transitions.

#### Situation and loop-breaker lifecycle

```mermaid
stateDiagram-v2
  [*] --> Open: SituationOpened
  Open --> Open: AttemptRecorded (Failed < N or Progress)
  Open --> Escalated: Atomic batch [AttemptRecorded, SituationEscalated] at N failures on d
  Open --> Escalated: SituationEscalated (OwnerDecisionNeeded or ExternalBlocked)
  Escalated --> Escalated: RecordAttempt on same d (Rejected; can_attempt = Blocked)
  Escalated --> Open: AttemptRecorded on new digest d2
  Open --> Resolved: SituationResolved (Fresh evidence or WaivedByOwner for Blocker)
  Escalated --> Resolved: SituationResolved (Fresh evidence or WaivedByOwner)
  Resolved --> [*]
```

**Why:** Emitting the threshold failure and escalation in one `Decider` batch eliminates the crash window completely and fits `moonrockz/eventing@0.1.0`'s exact APIs (`Decider::decide` returning `ReadOnlyArray[E]` and `Reactor::react` taking `E`). Separating `ReviewScopeId` from `Revision` ensures a routine correction cannot bypass the one-review limit. Binding findings to `addresses_findings` + `expected_check` / `obligation` prevents unrelated passes from closing a defect.

### LED-3. Per-change `SingleLog` storage defaulting to dedicated orphan branch `factory-ledger`

Every storage mode uses the same `eventing-jsonl` `SingleLog` layout per change:

```text
<store-root>/
  changes/
    <change-id>/
      events.jsonl      # append-only externally tagged JSONL events
      .lock             # ephemeral OS lock file (gitignored)
```

Canonical containment checks reject any symbolic link or resolved path escaping `<store-root>/changes/`. Because `ChangeId` is strictly lowercase kebab-case without dots or reserved Windows names, `<change-id>` maps 1-to-1 to a portable directory name on Linux, macOS, and Windows.

Three storage modes select `<store-root>`:
1. **`branch` (default):** Dedicated orphan branch (`factory-ledger`, configurable) checked out once per clone at `<abs-git-common-dir>/factory-ledger` (resolved via `git rev-parse --path-format=absolute --git-common-dir`). Ledger Git commands pass `-c core.hooksPath=<abs-git-common-dir>/factory-ledger-hooks` (an empty directory, portable across macOS, Linux, and Windows) so repository `lefthook` hooks never run in the orphan checkout.
2. **`local`:** Plain directory (such as `.dev/factory`) with no Git branch operations, for forks, offline trials, and tests.
3. **`in-tree`:** Tracked directory (such as `.factory`) for consumer repositories that prefer committing ledger files on `main`.

**Independent current-input resolution in `apps/tools`:** For `brief`, `close-finding`, and `resolve-situation`, `apps/tools` computes `CurrentInputs` independently from the repository's Git tree/index digest plus pinned toolchain/configuration files (such as `.config/mise/config.toml`, `moon.work`, and `moon.mod` files), with optional per-check `--input-digest check=digest` overrides.

### LED-4. Shared worktree lock, 4-phase sync, bootstrap, and Decider-validated merge

All Git commands for `branch` mode strip repository-local `GIT_*` environment variables (using `git rev-parse --local-env-vars` with case-insensitive matching on Windows, matching `scripts/test.mbtx`) and pass `-C <ledger-worktree>`.

**Shared transaction boundary:** Both local writes and `factory sync` coordinate through one exclusive worktree lock (`<abs-git-common-dir>/factory-ledger.lock`) using a 4-phase sync protocol that never holds the lock across network I/O and never loses concurrent local appends:
1. **Phase A (under exclusive lock):** Snapshot/commit any uncommitted local appends on `factory-ledger`; record `local_head`.
2. **Phase B (no lock, network):** Run `git fetch origin factory-ledger` into a temporary remote-tracking ref. If the remote ref does not exist yet (first publication), record `RemoteMissing`.
3. **Phase C (under exclusive lock):** Commit any newly arrived local appends since Phase A, then reconcile `local_head` with `remote_head`:
   - If `RemoteMissing`: nothing to merge; `push_sha = local_head`.
   - If fast-forward or disjoint change files: merge/rebase cleanly and record `push_sha`.
   - If unrelated orphan roots: merge with `--allow-unrelated-histories` only after validating every shared change file through the domain merge rule below.
   - If both sides modified the same `changes/<id>/events.jsonl`: parse both logs from their common prefix, deduplicate identical `EventId`s, and **replay the candidate merged sequence through `pkgs/factory`'s `Decider`**, re-persisting through the `eventing-jsonl` adapter so monotonic `StreamVersion`s are assigned cleanly. If `Decider` rejects any replayed event (for example, competing `ChangeClosed` or competing first reviews in the same scope), **abort the merge cleanly**, leave the worktree uncorrupted, preserve both local and remote commit refs, and exit `1` with a typed conflict diagnostic.
4. **Phase D (no lock, network):** Push the explicit SHA (`git push origin <push_sha>:refs/heads/factory-ledger`, never force-push). If the remote moved concurrently, retry Phases B–D up to a bounded limit; if push fails due to network/auth, exit `1` while leaving every committed local event intact and readable.

On fresh clone initialization, if `origin/factory-ledger` already exists, `apps/tools` checks out the remote branch rather than creating a fresh orphan root.

### LED-5. Versioned wire codecs, stream-faithful `FactoryHealth`, and trial measurements

Event payloads use externally tagged JSON (constructor name as single key, or string for unit variants, with no synthetic `"kind"` or `"type"` field) separated from core domain types via persistence DTO mappers. Every wire `EventType` includes its schema version suffix (e.g., `factory.evidence.recorded.v1`) so `@eventing.Upcaster::for_event_type` dispatches unambiguously without needing `SchemaVersion` in the callback. Any unsupported newer version (e.g., `.v99`) raises `CodecError::UnknownEventType` without modifying stored bytes.

`FactoryHealth` folds strictly what the event streams contain (changes, findings by source/severity, situations by kind, `NonConvergingLoop` escalations, owner overrides/waivers, and recorded write-event counts). Trial measurements that are not persisted as domain events—rejected command counts and read command counts—are tracked only when opt-in local trial telemetry (`.dev/out/factory-trial.jsonl`, outside the ledger) is enabled, alongside direct `ResumeBrief` byte/line measurement against the 28,120-byte / 426-line / 10-checkbox `tighten-factory-verification/tasks.md` baseline.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `moonrockz/eventing-jsonl` is not yet published on mooncakes.io | Stage 1 (Tasks 1–3) implements and verifies `pkgs/factory` + `tests/factory-laws/` on published `moonrockz/eventing@0.1.0` immediately; Stage 2 (Tasks 4–6) is explicitly gated on a pinned, published `eventing-jsonl` release and verified adapter semantics. |
| Adding `pkgs/factory` to `apps/tools` breaks `scripts/versions.mbtx`'s hard-coded `set-tools` fixture | Task 4.1 explicitly updates `scripts/versions.mbtx` and closes P1-1 by running `set-tools to a new version keeps the tools tests green`. |
| Competing offline closes or duplicate reviews on the same change cannot be merged safely by raw `EventId` union | Phase C replays every same-change merge through the `Decider`, re-assigns stream versions through the adapter, and aborts with both refs preserved if any invariant fails. |
| Local writers racing `factory sync` could overwrite appends or corrupt Git index | Shared `<abs-git-common-dir>/factory-ledger.lock` + 4-phase protocol pushing explicit SHAs protects every write/merge/commit boundary. |
| Repository `lefthook` hooks run inside an empty orphan ledger checkout | Ledger Git commands pass an empty portable `-c core.hooksPath=<abs-git-common-dir>/factory-ledger-hooks` directory and strip repo-local `GIT_*` env vars. |
| Cross-platform Git worktree, locking, and symlink behavior differs on Windows, macOS, and Linux | Stage 2 adds real-binary `factory` smoke checks to `.github/workflows/release-tools.yml` across all supported platforms plus a Git capability probe. |

## Migration Plan

1. **Stage 1 (Pure domain — unblocked now):** Add `pkgs/factory` to `moon.work`, implement parsed types, 10-event `Decider` with atomic loop escalation, stateless `Reactor`, versioned externally tagged codecs/upcasters, 3 `View`s, and four-target BDD + QuickCheck laws under `tests/factory-laws/`.
2. **Stage 2 (CLI + storage — gated on pinned `moonrockz/eventing-jsonl`):** Update `scripts/versions.mbtx`, add `apps/tools` `factory` commands, independent input-digest resolution, `SingleLog` storage modes with symlink containment, locked 4-phase `factory-ledger` sync with empty `core.hooksPath`, `tests/factory-acceptance/`, mise tasks, `SOFTWARE_FACTORY.md`, and cross-platform `release-tools.yml` smoke checks.
3. **Stage 3 (Opt-in trial):** Trial on 3–5 real Mission Control changes, evaluate `ResumeBrief` size and `FactoryHealth` + opt-in trial telemetry, and decide in a follow-up change whether to make the ledger mandatory in `tooling/change-verification` or add Phase 2 `DeciderActor` / `ProjectionActor` hosting.
4. **Rollback:** Because the ledger is opt-in and stored on a separate orphan branch (or `.dev/factory`), reverting the PR or deleting `factory-ledger` leaves `main`, `openspec/`, and CI gates unaffected.
