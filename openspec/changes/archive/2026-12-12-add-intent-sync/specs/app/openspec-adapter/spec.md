# app/openspec-adapter Delta Specification

## MODIFIED Requirements

### Requirement: Live workspace intent RPC
WHEN a client invokes `list_workspace_intent` with a valid `WorkspaceRef`, the server SHALL inspect the target workspace across all registered intent adapters (`openspec` and `superpowers`) under strict symlink confinement and SHALL return a `WorkspaceIntent` reply containing its live items, main specs, and diagnostics.

#### Scenario: Unknown workspace refused
- **WHEN** a client invokes `list_workspace_intent` for an unknown project or workspace ID
- **THEN** the server refuses the call with a human-readable message

#### Scenario: OpenSpec and Superpowers items composed deterministically
- **WHEN** a workspace contains both `openspec/changes/add-audit/proposal.md` and `docs/superpowers/specs/2026-12-10-alerts-design.md`
- **THEN** `list_workspace_intent` returns both canonical items sorted deterministically by `IntentId` with their respective adapter identifiers

## ADDED Requirements

### Requirement: Superpowers workspace traversal under symlink confinement
WHEN the server inspects a workspace for Superpowers intent, the server SHALL traverse the configured Superpowers spec and plan directories (defaulting to `docs/superpowers/specs/` and `docs/superpowers/plans/`) through pure `Inquiry` steps and SHALL refuse to read any directory or file whose canonical real path escapes the workspace root.

#### Scenario: Escaped Superpowers spec skipped with diagnostic
- **WHEN** `docs/superpowers/specs/2026-12-10-escape-design.md` is a symbolic link resolving outside the workspace root
- **THEN** the server skips reading the escaped file and records a `parse_problem:symlink_escape` diagnostic in the returned `WorkspaceIntent`

### Requirement: Shared intent sync contract commands
The contracts SHALL define typed server commands `intent_sync_status`, `adopt_intent`, `materialize_intent`, `plan_intent_reconcile`, and `apply_intent_reconcile` in `pkgs/contracts/app` using constructor-wrapper JSON union encoding on all four targets so the CLI and web UI call one server operation. The contracts SHALL carry `draft_digest`, exact-byte tokens, portable URIs, and typed refusal and `PartialSyncFailure` replies.

#### Scenario: Intent sync request and reply DTOs round-trip through JSON
- **WHEN** the server encodes `IntentSyncStatusReply`, `AdoptIntentReply`, `MaterializeIntentReply`, `IntentReconcileDraftReply`, and `ApplyIntentReconcileReply` as JSON and a client decodes them
- **THEN** every decoded value equals the original value and no discriminated union contains a legacy `kind` or `type` discriminator field

#### Scenario: Same server operation for CLI and UI
- **WHEN** the CLI and the web UI invoke `intent_sync_status` for the same workspace and product intent path
- **THEN** both receive equal drift state, portable URI metadata, semantic fingerprints, and exact-byte digests from the same server handler

### Requirement: Per-workspace authorization for intent sync
WHEN a client invokes any intent sync command, the server SHALL verify caller authorization on both the source workspace (read access) and the target workspace (write access when mutating) against the server's workspace access policy before acquiring locks or accessing files. IF either workspace is unauthorized, THEN the server SHALL write no file and SHALL return `UnauthorizedWorkspace`.

#### Scenario: Cross-workspace materialize denied when target workspace forbids writes
- **WHEN** a caller has read access to the product workspace but lacks write access to the target component workspace and invokes `materialize_intent`
- **THEN** the server writes no file and returns `UnauthorizedWorkspace` naming the target workspace

#### Scenario: Cross-workspace adopt denied when source workspace forbids reads
- **WHEN** a caller has write access to the product workspace but lacks read access to the source component workspace and invokes `adopt_intent`
- **THEN** the server writes no file and returns `UnauthorizedWorkspace` naming the source workspace

### Requirement: Durable outside-Git sync link index
The server SHALL maintain a durable outside-Git sync link index in local instance state alongside product `x-intent-sync` frontmatter and framework back-links, scoped across all registered product workspaces (and their discovered bundles) and registered peer component workspaces. WHEN a linked product file is deleted, the server SHALL discover and report `MissingProduct`; WHEN linked framework files are deleted, the server SHALL report `MissingFramework`.

#### Scenario: Deleted product file surfaces as MissingProduct from local link index
- **WHEN** a previously synced product intent document is deleted from disk and a client invokes `intent_sync_status`
- **THEN** the server discovers the orphaned link from the durable local link index and reports `MissingProduct`

#### Scenario: Relocated product intent file heals without duplicate link
- **WHEN** a linked product intent file moves to a new path within a bundle while keeping its portable `(product_urn, intent_id)` and `x-intent-sync`
- **THEN** `intent_sync_status` matches the link by portable identity and reports the relocated path without duplicating the link

### Requirement: Portable cross-workspace URI resolution
The server SHALL resolve portable product/intent URIs (`mc-intent:<product_urn>/<intent_id>?path=<bundle-rel-path>`) through Mission Control's registered workspace table rather than filesystem-relative cross-repository paths. IF a linked peer workspace is unregistered or unavailable, THEN the server SHALL return a clean `PeerWorkspaceUnavailable` degraded status naming the portable URI.

#### Scenario: Independently relocated checkouts resolve through workspace table
- **WHEN** both the product repository and the component repository move to new directories and are re-registered in Mission Control's workspace table
- **THEN** `intent_sync_status` resolves the portable `mc-intent:` link and reports `InSync`

#### Scenario: Unregistered peer workspace reports clean degraded status
- **WHEN** the linked peer component workspace is unregistered or absent from the workspace table and a client invokes `intent_sync_status`
- **THEN** the server reports `PeerWorkspaceUnavailable` with the portable URI instead of failing with a raw filesystem error

### Requirement: Adopt framework artifact into product bundle
WHEN a client invokes `adopt_intent` for an unlinked artifact, the server SHALL check the durable link index and all discovered bundles across registered product workspaces under sorted workspace locks, SHALL plan adoption, and SHALL create the product intent file with `CreateNew` unless `dry_run` is true. IF the artifact is already linked in any bundle or the target file exists, THEN the server SHALL write no file and SHALL return `AlreadyLinked` or `TargetAlreadyExists`.

#### Scenario: Adopt dry-run writes no files
- **WHEN** a client invokes `adopt_intent` with `dry_run = true` for `openspec/changes/add-bookmark-removal`
- **THEN** the reply lists the planned product intent file path, content preview, and fingerprints while the workspace on disk remains unchanged

#### Scenario: Duplicate adoption across different bundles refused
- **WHEN** an OpenSpec change is already linked in bundle `kb/billing` and a client invokes `adopt_intent` targeting bundle `kb/payments`
- **THEN** the server writes no file and returns `AlreadyLinked` naming the existing product intent link in `kb/billing`

### Requirement: Materialize Ready product intent and Ready gate check
WHEN a client invokes `materialize_intent`, the server SHALL verify `status: Ready` on the product intent document and, WHEN a workflow pack declares a `refine -> deliver` `ready` exit gate, SHALL also verify that gate's required artifacts. WHEN ready, the server SHALL create framework files with `CreateNew` and portable back-links and SHALL update `x-intent-sync` and the link index unless `dry_run` is true. IF not ready or linked, THEN the server SHALL refuse with zero writes.

#### Scenario: Materialize OpenSpec change from Ready product intent
- **WHEN** a client invokes `materialize_intent` with framework `openspec` and `dry_run = false` for a `Ready` product intent document with no unmet workflow gate
- **THEN** the server creates `openspec/changes/<slug>/proposal.md`, `design.md`, `specs/<capability>/spec.md`, and `tasks.md` with portable `mc-intent:` back-links and records `x-intent-sync` and the link index entry

#### Scenario: Materialize refused when active refine to deliver ready gate is unsatisfied
- **WHEN** the workspace uses a workflow pack with a `refine -> deliver` `ready` exit gate whose required artifact is missing and a client invokes `materialize_intent` for a product intent document with `status: Ready`
- **THEN** the server writes no file and returns `NotReady` naming the unsatisfied `ready` exit gate requirement

#### Scenario: Materialize refused for Draft product intent
- **WHEN** a client invokes `materialize_intent` for a product intent document with status `Draft`
- **THEN** the server writes no file and returns `NotReady`

### Requirement: Plan reconcile without modifying disk
WHEN a client invokes `plan_intent_reconcile`, the server SHALL read linked files without writing to disk, SHALL classify drift using `SemanticFingerprint`, SHALL capture live `ExactByteDigest` tokens, and SHALL return a reviewable draft with its canonical `draft_digest`, expected tokens, planned updates, and explicit conflicts.

#### Scenario: Plan reconcile never writes to disk
- **WHEN** a client invokes `plan_intent_reconcile` for a drifted link in state `BothChanged`
- **THEN** the server returns a draft with `draft_digest`, expected `ExactByteDigest` tokens, and explicit scope and requirement conflicts while leaving every workspace file unchanged

### Requirement: Apply reconcile with explicit approval and draft digest
WHEN a client invokes `apply_intent_reconcile`, the server SHALL require explicit approval, a canonical `draft_digest`, expected `ExactByteDigest` tokens, and conflict choices. The server SHALL re-read live `ExactByteDigest` tokens and SHALL recompute `draft_digest` under sorted workspace locks before publish. IF approval is missing, conflicts lack choices, live bytes changed, or `draft_digest` mismatches, THEN the server SHALL write no file and SHALL return a typed refusal.

#### Scenario: Metadata-only or line-ending-only edit refused as StaleInput
- **WHEN** only `x-intent-sync` metadata or only CRLF/LF line endings change on disk between `plan_intent_reconcile` and `apply_intent_reconcile`
- **THEN** the server writes no file and returns `StaleInput` even though `SemanticFingerprint` did not change

#### Scenario: Altered planned output refused as DraftDigestMismatch
- **WHEN** source exact-byte digests remain unchanged but the recomputed reconcile draft under lock produces a different planned output than the caller's `draft_digest`
- **THEN** the server writes no file and returns `DraftDigestMismatch`

#### Scenario: Apply reconcile succeeds with explicit approval, matching tokens, and matching draft digest
- **WHEN** a client invokes `apply_intent_reconcile` with `approved = true`, matching `ExactByteDigest` tokens, matching `draft_digest`, and explicit conflict resolution choices
- **THEN** the server publishes the planned files in staged order and refreshes `x-intent-sync` and the durable link index

### Requirement: Cross-instance workspace locking and exclusive creation
WHEN mutating workspace files during intent sync, the server SHALL acquire canonical cross-instance exclusive locks under `BaseFolder::locks()` in sorted workspace key order across product and target workspaces, SHALL open newly created files with `CreateNew`, and SHALL re-read live `ExactByteDigest` tokens under lock immediately before publish. This protocol SHALL serialize cooperating Mission Control instances and SHALL document the residual limit with non-cooperating external editors.

#### Scenario: Concurrent writers serialize and losing writer preserves winner bytes
- **WHEN** two server instances race to adopt or reconcile the same linked artifact concurrently
- **THEN** the canonical sorted workspace locks serialize both writers and the second writer returns `AlreadyLinked`, `TargetAlreadyExists`, or `StaleInput` without overwriting the first writer's bytes

### Requirement: Locked-under-server path containment
WHEN accessing any sync target path, the server SHALL enforce platform-aware lexical rules (rejecting UNC paths, drive letters, alternate streams, `.git` paths, Windows reserved names, and trailing dots or spaces) and SHALL re-verify canonical `RealPath` containment under the workspace lock before each open or write, rejecting symlinks and junctions and checking nonexistent parents per segment. This guarantee SHALL apply to locked-under-server operations.

#### Scenario: Symlink, junction, trailing-dot, or UNC escape refused before write
- **WHEN** a target path traverses a symlink or Windows junction escaping the workspace root, or uses a UNC path or Windows trailing-dot segment
- **THEN** the server writes nothing outside the workspace root and returns `PathEscapesWorkspace`

### Requirement: Per-file atomic publication and partial-failure recovery
The server SHALL publish each updated file via exclusive same-directory temp file (`CreateNew`) plus atomic rename and each new file via `CreateNew`, publishing framework files first, product `x-intent-sync` second, and the link index last. IF a mid-batch write fails after publishing any file, THEN the server SHALL attempt reverse-order best-effort rollback and SHALL return `PartialSyncFailure` naming succeeded, rolled-back, and remaining files plus an idempotent recovery step.

#### Scenario: Mid-batch write failure across workspaces triggers rollback and PartialSyncFailure
- **WHEN** a cross-workspace materialize or reconcile publishes one framework file and then fails while writing the next file or updating product metadata
- **THEN** the server attempts reverse-order rollback of already published files and returns `PartialSyncFailure` listing succeeded, rolled-back, and remaining files plus an idempotent recovery command
