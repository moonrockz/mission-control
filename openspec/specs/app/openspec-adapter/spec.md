# app/openspec-adapter Specification

## Purpose
Parse live OpenSpec changes and main specifications from a workspace into canonical intent projections and surface them in the server RPC and web UI.

## Requirements

### Requirement: OpenSpec adapter implements canonical IntentAdapter
The server SHALL provide an `OpenSpecIntentAdapter` implementing `@intent.IntentAdapter` with adapter identifier `openspec` that maps workspace OpenSpec documents into a canonical `IntentProjection`.

#### Scenario: Active OpenSpec change parsed into reading packet
- **WHEN** `OpenSpecIntentAdapter` projects `openspec/changes/add-audit/proposal.md`, `design.md`, `specs/audit/spec.md`, and `tasks.md`
- **THEN** the projection contains one `IntentItem` with slug `add-audit`, canonical reading packet documents in role order, `specs/audit/spec.md` as a requirements specification with the baseline `Proposed`, parsed requirements, and parsed checklist task progress

#### Scenario: Archived changes excluded from active items
- **WHEN** `openspec/changes/archive/2026-12-05-old/proposal.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` omits archived change directories from active `IntentItem`s

#### Scenario: Main specs collected separately
- **WHEN** `openspec/specs/cli/version/spec.md` is present in the workspace document set
- **THEN** `OpenSpecIntentAdapter` collects it as a requirements specification with the baseline `Current` in `IntentProjection::specs`

### Requirement: Symlink-confined OpenSpec workspace traversal
WHEN the server inspects a workspace for OpenSpec intent, the server SHALL traverse `openspec/changes/` and `openspec/specs/` through pure `Inquiry` steps and SHALL refuse to read any directory or file whose canonical real path escapes the workspace root.

#### Scenario: Symlink escape skipped with diagnostic
- **WHEN** a file inside `openspec/changes/escape/proposal.md` resolves outside the workspace root
- **THEN** the server skips reading the escaped file and records a parse diagnostic in the returned `WorkspaceIntent`

### Requirement: Live workspace intent RPC
WHEN a client invokes `list_workspace_intent` with a valid `WorkspaceRef`, the server SHALL inspect the target workspace across all registered intent adapters (`openspec` and `superpowers`) under strict symlink confinement and SHALL return a `WorkspaceIntent` reply containing its live items, main specs, and diagnostics.

#### Scenario: Unknown workspace refused
- **WHEN** a client invokes `list_workspace_intent` for an unknown project or workspace ID
- **THEN** the server refuses the call with a human-readable message

#### Scenario: OpenSpec and Superpowers items composed deterministically
- **WHEN** a workspace contains both `openspec/changes/add-audit/proposal.md` and `docs/superpowers/specs/2026-12-10-alerts-design.md`
- **THEN** `list_workspace_intent` returns both canonical items sorted deterministically by `IntentId` with their respective adapter identifiers

### Requirement: Live OpenSpec display in web UI
WHEN the active workspace has live OpenSpec changes returned by `list_workspace_intent`, the UI SHALL display those live changes, stages, reading packet documents, and task counts in Plan, Build, and Review.

#### Scenario: Real OpenSpec change visible in Plan and Review
- **WHEN** a user opens a workspace containing `openspec/changes/add-live-audit/`
- **THEN** the Plan perspective lists the live change title and the Review perspective renders its live reading packet documents

### Requirement: OpenSpec adapter reads the OpenSpec projection
The OpenSpec adapter SHALL make the requirements of a spec delta and of a main specification, and the task items of a task list, from the structured view that the OpenSpec profile gives for the resource view of the document. The server SHALL have no parser of its own for the requirements, the scenarios or the tasks of an OpenSpec document.

#### Scenario: Section heading in lower case
- **WHEN** a spec delta has the heading `## added requirements` and then `### Requirement: Score floor`
- **THEN** the document has one requirement with the change `Added` and the title `Score floor`

#### Scenario: Requirement heading in a code block
- **WHEN** a spec delta has a fenced code block with the line `### Requirement: Example`
- **THEN** the document has no requirement with the title `Example`

#### Scenario: Requirement heading without a name
- **WHEN** a spec delta has the heading `### Requirement:` with no name
- **THEN** the document has no requirement for that heading

#### Scenario: Requirement fact of a workspace pack
- **WHEN** a classifier of a rule pack of the workspace gives a section of a spec delta the facts `type: Requirement` and `name: Extra`
- **THEN** the document has no requirement with the title `Extra`

### Requirement: OpenSpec adapter views from text snapshots
The OpenSpec adapter SHALL use the view that the request made from the text snapshot of a document. WHEN the request has no such view, the OpenSpec adapter SHALL make the view from that text snapshot with the pure view function of the server and a prepared context. The OpenSpec adapter SHALL read no file and SHALL NOT call the command `read_resource_view`. The prepared context SHALL have the classifiers of the rule plan of the bundle of the document and the host limits for Rego classifiers.

#### Scenario: File that changes after the snapshot
- **WHEN** the server collects the text of a spec delta that has the requirement `Score floor`, and the file loses that requirement before the projection runs
- **THEN** the document of the projection has the requirement `Score floor`

#### Scenario: One evaluation for each document in a scoring request
- **WHEN** a request projects the intent of a workspace and scores its live items, and a Rego classifier of a rule pack of the workspace that counts its evaluations applies to a spec delta
- **THEN** the classifier runs one time for that spec delta in that request, and the projection and the scorecard read the same view

#### Scenario: Rego classifier of a workspace pack at a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs as many steps for a spec delta as the host limit for one classifier
- **THEN** the projection has no `ParseProblem` diagnostic for that document

#### Scenario: Rego classifier of a workspace pack above a host limit
- **WHEN** an evaluation of a Rego classifier of a rule pack of the workspace needs one step more for a spec delta than the host limit for one classifier
- **THEN** the document has its requirements, and the projection has one `ParseProblem` diagnostic for the document that names the classifier and the host limit

### Requirement: Requirement text from the OpenSpec projection
The OpenSpec adapter SHALL give each requirement its text from the structured view, with each line break and the white space around it replaced by one space.

#### Scenario: Text on two lines
- **WHEN** the text of a requirement has the line `WHEN a score is below the floor,` and the line `the gate SHALL fail.`
- **THEN** the text of the requirement is `WHEN a score is below the floor, the gate SHALL fail.`

### Requirement: Scenario clauses from the OpenSpec projection
The OpenSpec adapter SHALL give each scenario its title, the text of its WHEN clauses and the text of its THEN clauses from the structured view. WHEN a scenario has more than one clause of one kind, the OpenSpec adapter SHALL join the texts of those clauses with the word `AND` between them.

#### Scenario: AND clause
- **WHEN** a scenario has `- **WHEN** a score is 80` and then `- **AND** the floor is 90`
- **THEN** the WHEN text of the scenario is `a score is 80 AND the floor is 90`

#### Scenario: GIVEN clause
- **WHEN** a scenario has `- **GIVEN** a gate with a floor` and then `- **THEN** the gate fails`
- **THEN** the WHEN text of the scenario is `a gate with a floor`

#### Scenario: Keyword that is not bold
- **WHEN** a scenario has the item `- WHEN a score is 80` with no `**` marks
- **THEN** the WHEN text of the scenario is empty

### Requirement: Task items from the OpenSpec projection
The OpenSpec adapter SHALL give one task item for each task of the structured view that has a text, in the order of the text of the task list. The task item SHALL have the number of the task as its code, or an empty code when the task has no number, the text of the task as its label, and the done flag of the task.

#### Scenario: Star mark
- **WHEN** a task list has the line `* [x] 2.1 Add the module`
- **THEN** the document has a task item with the code `2.1`, the label `Add the module` and the completed flag

#### Scenario: Mark that is not a letter x
- **WHEN** a task list has the line `- [~] 2.2 Wait for the review`
- **THEN** the document has a task item with the code `2.2` that is not completed

#### Scenario: First word that is not a task number
- **WHEN** a task list has the line `- [ ] 1. Write the docs`
- **THEN** the document has a task item with an empty code and the label `1. Write the docs`

### Requirement: Empty spec delta diagnostic
IF a spec delta has no requirement, no rename and no incomplete rename in its structured view, THEN the OpenSpec adapter SHALL record a diagnostic of the kind `EmptySpec` for the document.

#### Scenario: Delta with only renames
- **WHEN** a spec delta has only a `RENAMED Requirements` section with `- FROM: Legacy export` and `- TO: New export`
- **THEN** the projection has no `EmptySpec` diagnostic for that document

#### Scenario: Delta with no content
- **WHEN** a spec delta has only the heading `## ADDED Requirements`
- **THEN** the projection has one `EmptySpec` diagnostic for that document

### Requirement: Classifier problems as diagnostics
IF the resource view of an OpenSpec document has a fact with the key `classifier-problem` about the full resource, THEN the OpenSpec adapter SHALL record one diagnostic of the kind `ParseProblem` for the document for each origin of that fact that is not the resource itself, with the value of the fact as its message. The OpenSpec adapter SHALL record that diagnostic with no test of the trust of a rule layer and with no test of the settings of the rule `rego-classifier-failed`.

#### Scenario: Rename classifier that fails
- **WHEN** the classifier `openspec-renames` fails for a spec delta that has the requirement `Score floor`
- **THEN** the document has the requirement `Score floor`, and the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Frontmatter field with the key
- **WHEN** a main specification has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the document has no `ParseProblem` diagnostic

#### Scenario: Frontmatter field equal to a failure
- **WHEN** the classifier `openspec-renames` fails for a spec delta, and the frontmatter of that document has the field `classifier-problem` with the same value as the problem
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

#### Scenario: Policy root that turns off the finding
- **WHEN** the policy root of the workspace turns off the rule `rego-classifier-failed`, and the classifier `openspec-renames` fails for a spec delta
- **THEN** the projection has one `ParseProblem` diagnostic for the document that names `openspec-renames`

### Requirement: Changes of requirements
The OpenSpec adapter SHALL give each requirement of a delta section with the operation `ADDED`, `MODIFIED` or `REMOVED` the change `Added`, `Modified` or `Removed`. The OpenSpec adapter SHALL give no change to a requirement of a main specification, to a requirement of a spec delta that is in no delta section, and to a requirement heading in a `RENAMED Requirements` section.

#### Scenario: Modified requirement
- **WHEN** a spec delta has `### Requirement: Score floor` in the section `## MODIFIED Requirements`
- **THEN** the requirement `Score floor` has the change `Modified`

#### Scenario: Requirement heading in a rename section
- **WHEN** a spec delta has `### Requirement: Score floor` in the section `## RENAMED Requirements`
- **THEN** the requirement `Score floor` has no change

#### Scenario: Requirement before the first delta section
- **WHEN** a spec delta has `### Requirement: Score floor` before its first heading of level 2
- **THEN** the requirement `Score floor` has no change

#### Scenario: Requirement of a main specification
- **WHEN** the main specification `openspec/specs/app/gates/spec.md` has `### Requirement: Score floor`
- **THEN** the requirement `Score floor` has no change

### Requirement: Renamed requirements from rename lines
The OpenSpec adapter SHALL give one requirement for each complete rename that the structured view has for a `RENAMED Requirements` section. That requirement SHALL have the title of the `TO:` line, the change `Renamed` with the title of the `FROM:` line as the earlier title, no text and no scenario. The OpenSpec adapter SHALL give the requirements of a document in the order of their lines. The OpenSpec adapter SHALL give no requirement for an incomplete rename.

#### Scenario: One rename
- **WHEN** a spec delta has `## RENAMED Requirements`, then `- FROM: ### Requirement: Minimum score` and `- TO: ### Requirement: Score floor`
- **THEN** the document has one requirement with the title `Score floor`, the change `Renamed` and the earlier title `Minimum score`

#### Scenario: Rename and a modified requirement
- **WHEN** a spec delta has `### Requirement: Gate report` in `## MODIFIED Requirements`, and then the rename of `Minimum score` to `Score floor` in `## RENAMED Requirements`
- **THEN** the document has the requirement `Gate report` with the change `Modified`, and then the requirement `Score floor` with the change `Renamed`

#### Scenario: Rename with no TO line
- **WHEN** a `RENAMED Requirements` section has the line `- FROM: ### Requirement: Minimum score` and no `TO:` line
- **THEN** the document has no requirement for that line

### Requirement: Missing artifact diagnostic of a requirements specification
WHEN the server writes a diagnostic of the kind `MissingArtifact` for the role of a requirements specification, the server SHALL write the kind text `missing_artifact:Requirements specification (proposed)` for the baseline `Proposed`, and `missing_artifact:Requirements specification (current)` for the baseline `Current`.

#### Scenario: Missing proposed specification
- **WHEN** a projection has a `MissingArtifact` diagnostic for the role of a requirements specification with the baseline `Proposed`
- **THEN** the kind of the diagnostic in the reply is `missing_artifact:Requirements specification (proposed)`

#### Scenario: Missing design
- **WHEN** a projection has a `MissingArtifact` diagnostic for the role `Design`
- **THEN** the kind of the diagnostic in the reply is `missing_artifact:Design`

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

### Requirement: HTML design in a reading packet
WHEN a live OpenSpec change contains `design.html` as its only design, the adapter SHALL expose it as the Design document with its media type and revision and retain the usual role order, task progress and requirement results. WHEN both design formats exist, the adapter SHALL use the schema's declared format or prefer `design.md` if none is declared and expose the other format as a related file.

#### Scenario: Standalone design
- **WHEN** a change contains `proposal.md`, `design.html`, a proposed specification and `tasks.md`
- **THEN** Review has one Design entry, the HTML source is available and there is no missing design diagnostic

#### Scenario: Two design files
- **WHEN** the schema selects `design.md` and the folder also contains `design.html`
- **THEN** the Markdown design owns the role and the HTML alternative appears once as a related file

### Requirement: Revision-bound review attachments
WHEN a proposal or design references a local HTML page, image or supported page asset, the server SHALL resolve the reference relative to its referring file within the same authorized change snapshot and expose the media type, path, fingerprint and owning document. The server SHALL keep supporting files out of task progress, required document counts, read obligations and score denominators.

#### Scenario: Linked prototype and captures
- **WHEN** both Markdown documents refer to `mockups/index.html` and seven distinct PNG files in one change
- **THEN** both can open the same prototype and images, and those eight attachments create no additional packet requirements

#### Scenario: Nested asset
- **WHEN** `mockups/index.html` references `images/overview.png`
- **THEN** the resource belongs to `mockups/images/overview.png` at the selected revision

### Requirement: Unavailable review asset
IF an attachment is outside the authorized change, exceeds the configured limits, has an unsupported type, is missing or cannot be read at the selected revision, THEN the server SHALL return a reason for that reference and keep the rest of the packet available without substituting another revision.

#### Scenario: Earlier revision
- **WHEN** a reviewer opens an older proposal and only the current workspace has the requested image
- **THEN** the server reports the missing image for the older revision and returns no current image bytes

#### Scenario: Out-of-scope file
- **WHEN** a local reference resolves outside the authorized change
- **THEN** the server refuses that reference and the remaining proposal text is available

#### Scenario: Asset changed after selection
- **WHEN** a live page still has the same text but a local style sheet has changed since the reviewer selected the page
- **THEN** the server refuses the changed bytes for the existing reference and offers a new snapshot

#### Scenario: Link to a different change
- **WHEN** a page links to an asset in another change in the same workspace through a file system link
- **THEN** the server returns no bytes for that asset and keeps the other references available

#### Scenario: Dependency limit
- **WHEN** the total size of a page and its assets exceeds the limit of the host
- **THEN** the server identifies the limit and stops the load without dropping the referring document
