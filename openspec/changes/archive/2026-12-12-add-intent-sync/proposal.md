# Proposal

## Why

Teams keep product intent (purpose, scope, and readiness) in a product knowledge bundle, while delivery teams write detailed requirements, designs, and tasks in a component repository with a spec-driven development (SDD) framework such as OpenSpec or Superpowers. Today Mission Control only reads live OpenSpec changes into a canonical projection; it has no way to import an existing framework artifact into a product bundle, generate framework artifacts when a product intent item reaches `Ready`, or detect and reconcile drift between the two sides without a risky prose merge.

Example: a product manager marks `billing-alerts.md` as `Ready` in the product knowledge bundle. With intent sync, the team runs `mission-control intent materialize` to create the OpenSpec change folder (or Superpowers spec and plan files) in the component repository with a portable product/intent URI back-link, content fingerprints, and a local sync link index entry. Later, if the product scope changes after delivery starts, `mission-control intent status` reports drift, `mission-control intent reconcile` generates a reviewable draft bound to a canonical `draft_digest` and raw-byte concurrency tokens, and nothing changes on disk until a human approves that exact draft.

## What Changes

- Add an open `IntentSyncAdapter` trait and pure sync domain model in `pkgs/intent` alongside `IntentAdapter`:
  - Separate `SemanticFingerprint` (`fnv1a64:<16-hex>`, LF-normalized and excluding `x-intent-sync`) strictly for drift classification (`InSync`, `ProductChanged`, `FrameworkChanged`, `BothChanged`, `MissingProduct`, `MissingFramework`) from `ExactByteDigest` (`fnv1a64:<16-hex>:<len>` over raw unnormalized bytes including `x-intent-sync` and exact CRLF/LF endings) strictly for compare-and-swap concurrency checks.
  - Define portable cross-workspace product/intent URIs (`mc-intent:<product_urn>/<intent_id>?path=<bundle-rel-path>`), canonical `DraftDigest` binding reconcile drafts to approved execution, sync link records, conflict records, and pure adopt, materialize, and reconcile draft plans.
- Enforce three explicit sync operations with one authoritative side at a time (no silent two-way prose merge):
  - **Adopt** (framework to product bundle): import an unlinked framework artifact into the product knowledge bundle as a product intent document, recording the `x-intent-sync` projection and durable local sync link index entry.
  - **Materialize** (product bundle to framework at `Ready` hand-off): validate product document `status: Ready` (and the active workflow pack's `refine -> deliver` `ready` exit gate when one is active), generate native framework artifacts in the target component repository with a portable URI back-link, and record `x-intent-sync` and the local sync link index entry.
  - **Reconcile** (drift detection and digest-bound human approval): compare semantic fingerprints to classify drift, build a reviewable reconcile draft with explicit conflict records, expected `ExactByteDigest` tokens, and a canonical `draft_digest`, and apply edits only upon explicit user approval matching both live exact-byte tokens and the recomputed `draft_digest` under workspace locks.
- Add a durable outside-Git sync link index in Mission Control's local workspace state (alongside `x-intent-sync` frontmatter and portable framework back-links) so `MissingProduct`, `MissingFramework`, file renames, cross-bundle duplicate-adoption rejection, and relocated peer workspaces work reliably.
- Enforce per-workspace read/write authorization, deterministic cross-instance workspace locks in canonical sorted workspace order, exclusive file creation (`CreateNew`), locked-under-server path containment, and per-file atomic publication with staged ordering, reverse-order best-effort rollback, and structured `PartialSyncFailure` recovery.
- Implement **OpenSpec first** (`OpenSpecSyncAdapter` for `proposal.md`, `design.md`, `specs/<capability>/spec.md`, and `tasks.md`) and **Superpowers second** (`SuperpowersIntentAdapter` and `SuperpowersSyncAdapter` for `docs/superpowers/specs/YYYY-MM-DD-<slug>-design.md` and `docs/superpowers/plans/YYYY-MM-DD-<slug>.md` with configurable path options), plus a Superpowers reference fixture under `tests/sdd-fixtures/superpowers/`.
- Add shared typed contract commands in `pkgs/contracts/app` (`intent_sync_status`, `adopt_intent`, `materialize_intent`, `plan_intent_reconcile`, `apply_intent_reconcile`) and the `intent` noun in `pkgs/contracts` (`status`, `adopt`, `materialize`, `reconcile`).
- Add `mission-control intent` CLI commands (`status`, `adopt`, `materialize`, `reconcile`) calling the shared server contract commands, with dry-run preview, draft review, `--approve --draft-digest` execution, and versioned JSONL records.

Out of scope:

- BMAD and Spec Kit sync adapters (they will implement the same open `IntentSyncAdapter` trait in a later change once their file write formats are verified).
- Silent or automatic two-way prose merge between product intent documents and framework files.
- Cross-file or cross-repository kernel-atomic transactions and kernel-atomic `openat`/`renameat2` protection against external root/local host-level symlink swaps outside the server lock.
- Workflow nesting and roles (`add-workflow-nesting-and-roles`), workflow model policy (`add-workflow-model-policy`), and live workflow run persistence (`add-live-workflow-runs`).
- Web UI screens for interactive reconcile editing (the shared contract commands prepare the server boundary; UI panels come in a later change).

## Capabilities

### New Capabilities

- `cli/intent`: the `mission-control intent` command group (`status`, `adopt`, `materialize`, `reconcile`) with dry-run preview, digest-bound human-approved reconcile application, degraded peer reporting, text and versioned JSONL output, and exit codes.

### Modified Capabilities

- `intent/sdd-frameworks`: add the open `IntentSyncAdapter` trait, separate semantic drift fingerprints and exact-byte concurrency tokens, canonical `draft_digest`, portable product/intent URIs, OpenSpec and Superpowers sync semantics, non-fenced Superpowers checkbox counting, OKF frontmatter preservation, and the Superpowers reference fixture and projection.
- `app/openspec-adapter`: add Superpowers workspace intent projection alongside OpenSpec in `list_workspace_intent`, add shared typed intent sync contract commands, durable outside-Git link indexing, per-workspace authorization, cross-instance workspace locking, locked-under-server path containment, exclusive file creation, and per-file atomic publication with staged rollback and `PartialSyncFailure` recovery.

## Tracking

- Campaign: GitHub issue #117 (Project 3), Change 4 (`add-intent-sync`), implementing confirmed design decisions 0004, 0010, 0011, and 0012.
- No Beads issue ID exists yet; tasks are grouped into story-sized units ready for Beads issue binding when implementation begins.

## Impact

- Published MoonBit modules affected:
  - `moonrockz/intent` (`pkgs/intent`): `AdapterId::superpowers()`, open `IntentSyncAdapter` trait, `SemanticFingerprint`, `ExactByteDigest`, `DraftDigest`, `PortableIntentUri`, sync link, drift, conflict, and plan domain types (four-target, zero-I/O).
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`): `Intent` CLI noun and `IntentCommand` variants (`status`, `adopt`, `materialize`, `reconcile`), plus shared RPC commands and wire DTOs (`intent_sync_status`, `adopt_intent`, `materialize_intent`, `plan_intent_reconcile`, `apply_intent_reconcile`).
  - `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`): `OpenSpecSyncAdapter`, `SuperpowersIntentAdapter`, `SuperpowersSyncAdapter`, durable outside-Git link index, per-workspace authorization, cross-instance workspace locking, locked-under-server containment, exclusive creation, and per-file atomic writes with staged rollback and `PartialSyncFailure` recovery.
  - `moonrockz/mission-control-cli` (`apps/cli`): `mission-control intent` subcommands, request parsing, text formatting, JSONL records, and JSON Schemas under `apps/cli/schemas/`.
- Tests:
  - Property-based laws in `tests/intent-laws/` and `tests/cli-laws/`.
  - Gherkin acceptance tests in `tests/intent-sync-acceptance/`, `tests/sdd-acceptance/`, and `tests/cli-acceptance/`.
  - Reference fixture in `tests/sdd-fixtures/superpowers/`.
- Documentation: update `docs/guides/` and `AGENTS.md` test catalog entries when implementation lands.
