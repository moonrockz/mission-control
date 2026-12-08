# Proposal

## Why

Mission Control enforces review limits, behavioral closure, evidence freshness, and blocker tracking through prose guidance in `tooling/change-verification`. During delivery, agents write long narrative logs into `tasks.md`: the archived `tighten-factory-verification` change produced 426 lines (28,120 bytes) of prose for 10 task checkboxes. Each fresh agent context must re-read that text, rules stay on the honor system, and nothing stops repeated failing retries when inputs do not change.

An event-sourced situation and verification ledger built on `moonrockz/eventing` replaces prose bookkeeping with append-only facts, mechanical transition rules, atomic loop-breaker escalation, and compact projected views. Hosting the CLI inside `mission-control-tools` also makes the factory ledger portable to other repositories such as `moon-lander`.

## What Changes

- Add a pure four-target workspace module `pkgs/factory` (`moonrockz/mission-control-factory`, initially unpublished on mooncakes.io) built on `moonrockz/eventing@0.1.0` with:
  - Parsed domain identifiers (including portable lowercase kebab-case `ChangeId` values with no dots, separators, or Windows reserved names) and a minimal 10-event model covering change lifecycle (`ChangeOpened`, `ChangeClosed`), reviews and findings (`ReviewRecorded`, `AdditionalReviewAuthorized`, `FindingClosed`), executable evidence (`EvidenceRecorded`), and delivery situations (`SituationOpened`, `AttemptRecorded`, `SituationEscalated`, `SituationResolved`).
  - A pure `Decider` that enforces the one-review limit per logical `ReviewScopeId` (with scope-bound, single-use owner authorization under an explicit attestation trust boundary), binds each finding to a concrete closure target (`expected_check`, `finding_ref`, or proof obligation), evaluates required checks and content-addressed input-digest freshness (including `Missing`, `UnknownInputs`, `Failed`, `Unresolved`, `Stale`, and stale finding-closure evidence), protects `Blocker` situations, rejects writes to closed changes, and atomically emits `[AttemptRecorded, SituationEscalated(NonConvergingLoop)]` in a single batch when consecutive failures on the same input digest reach threshold `N` (default `2`, configurable).
  - A stateless `@eventing.Reactor` mapping escalated situations to downstream advisory reactions (such as `PauseAndNotifyOwner`), plus a read-only `can_attempt` pre-flight check so callers stop before running a blocked retry.
  - Three pure `View` projections: `ResumeBrief` (compact text and JSON brief for a fresh agent context), `PrSummary` (compact Markdown verification table), and `FactoryHealth` (cross-change fold of event-stream facts: findings by source and severity, situations by kind, loop escalations, owner overrides/waivers, and recorded write-event counts).
  - Externally tagged JSON event codecs with versioned wire `EventType` names (such as `factory.evidence.recorded.v1`) and an `@eventing.Upcaster` pipeline that rejects unsupported future versions without mutating stored bytes, verified by Given-When-Then BDD scenarios and QuickCheck property laws across all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- Add a `factory` command group to `apps/tools` (`mission-control-tools`), gated on a pinned, published `moonrockz/eventing-jsonl` adapter (`SingleLog` per change: `changes/<change-id>/events.jsonl`) with configurable storage modes:
  - `branch` (default): a dedicated orphan branch (`factory-ledger`) anchored off `git-common-dir` with an empty `core.hooksPath` directory so product `lefthook` hooks never run on the orphan checkout, a shared worktree lock coordinating local writes and a 4-phase `sync` protocol (`lock->commit`, `fetch`, `lock->merge->commit`, `push` explicit SHA), bootstrap handling for first publication and unrelated roots, and Decider-validated merge that preserves conflicting inputs untouched when offline histories conflict.
  - `local`: a plain directory path (such as `.dev/factory/`) for forks, offline scratch trials, and tests.
  - `in-tree`: an optional tracked directory for consumer repositories that prefer ledger files on `main`.
- Update `scripts/versions.mbtx` (`set-tools` fixture) so `apps/tools` depending on `pkgs/factory` keeps version-bump tests green, extend `release-tools.yml` smoke checks to verify real-binary `factory` commands across Linux, macOS, and Windows, add thin `factory:*` mise tasks in `.config/mise/config.toml`, and list the ledger in `SOFTWARE_FACTORY.md`.
- Define three concrete trial measurements across 3–5 real changes: `ResumeBrief` byte/line size vs. the 28,120-byte / 426-line `tasks.md` baseline, stream-derived `FactoryHealth` counts (situations, loop escalations, overrides), and optional local trial telemetry (`.dev/out/factory-trial.jsonl`, outside the ledger stream) for rejected commands and read-command counts.

Out of scope:

- Replacing Git (`checks/drafts/` and `checks/baseline/`), OpenSpec (`openspec/`), or Beads (`.beads/`) as sources of truth.
- Cryptographic signing of owner authorizations or waivers (the trial uses an explicit, auditable trusted-writer attestation boundary).
- Hosting long-lived `DeciderActor` or `ProjectionActor` daemons in `pkgs/server` or adding a live Situation Board UI in `apps/web` (deferred to a follow-up once the pure event model proves its value on real changes).
- Making the ledger mandatory in `tooling/change-verification`, `mise run validate`, or `ci-ok` before trial measurements across 3–5 real changes confirm its benefit.
- Automatically wiring `mise run check` or CI workflows to append `EvidenceRecorded` events on every run.
- Publishing `pkgs/factory` to mooncakes.io or changing the main `mission-control` CLI (`apps/cli`).
- Expanding `scripts/factory-metrics.mbtx` or measuring LLM token bills.

## Capabilities

### New Capabilities

- `tooling/situation-ledger`: Pure event-sourced change verification and situation domain model, decider invariants, atomic loop-breaker escalation and downstream reactor, projected read models (`ResumeBrief`, `PrSummary`, `FactoryHealth`), and versioned schema codecs.
- `tools/factory-commands`: Portable `mission-control-tools factory` CLI commands, independent current-input digest and required-check resolution, per-change JSONL storage configuration (`branch`, `local`, `in-tree`), locked `factory-ledger` branch management and Decider-validated sync, platform smoke checks, and repository mise tasks.

### Modified Capabilities

None.

## Tracking

Beads issue `moonbase-1kw` tracks this change, with `moonbase-1kw.1` for Stage 1 (`pkgs/factory` pure domain and laws) and `moonbase-1kw.2` for Stage 2 (`apps/tools` CLI, `eventing-jsonl` storage, `factory-ledger` sync, and platform smoke checks).

## Impact

- Published modules affected:
  - `moonrockz/mission-control-tools` (`apps/tools`, released via the separate `tools-vX.Y.Z` GitHub release family): adds the `factory` command group and depends on `pkgs/factory` and a pinned `moonrockz/eventing-jsonl` release.
  - Main workspace mooncakes.io publish list: none (`pkgs/factory` is added to `moon.work` and version-checked with the workspace, and stays excluded from `scripts/publish.mbtx` and `scripts/release.mbtx`).
- New workspace files:
  - `pkgs/factory/` (`moon.mod`, pure domain packages, codecs, views, reactor, unit and BDD tests).
  - `tests/factory-laws/` and `tests/factory-acceptance/`.
- Modified workspace files:
  - `moon.work` (adds `./pkgs/factory`).
  - `apps/tools/` (`moon.mod`, CLI parser, host Git/JSONL adapter, tests, `README.md`).
  - `scripts/versions.mbtx` (includes `pkgs/factory` or derives copied members from `apps/tools`'s dependency graph).
  - `.github/workflows/release-tools.yml` (adds real-binary `factory` smoke check across platforms).
  - `.config/mise/config.toml` (thin `factory:*` tasks).
  - `SOFTWARE_FACTORY.md` (adds the ledger to the table of parts).
- External dependencies:
  - `pkgs/factory` depends on `moonrockz/eventing@0.1.0` (published, zero transitive dependencies, verified across all four targets).
  - `apps/tools` persistent storage (Tasks 4–6) is gated on a pinned, published `moonrockz/eventing-jsonl` release. Stage 1 (`pkgs/factory` + `tests/factory-laws/`) has no dependency on `eventing-jsonl` and proceeds independently.
- No breaking change to existing `mission-control-tools openspec` commands, `mission-control` CLI, or CI gates.
