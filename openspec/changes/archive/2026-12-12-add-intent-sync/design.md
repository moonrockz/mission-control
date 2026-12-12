# Design

## Context

See [proposal.md](proposal.md) for motivation and scope.

Mission Control already separates pure domain modeling from I/O across four targets (`wasm`, `wasm-gc`, `js`, `native`):

- `pkgs/intent` (`moonrockz/intent`) defines canonical intent types (`IntentId`, `AdapterId`, `StageId`, `IntentTitle`, `DocumentPath`, `ReadingPacket`, `IntentItem`, `IntentProjection`) and the open read-only trait `IntentAdapter`.
- `pkgs/server/core/openspec_adapter.mbt` implements `OpenSpecIntentAdapter`, traverses `openspec/` via pure `Inquiry` steps with `RealPath` symlink confinement, and exposes `list_workspace_intent`.
- `pkgs/server/agents_authoring.mbt` and `pkgs/server/core/agent_actions.mbt` already implement canonical cross-instance workspace locks (`with_workspace_apply_lock` under `BaseFolder::locks()`), raw-byte fingerprints (`raw_byte_fingerprint`), platform-aware path validation (`AuthoringRelPath`), physical containment checks (`verify_physical_workspace_target`, `ensure_contained_parent_dirs`), and exclusive sibling creation (`create_beside_with_mode` with `CreateNew` + `replace_file`).
- `pkgs/contracts` (`Command`, `Noun`) and `pkgs/contracts/app` (`@proton_contract.Command`) keep CLI commands and server RPC contracts in one place using constructor-wrapper JSON union encoding.
- `pkgs/okf` allows `x-*` frontmatter extension keys on OKF v0.2/v0.3 concepts without triggering `frontmatter-unknown-key` warnings.

This design adds product-to-framework intent synchronization without breaking existing `IntentAdapter` implementations, existing OpenSpec projection behavior, or framework-native file formats.

## Goals / Non-Goals

**Goals:**

- Keep all sync planning, semantic fingerprinting, exact-byte concurrency token comparison, canonical `draft_digest` computation, drift classification, and conflict detection pure and zero-I/O in `pkgs/intent` across all four targets.
- Prove the open `IntentSyncAdapter` trait on two distinct SDD frameworks: OpenSpec first and Superpowers second.
- Guarantee by type and RPC separation that neither side is ever mutated by a silent two-way prose merge and that every reconcile apply binds strictly to a reviewed `draft_digest` and live exact-byte concurrency tokens.
- Share one set of typed server contract commands between `mission-control intent` CLI commands and future web UI screens.
- Enforce per-workspace authorization, deterministic cross-instance workspace locks, exclusive creation for new files, honest locked-under-server path containment, and per-file atomic publication with staged rollback and `PartialSyncFailure` recovery.

**Non-Goals:**

- Implementing BMAD or Spec Kit sync adapters (deferred to a follow-up change via the same open trait).
- Claiming cross-file or cross-repository atomic commits across multiple files or workspaces.
- Claiming kernel-atomic `openat`/`renameat2` immunity against host-level symlink swaps or edits by external processes outside the Mission Control lock protocol.
- Building interactive web UI reconcile views in `apps/web` (the contract commands are ready; UI screens follow separately).
- Replacing `okf/openspec` whole-tree bundle import/export (tree import/export mirrors an entire `openspec/` folder; intent sync links one product intent item to one component delivery change with authoritative ownership boundaries).

## Decisions

Worked example carried through the decisions below: a product bundle in product `urn:mc:product:billing` contains `kb/billing/alerts.md` (`type: Product Intent`, `id: billing-alerts`, `status: Ready`, purpose and scope for threshold alerts) targeting component repository workspace `billing-service`.

### SYNC-1. Open `IntentSyncAdapter` trait alongside `IntentAdapter`

We define a separate `pub(open) trait IntentSyncAdapter` in `pkgs/intent` rather than adding write methods to `IntentAdapter`.

```moonbit
pub(open) trait IntentSyncAdapter {
  fn adapter_id(Self) -> AdapterId
  fn plan_adopt(Self, AdoptInput) -> AdoptPlan raise IntentSyncError
  fn plan_materialize(Self, MaterializeInput) -> MaterializePlan raise IntentSyncError
  fn plan_reconcile(Self, ReconcileInput) -> ReconcileDraft raise IntentSyncError
}
```

Why separate traits:

- Read-only adapters (such as future BMAD or LID projection adapters) keep implementing `IntentAdapter` without stubbing write operations.
- Sync adapters return pure `ReadOnlyArray[PlannedFileWrite]` values (`CreateFile` or `UpdateFile` with workspace role, `DocumentPath`, and LF-normalized UTF-8 content) and perform zero I/O, making law testing deterministic across all four targets.
- `AdapterId::superpowers()` joins `AdapterId::openspec()` as a built-in constructor while `AdapterId::AdapterId(text)` stays open for external frameworks.

Alternative considered: adding optional methods or default error methods on `IntentAdapter`. Rejected because it forces read-only adapters to inherit write surface and weakens compile-time capability separation.

### SYNC-2. Semantic fingerprints vs exact-byte concurrency tokens, durable link index, and portable identity

We strictly separate **semantic drift classification** from **compare-and-swap concurrency control**:

1. **`SemanticFingerprint`** (`fnv1a64:<16-lowercase-hex>`): computed over LF-normalized UTF-8 text (`\r\n` -> `\n`). For product intent documents, the `x-intent-sync` frontmatter key is stripped before hashing so recording updated links never creates a hash cycle. For framework artifacts, sorted `(relative_path, lf_text)` pairs are hashed with NUL separators. Used strictly for drift classification (`InSync`, `ProductChanged`, `FrameworkChanged`, `BothChanged`, `MissingProduct`, `MissingFramework`).
2. **`ExactByteDigest`** (`fnv1a64:<16-lowercase-hex>:<byte-len>`): computed over raw unnormalized on-disk bytes — including `x-intent-sync` metadata, YAML comments, and exact CRLF/LF byte sequences — matching `@core.raw_byte_fingerprint` in `pkgs/server/core/agent_actions.mbt` (`None` when a file does not exist). Used strictly as the compare-and-swap concurrency token checked under workspace lock immediately before publish. A metadata-only edit to `x-intent-sync` or a CRLF/LF-only edit leaves `SemanticFingerprint` equal but changes `ExactByteDigest`, forcing `StaleInput` refusal with zero writes.

#### Portable cross-workspace identity

Cross-repository back-links never use fragile filesystem-relative `../` paths across independently checked-out repositories. Instead, each product intent item has a stable portable URI:

```text
mc-intent:<product_urn>/<intent_id>?path=<percent-encoded-bundle-rel-path>
```

- `product_urn` is the stable logical product identity (for example `urn:mc:product:billing`, declared in product bundle metadata or workspace config, independent of absolute checkout folder path).
- `intent_id` is the stable intent identifier (for example `billing-alerts`), and `path` is the `/`-separated bundle-relative path (for example `kb/billing/alerts.md`).
- Mission Control resolves `product_urn` and `target_workspace` through its registered workspace table, which maps logical product and workspace IDs to current local checkout roots. When both repositories are relocated independently to new directories and re-registered, all links resolve without editing files. When a peer workspace is unregistered, offline, or relocated without re-registration, status and plan commands return an explicit degraded/unresolved state (`PeerWorkspaceUnavailable`) displaying the portable URI rather than a raw path error.

#### Product `x-intent-sync` projection and durable outside-Git link index

Sync link metadata lives in three coordinated places:

1. **Product frontmatter projection (`x-intent-sync`)** in the product intent document (version-controlled in Git, accepted by OKF v0.2/v0.3 without `frontmatter-unknown-key` warnings):
   ```yaml
   x-intent-sync:
     product_urn: "urn:mc:product:billing"
     intent_id: billing-alerts
     framework: openspec
     target_workspace: billing-service
     origin_path: openspec/changes/add-billing-alerts
     product_fingerprint: "fnv1a64:9f3c0a17b2d44e01"
     framework_fingerprint: "fnv1a64:31a8bc04e77219d0"
   ```
   Updating `x-intent-sync` preserves existing YAML frontmatter comments, unrelated keys, and unknown `x-*` extension keys.
2. **Framework back-link** in the native framework document using the portable `mc-intent:` URI (zero custom YAML frontmatter added to framework files).
3. **Durable outside-Git sync link index** in Mission Control's local workspace state (`<instance-dir>/intent-sync-links.jsonl`, updated via per-file atomic temp + rename under its canonical lockfile):
   - **Lookup scope**: all registered product workspaces (and all discovered bundles inside them) plus registered peer component workspaces known to the Mission Control instance.
   - **Deletion handling**: because the durable index survives deletion of either side, deleting the product intent file produces a genuinely discoverable `MissingProduct` state, and deleting the framework files produces `MissingFramework`.
   - **Rename handling**: when a product intent file moves within a bundle while keeping `(product_urn, intent_id)` and `x-intent-sync`, lookup matches by portable identity and updates/reports the relocated path instead of duplicating the link. When a framework folder is renamed while keeping the portable back-link, status reports `MissingFramework` at `origin_path` with a relocation diagnostic naming the candidate path.
   - **Duplicate-adoption rejection**: under sorted workspace locks plus the link-index lock, `adopt_intent` checks both the durable link index and every discovered bundle across registered product workspaces for `(target_workspace, framework, origin_path)`. Any match in any bundle — including one just committed by a concurrent writer — returns `AlreadyLinked` naming the existing link with zero writes.

```mermaid
stateDiagram-v2
  [*] --> Unlinked: new product intent or framework item
  Unlinked --> InSync: adopt or materialize (Ready)
  InSync --> ProductChanged: product intent edited
  InSync --> FrameworkChanged: framework artifact edited
  ProductChanged --> BothChanged: framework artifact also edited
  FrameworkChanged --> BothChanged: product intent also edited
  InSync --> MissingProduct: product file removed (discovered via link index)
  InSync --> MissingFramework: framework files removed
  ProductChanged --> InSync: approved reconcile (update framework scope)
  FrameworkChanged --> InSync: approved reconcile (refresh link or summary)
  BothChanged --> InSync: approved reconcile with conflict resolution
```

### SYNC-3. Authoritative ownership, `Ready` gate integration, and `draft_digest`-bound reconcile

Each operation has one authoritative side (no silent two-way prose merge, per decision 0011):

1. **Adopt** (`framework -> product bundle`): authoritative side is the framework artifact. Produces one new `type: Product Intent` document in the chosen product bundle with `status: Ready`, extracted purpose/scope summary, `x-intent-sync`, and a new durable link index entry. Refuses if already linked in any bundle (`AlreadyLinked`) or if the target file exists (`TargetAlreadyExists`).
2. **Materialize** (`product bundle -> framework`): authoritative side is the product intent document.
   - **Relationship to Change 1's `refine -> deliver` `ready` exit gate**: when no workflow pack declaring a `refine -> deliver` `ready` exit gate (`add-workflow-nesting-and-roles`, e.g. `product-lifecycle-v1` / `.mission-control/workflows/product-lifecycle.yaml`) is active for the product workspace, `materialize_intent` validates product document readiness (`status: Ready`) independently. When a workflow pack with an active `refine -> deliver` `ready` exit gate is bound to the workspace, `materialize_intent` validates BOTH `status: Ready` on the product intent document AND the gate's required artifacts/checks; any unmet requirement returns `NotReady` naming the missing gate artifact or status.
   - Refuses if already linked for that framework (`AlreadyLinked`) or if any target file exists (`TargetAlreadyExists`).
3. **Reconcile** (`plan_intent_reconcile` then digest-bound `apply_intent_reconcile`):
   - `ProductChanged`: updates only the product-owned purpose/scope section of the framework entry file (leaving component-owned requirements and tasks untouched) and refreshes `x-intent-sync`.
   - `FrameworkChanged`: refreshes `x-intent-sync` framework fingerprint (and optional linked summary metadata in the draft), leaving product-owned purpose/scope untouched unless explicitly edited in the approved draft.
   - `BothChanged`: emits explicit `SyncConflict` entries naming the affected section (`Purpose`, `Scope`, or `Requirements`) and requires an explicit resolution (`KeepProductScope`, `KeepFramework`, or `ManualMergedDraft`) for every conflict.
   - **Canonical `draft_digest` binding**: `plan_intent_reconcile` accepts optional conflict resolutions so callers review the exact resolved writes and computes a canonical `draft_digest` (`fnv1a64:<16-hex>:<len>`) over the deterministic serialization of: link identity `(product_urn, intent_id, framework, target_workspace, origin_path)`, sorted planned file writes `(workspace_ref, target_path, write_kind, exact_output_bytes)`, sorted expected `ExactByteDigest` concurrency tokens for every input/target file, and the normalized conflict resolution set. `apply_intent_reconcile` MUST require `draft_digest` plus expected exact-byte concurrency tokens; under workspace locks, it first verifies every file's live `ExactByteDigest` (`StaleInput` on mismatch), then recomputes the draft from the locked snapshots and resolutions and verifies the recomputed `draft_digest` equals the approved `draft_digest` (`DraftDigestMismatch` if anything in planned outputs, target paths, resolutions, or adapter context changed).

### OSPC-1. OpenSpec sync adapter (first framework)

`OpenSpecSyncAdapter` implements `IntentSyncAdapter` with `AdapterId::openspec()`:

- **Path safety**: validates change slugs and capability paths using platform-aware `AuthoringRelPath` segment rules (rejecting empty segments, `.`, `..`, `\`, `:`, control characters, `.git` control paths, trailing dots/spaces on Windows, and Windows reserved device names `CON`, `PRN`, `AUX`, `NUL`, `COM1`..`COM9`, `LPT1`..`LPT9`).
- **Materialize**: creates `openspec/changes/<slug>/proposal.md`, `design.md`, `specs/<capability>/spec.md`, and `tasks.md` using the repository's OpenSpec conventions (`# Proposal`, `## Why`, `## What Changes`, `## Capabilities`, `## Tracking` containing a Markdown link to the portable `mc-intent:` URI, `## Impact`; `## ADDED Requirements` with placeholder EARS skeleton and scenario in `spec.md`; uncompleted checklist stub in `tasks.md`). Adds zero YAML frontmatter to OpenSpec files so `openspec validate --strict` and `okf/openspec` accept them verbatim.
- **Adopt**: reads an existing OpenSpec change projection via `OpenSpecIntentAdapter`, extracts title, proposal `Why`/`What Changes` summary, and origin path `openspec/changes/<slug>`, and plans a new product intent document in the requested product bundle.
- **Reconcile**: updates only the purpose/scope block in `proposal.md` (`## Why` / `## What Changes` scope summary) when `ProductChanged` or resolved with `KeepProductScope`, never overwriting `specs/<capability>/spec.md` requirements or `tasks.md` checkboxes.

### SUPR-1. Superpowers intent and sync adapter (second framework)

`SuperpowersIntentAdapter` (implementing `IntentAdapter`) and `SuperpowersSyncAdapter` (implementing `IntentSyncAdapter`) prove the open trait across a second, distinct SDD framework with `AdapterId::superpowers()`:

- **Native layout and upstream path overrides** (verified against `obra/superpowers`[^1]):
  - Default design specs live at `docs/superpowers/specs/YYYY-MM-DD-<slug>-design.md`.
  - Default implementation plans live at `docs/superpowers/plans/YYYY-MM-DD-<slug>.md`.
  - Both adapters accept a pure `SuperpowersAdapterOptions` struct (`specs_dir`, `plans_dir`) defaulting to those paths so repositories using upstream Superpowers path overrides work without modifying adapter code.
- **Projection (`IntentAdapter`) and pinned checkbox counting**:
  - Pairs spec and plan files sharing `<YYYY-MM-DD>-<slug>` (or standalone spec/plan files when only one exists) into one canonical `IntentItem` (`Design` role for the spec file, `Tasks` role for the plan file).
  - **Checkbox-counting rules**: count ONLY non-fenced task/step checkboxes matching top-level or list-indented `- [ ]`, `- [x]`, or `- [X]` items per upstream `obra/superpowers` `writing-plans` conventions. Track active fenced code blocks (```` ``` ```` and `~~~` opening/closing fences) and ignore all checkboxes inside fenced code blocks, indented code blocks (4+ spaces without active list continuation), and Markdown blockquote example blocks (`>`).
  - Infers `StageId` and `IntentStatus` with the same progress rules as `OpenSpecIntentAdapter` (`verify`/`ReadyToVerify` when all plan tasks done, `implement`/`Active` when tasks exist, `propose`/`Active` when spec exists without plan tasks).
  - Returns zero items when a workspace has no configured Superpowers spec or plan directories, preserving existing SDD acceptance expectations for OpenSpec, BMAD, LID, and Spec Kit fixtures.
- **Materialize (`IntentSyncAdapter`)**: requires a validated real calendar date `YYYY-MM-DD` (rejecting impossible dates like `2026-02-30`) and safe slug; generates `<specs_dir>/<date>-<slug>-design.md` (with `**Product Intent:** [<title>](mc-intent:...)` header link, purpose, and scope sections) and `<plans_dir>/<date>-<slug>.md` (referencing the spec and portable `mc-intent:` URI with starter task checklist).
- **Adopt and Reconcile**: mirrors `OSPC-1` while preserving Superpowers Markdown formatting and keeping plan checklists owned by the component repository after hand-off.
- **Reference fixture**: `tests/sdd-fixtures/superpowers/workspace/` adds an original bookmarks fixture (save, duplicate, list completed; remove open) matching the four existing fixtures in `tests/sdd-fixtures/README.md`.

### CONT-1. Shared contract commands and wire encoding

`pkgs/contracts/app/intent_sync.mbt` adds five typed `@proton_contract.Command` definitions registered in `server_commands`:

| Command | Request | Reply | Side effects |
| --- | --- | --- | --- |
| `intent_sync_status` | `IntentSyncStatusRequest` | `IntentSyncStatusReply` | Read-only |
| `adopt_intent` | `AdoptIntentRequest` (`dry_run: Bool`) | `AdoptIntentReply` | Writes only when `dry_run == false` |
| `materialize_intent` | `MaterializeIntentRequest` (`dry_run: Bool`) | `MaterializeIntentReply` | Writes only when `dry_run == false` |
| `plan_intent_reconcile` | `PlanIntentReconcileRequest` (optional `resolutions`) | `IntentReconcileDraftReply` (includes `draft_digest` + `expected_tokens`) | Always read-only |
| `apply_intent_reconcile` | `ApplyIntentReconcileRequest` (`approved`, `draft_digest`, `expected_tokens`, `resolutions`) | `ApplyIntentReconcileReply` | Writes only with approval, matching live exact-byte tokens, and matching `draft_digest` |

All discriminated unions (`WireDriftState`, `WireSyncConflictKind`, `WireConflictResolution`, `AdoptIntentReply`, `MaterializeIntentReply`, `ApplyIntentReconcileReply`, `PlannedWriteKind`) use constructor-wrapper JSON encoding (bare string for payloadless variants, single-key object for payload variants, zero `kind`/`type` discriminator fields). Refusal/error reply variants explicitly cover `UnauthorizedWorkspace`, `PeerWorkspaceUnavailable`, `NotReady`, `AlreadyLinked`, `TargetAlreadyExists`, `PathEscapesWorkspace`, `ApprovalRequired`, `UnresolvedConflicts`, `StaleInput`, `DraftDigestMismatch`, and `PartialSyncFailure`.

#### Human-approved reconcile sequence

```mermaid
sequenceDiagram
  actor User
  participant CLI as CLI / Web UI
  participant Server as Server Handler
  participant Sync as IntentSyncAdapter (Pure)
  participant Disk as Workspaces + Link Index

  User->>CLI: intent reconcile kb/billing/alerts.md [--resolve keep-product]
  CLI->>Server: plan_intent_reconcile(workspace, item, resolutions)
  Server->>Server: Authorize read on source and target workspaces
  Server->>Disk: Inquiry (RealPath + ReadFile + ExactByteDigest)
  Server->>Sync: plan_reconcile(snapshots, resolutions)
  Sync-->>Server: ReconcileDraft (draft_digest, expected ExactByteDigests, conflicts, writes)
  Server-->>CLI: IntentReconcileDraftReply (zero writes)
  CLI-->>User: Show drift, conflicts, draft_digest, expected digests

  User->>CLI: intent reconcile kb/billing/alerts.md --approve --draft-digest D --expected-product-digest P --expected-framework-digest F [--resolve keep-product]
  CLI->>Server: apply_intent_reconcile(approved=true, draft_digest=D, expected_tokens, resolutions)
  Server->>Server: Authorize read/write on both workspaces
  Server->>Disk: Acquire sorted canonical workspace locks + link index lock
  Server->>Disk: Re-verify RealPath containment + live ExactByteDigests under lock
  Server->>Sync: Recompute draft and draft_digest under lock
  alt ExactByteDigests and draft_digest match and conflicts resolved
    Server->>Disk: Stage temp files -> publish framework first, product metadata second, link index last
    Server-->>CLI: Applied(updated files, new fingerprints) or PartialSyncFailure(rollback report)
  else Stale bytes, draft mismatch, or unauthorized
    Server-->>CLI: StaleInput / DraftDigestMismatch / UnauthorizedWorkspace (zero writes)
  end
```

### SRV-1. Authorization, cross-instance locking, narrowed containment, and partial-failure recovery

Server handlers in `pkgs/server/` and `pkgs/server/core/` extend `inspect_workspace_intent` to walk configured Superpowers directories under `RealPath` confinement and file-count/depth caps (skipping escaped symlinks with `parse_problem:symlink_escape`), and enforce five publication invariants on sync operations:

1. **Per-workspace authorization**: Before locking or touching disk, verify caller access on BOTH source (read) and target (write) workspaces using the server's workspace access policy (registered `WorkspaceRef`, session/grant scope, and workspace write policy). Denial on either workspace returns `UnauthorizedWorkspace` naming the workspace and required permission with zero writes.
2. **Deterministic cross-instance workspace locking (matching `pkgs/server/agents_authoring.mbt`)**: Reuse the canonical workspace write lock protocol under `BaseFolder::locks()` (in-process `@async.Mutex` + OS advisory `lock_file.lock(Exclusive)` with bounded timeout, keyed by `raw_byte_fingerprint(canonical_root)`). When an operation spans both a product workspace and a target component workspace, deduplicate equal canonical roots and acquire locks in **canonical sorted workspace key order**, followed by the local sync link index lock, preventing cross-workspace deadlocks.
3. **Exclusive creation and pre-publish concurrency re-verification**: Under the held locks, re-read every input and target file to compute live `ExactByteDigest` tokens immediately before publication; any mismatch returns `StaleInput` with zero writes. Newly created artifacts MUST open with exclusive creation (`CreateNew` / `O_CREAT|O_EXCL`) so concurrent creators fail with `TargetAlreadyExists` instead of overwriting each other. Updated files stage into exclusive sibling temp files (`create_beside_with_mode` with `CreateNew`, `0o644` file mode / `0o755` created dirs on POSIX, LF line endings) and publish via atomic `replace_file`. **Residual external-editor limit**: OS advisory locks coordinate cooperating Mission Control server instances and CLI commands routed through the server; non-cooperating external editors outside Mission Control do not take the lock. Re-verifying `ExactByteDigest` under lock immediately before publish minimizes the race window to the final rename/create syscall, and the design does not claim immunity against an external editor writing during that final syscall.
4. **Path containment and narrowed TOCTOU threat model**: Every target path passes platform-aware `AuthoringRelPath` lexical validation (rejecting UNC paths, drive letters, `:` / NTFS alternate data streams, `.git` control paths including `.git.`/`.git `/`GIT~1`, Windows reserved device names, and trailing dots or spaces on Windows). Under the workspace lock, `verify_physical_workspace_target` checks `kind(..., follow_symlink=false)` on every existing ancestor and target (rejecting POSIX symlinks and Windows directory junctions/reparse points), compares `RealPath` against the canonical workspace root (handling Windows case aliases via canonical case-folded keys), creates nonexistent parents segment-by-segment via `ensure_contained_parent_dirs`, and re-verifies canonical `RealPath` containment immediately before each open/write/publish. **Narrowed security guarantee**: because MoonBit and Windows stdlib lack kernel-atomic `openat`/`renameat2` dirfd handles, Mission Control guarantees **locked-under-server containment** (blocking lexical escapes, pre-existing symlinks/junctions, Windows alias/trailing-dot/UNC bypasses, and races between cooperating server instances), and does NOT claim kernel-atomic immunity against a concurrent host-level symlink swap performed by an external local or root attacker outside the server lock.
5. **Per-file atomic publication, staged ordering, best-effort rollback, and `PartialSyncFailure`**: Multi-file and cross-workspace sync batches are NOT cross-file atomic. Each file publishes atomically in its own directory, in deterministic order: **(a) framework files first**, **(b) product `x-intent-sync` metadata second**, and **(c) local sync link index last** so a failed framework write never records a false `InSync` link. Before publishing, capture pre-write exact bytes of modified files in memory and stage all updated temp files. If any write or rename fails after at least one file has been published, remove unrenamed temp files, attempt **best-effort reverse-order rollback** (removing newly created files and restoring pre-write snapshots of modified files only when on-disk bytes still match what this batch just wrote), and return structured `PartialSyncFailure` naming `succeeded_files`, `rolled_back_files`, `remaining_files`, `reason`, and an idempotent `recovery_action` (`intent reconcile` or retry).

### CLI-1. `mission-control intent` command group and JSONL contracts

`pkgs/contracts/contract.mbt` adds `Noun::Intent` and `Command::Intent(IntentCommand)` (`Status`, `Adopt`, `Materialize`, `Reconcile`). `apps/cli/command/intent.mbt` connects to or starts the server (matching `product list` and `agent` commands) and calls the five `CONT-1` RPCs:

- `mission-control intent status [ITEM] [--workspace WS] [--check] [--instance NAME] [--format text|jsonl]`
- `mission-control intent adopt FRAMEWORK_PATH --bundle BUNDLE [--framework openspec|superpowers] [--workspace WS] [--dry-run] [--instance NAME] [--format text|jsonl]`
- `mission-control intent materialize PRODUCT_INTENT --framework openspec|superpowers --slug SLUG [--target-workspace WS] [--capability CAP] [--date YYYY-MM-DD] [--workspace WS] [--dry-run] [--instance NAME] [--format text|jsonl]`
- `mission-control intent reconcile PRODUCT_INTENT [--workspace WS] [--resolve keep-product|keep-framework] [--approve --draft-digest DIGEST --expected-product-digest DIGEST --expected-framework-digest DIGEST] [--check] [--instance NAME] [--format text|jsonl]`

JSONL output emits version `0.1.0` records (`intent.sync.status`, `intent.sync.plan`, `intent.sync.conflict`, `intent.sync.result`, and `error` including structured `PartialSyncFailure` details) backed by JSON Schemas under `apps/cli/schemas/`. Exit codes follow `cli/exit-codes`: `0` on success, `1` on runtime refusal (including `StaleInput`, `DraftDigestMismatch`, `PartialSyncFailure`, `UnauthorizedWorkspace`, `PeerWorkspaceUnavailable`) or `--check` drift/unavailable-peer failure, `2` on invalid CLI usage (including `--approve` without `--draft-digest` or expected exact-byte digests).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Mid-batch write failure across files or workspaces cannot be cross-file kernel-atomic | Validate authorization, containment, exact-byte tokens, and `draft_digest` for every file under sorted locks first; publish framework files first, product metadata second, and link index last; attempt reverse-order best-effort rollback and return structured `PartialSyncFailure` with an idempotent recovery step. |
| Non-cooperating external editors or host-level local attackers bypass advisory locks and lack `openat`/`renameat2` dirfd handles | Re-check `ExactByteDigest` and canonical `RealPath` containment under workspace locks immediately before publish, use `CreateNew` exclusive creation, and document the narrowed locked-under-server guarantee honestly. |
| Cross-repository hand-off breaks if checkouts move independently on disk | Use portable `mc-intent:<product_urn>/<intent_id>?path=<bundle-rel-path>` URIs resolved via Mission Control's registered workspace table, and surface `PeerWorkspaceUnavailable` cleanly when a peer is offline or unregistered. |
| Deleting a product file loses its `x-intent-sync` frontmatter, hiding `MissingProduct` | Maintain a durable outside-Git sync link index in local instance state alongside `x-intent-sync`, healing moved files by `(product_urn, intent_id)` and rejecting duplicate adoption across all registered bundles under lock. |
| Re-hashing product intent after writing `x-intent-sync` could loop drift, while ignoring `x-intent-sync` in CAS could lose metadata edits | Separate `SemanticFingerprint` (strips `x-intent-sync`, LF-normalized, drift only) from `ExactByteDigest` (raw unnormalized bytes including `x-intent-sync` and CRLF/LF, concurrency CAS only). |
| Superpowers directory overrides or checkboxes inside fenced code blocks could skew projection | Parameterize `SuperpowersAdapterOptions` for spec/plan dirs and ignore fenced code blocks, indented code blocks, and blockquote examples when counting plan checkboxes. |

[^1]: Verified against `obra/superpowers` brainstorming and writing-plans skill conventions (`docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` and `docs/superpowers/plans/YYYY-MM-DD-<feature-name>.md`).
