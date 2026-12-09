# Design

## Context

Wave A (`add-agent-runtime-core`, `add-cli-agent-providers`) delivers the event-sourced `AgentSession` runtime (including `ProposalAdmissionState`, `TurnOutcome.structured_output`, `effective_working_dir`, and `last_committed_sequence` watermarks) and streaming `claude`/`codex` CLI providers. Meanwhile, the classification and scoring campaign (`score-resources-from-facts`, `add-rego-classifier-tier`, `add-rule-views`) equips `pkgs/server` with the unified resource read model (`Outline`, `Part`, `Subject::Bound|Unbound`, `Fact`, `Finding` with optional ranges, exact `@numerics.Decimal` `Rubric` scores) and workspace rule plans (`pkgs/okf/packs`, bounded suite/fixture loaders, and `ADMIT-1` budgets).

This design covers Change 3 (`add-agent-authoring-actions`) of Wave B: turning Mission Control's domain knowledge and validators into first-class `AgentAction` recipes with bounded pure context packing, coherent workspace-overlay verification, and physically contained, lockfile-coordinated, crash-recoverable single-file proposal application.

## Goals / Non-Goals

**Goals:**
- Keep context packing, structured proposal decoding (bounded by bytes and depth), and coherent before/after overlay verification pure and four-target (`pkgs/server/core`).
- Bind every `ReadOnly` proposal to a server-owned **pre-turn** raw-byte base snapshot (admitting only losslessly decoded UTF-8 text) and to an explicit action-authorized physical destination resolved inside the writable workspace root (never `.git/`, symlinks escaping the root, case-folded aliases, or mounted external paths).
- Make verification an explicit replayable admission precondition (`ProposalAdmissionState::Eligible`) checked inside the serialized apply decision before any file write occurs, returning typed `ApplyAgentProposalReply` outcomes over the hub.
- Scope v1 `ReadOnly` apply to **single-file atomic apply** coordinated by a workspace lockfile across participating Mission Control instances, with `ProposalApplyStarted` -> atomic temp-file rename -> `ProposalApplied` idempotent crash recovery.
- Reuse the exact Wave B/C pure scoring, rule-plan, and bounded Rego test-suite pipeline—never reporting `NoTests`, `SkippedOnly`, `BudgetTruncated`, or unimplemented SHACL data-graph conformance as a verified pass.

**Non-Goals:**
- Multi-file transactional apply (deferred past v1 so every apply has one unambiguous atomic rename and crash-recovery invariant).
- Full SHACL data-graph conformance evaluation (`pkgs/rdf` projects vocabulary/constraint terms and `pkgs/server/core/dictionary.mbt` audits prose terminology; v1 explicitly reports `ShaclConformanceNotEvaluated`).
- Rabbita Web/Desktop UI components (`add-agent-web-ui`).
- Auto-committing git changes or merging isolated worktrees without user review.

## Decisions

Follow one worked journey: a user runs `ResolveFindings` targeting finding #1 (a `2.5`-point EARS deduction on Part 1 of a two-part specification whose parts score `90` and `95`, document mean `92.5`). Before launching the turn, the server resolves the target's physical path inside the workspace root, validates lossless UTF-8, freezes the pre-turn raw-byte fingerprint and workspace read snapshot, and packs the failing part range, rubric weights, and single-file JSON output schema within the serialized UTF-8 byte budget. The provider runs in `ReadOnly` mode and returns `TurnOutcome.structured_output`. Mission Control parses the single-file proposal (enforcing byte/depth limits), overlays it onto the pre-turn workspace snapshot, runs the exact Wave B/C rule-plan + resource-view + scoring pipeline (`92.5 -> 93.75`, exact `delta = 1.25`), commits `VerificationAttached(turn_id, proposal_id, Eligible)`, and waits for `apply_agent_proposal`. On apply, the server acquires the workspace lockfile, verifies `Eligible` status, physical path containment, and raw-byte base fingerprint, commits `ProposalApplyStarted`, atomically renames the temp file into place, commits `ProposalApplied`, and returns `ApplyAgentProposalReply::Applied` (triggering workspace/dictionary/scorecard/Rules cache invalidation).

### AUTH-1. Pure bounded `ContextPacket` assembly and server-resolvable targets

Each concrete `AgentAction` implements pure `pack_context` in `pkgs/server/core/agent_actions.mbt`:

| Action | Bound Target (`AgentActionTarget`) | Authorized Write Scope | Packed Context | Default Policy |
| --- | --- | --- | --- | --- |
| `AuthorDocument` | Writable workspace `DocumentPath` / `ResourceId` / `PartRange` (never mounted external files) | Bound document path only (or new document inside workspace tree) | Outline, frontmatter, target text, OKF profile + EARS rules, current findings & rubric | `ReadOnly` |
| `AuthorDataDictionary` | Editable workspace `DictionaryTarget` (dictionary file or named graph) | Bound dictionary file only | Named graphs, SKOS concepts, prefixes, constraint projections, prose audit findings | `ReadOnly` |
| `AuthorRegoRule` | Editable workspace `RulePackTarget` (policy root or bundle pack/Rego file; never built-in/gate read-only entries) | Bound rule pack or Rego policy file only | Active rule-plan layers, fact/classifier vocabulary, Rego v1 schema & sample rule | `ReadOnly` |
| `ResolveFindings` | One or more `FindingRef` (`workspace_id`, `document_path`, `document_fingerprint`, `rule_id`, `part_id_or_ordinal`, `occurrence_index`) | Bound document path only | Exact failing `Part` ranges + surrounding outline, finding messages/points, rubric formula, EARS/pack constraints | `ReadOnly` |

- **Deterministic UTF-8 byte budget:** `pack_context` measures serialized UTF-8 bytes handed to the provider against a fixed budget (default 64 KiB):
  - Optional surrounding context is truncated deterministically first, recording explicit `omitted_sections` metadata in `ContextPacket`.
  - If the **required** bound target (e.g. a single oversized document or finding excerpt) alone exceeds the serialized UTF-8 byte budget, `pack_context` refuses deterministically with `ContextBudgetExceeded(required_bytes, budget_bytes)` on all four targets rather than silently dropping required input.
- **Structured output extraction & bounds:**
  - `ReadOnly` authoring turns pass a single-file proposal JSON Schema (`{ path, content, summary }`) to Claude (`--json-schema`) and Codex (`--output-schema <temp_file>` materialized inside a private per-turn temp directory cleaned up after the turn).
  - Extraction reads `TurnOutcome.structured_output` first, falling back to a single fenced `json` block in `answer` only when `structured_output` is `None`.
  - Enforces strict pre-diff/pre-persist bounds: max payload bytes (`1 MiB`), max JSON nesting depth (`16`), max 1 file edit in v1, and non-empty valid UTF-8 content. Any schema mismatch, multiple edits, or cap overflow records a typed `ProposalParseFailed` diagnostic and produces zero applyable edits.

### AUTH-2. Coherent workspace-overlay verification and honest domain checks

#### Authoring verification flow

```mermaid
flowchart LR
  Pre[Freeze Pre-Turn Workspace Snapshot + Raw-Byte Fingerprints] --> Run[Provider Turn]
  Run --> Mode{MutationPolicy}
  Mode -->|ReadOnly| Parse[Extract & Bound Single-File Proposal]
  Mode -->|WorkspaceWrite / Worktree| Manifest[Pre/Post Manifest Diff on effective_working_dir]
  Parse --> Overlay[Overlay Proposal on Frozen Pre-Turn Workspace]
  Manifest --> DiskSnap[Snapshot Updated effective_working_dir]
  Overlay --> Verify[Pure Action Verifier]
  DiskSnap --> Verify
  Verify --> DocV[Wave B/C RulePlan + ResourceView + Rubric ScoreDelta]
  Verify --> DictV[RDF Parse + Vocab Projection + Prose Audit + ShaclConformanceNotEvaluated]
  Verify --> RegoV[Wave B/C Admission + Bounded Sibling Suite Loader]
  DocV --> Ev[VerificationAttached (turn_id, proposal_id, AdmissionState)]
  DictV --> Ev
  RegoV --> Ev
```

- **Coherent before/after overlay (`AuthorDocument` & `ResolveFindings`):** Evaluate both `before` (frozen pre-turn workspace snapshot) and `after` (the proposal overlaid on that exact snapshot, including when an edit modifies a rule pack or bundle `index.md`) through the shared pure Wave B/C rule-plan, resource-view, validation, and scoring pipeline. Match moved findings by `(rule_id, subject_key, quote_or_message)` rather than raw line number, and report unscored endpoints or changed rule-plan dependencies explicitly.
- **Bounded Rego verification (`AuthorRegoRule`):** Reuse `pkgs/okf/packs` + `add-rule-views` admission limits (`ADMIT-1`), sibling test-suite discovery, and aggregate evaluation budgets. Preserve `Passed`, `NoTests`, `SkippedOnly`, `SuiteError`, `BudgetTruncated`, and `PlanRefusal` verbatim—`NoTests`, `SkippedOnly`, and `BudgetTruncated` NEVER report as a verified full test pass (blocking apply on `SuiteError`, `PlanRefusal`, or compile failure, and surfacing `PassedWithWarnings` with explicit status for `NoTests`/`SkippedOnly`).
- **Honest Data Dictionary verification (`AuthorDataDictionary`):** Run `pkgs/rdf` Turtle/JSON-LD parsing, `pkgs/rdf` SKOS/SHACL vocabulary/constraint projection diagnostics, and `pkgs/server/core/dictionary.mbt` prose terminology audit. Always emit an explicit `ShaclConformanceNotEvaluated` informational check so users are never misled into assuming full SHACL data-graph validation ran.
- **Pre/post manifest diffing for `WorkspaceWrite` / `IsolatedWorktree`:** Capture a pre-turn file manifest (paths + byte digests of tracked and non-ignored untracked files) of the verified `effective_working_dir` before launch, and diff against the post-turn manifest (catching untracked files, edits, deletions, and renames while ignoring pre-existing dirty files untouched by the turn). Label shared-checkout diffs as `"observed workspace changes"`.

### AUTH-3. Physical containment, pre-turn raw-byte fingerprints, workspace lockfile, and single-file atomic apply

1. **Pre-turn base snapshot:** Before launching a `ReadOnly` authoring turn, the server resolves the authorized target file's physical `real_path` inside the workspace root's `real_path`, reads its raw bytes, refuses non-UTF-8 files (never hashing lossy replacement characters), and records `base_fingerprint` (raw-byte `fnv1a64` + length) on the session turn/proposal.
2. **Pure lexical + server physical containment:**
   - Pure (`pkgs/server/core`): reject `..`, drive letters, UNC paths, NUL bytes, `.git/` control files, and case-folded alias collisions.
   - Server (`pkgs/server`): resolve the workspace root and every parent directory via `real_path`, verify containment inside both the workspace root and the action's authorized write scope, and re-verify physical parent identity immediately before writing so parent symlink swaps between validation and commit are refused (`ApplyAgentProposalReply::OutOfScope`).
3. **Serialized lockfile & verification admission:**
   - Acquire a workspace-scoped advisory lockfile (`<workspace-lock>` coordinated across participating Mission Control instances, reusing the file-locking primitive of `pkgs/server/files.mbt`) plus the session `DeciderActor` gate.
   - Verify `ProposalAdmissionState == Eligible` (refusing `PendingVerification`, `BlockedByVerification`, `Applied`, `Stale`, or content-digest mismatch with typed `ApplyAgentProposalReply` variants—never plain text hub refusals!).
   - Verify caller-supplied `expected_fingerprint` matches the server-recorded `base_fingerprint` AND re-read the target file's current raw-byte fingerprint immediately before atomic rename; mismatch returns `ApplyAgentProposalReply::StaleConflict`.
   - *Explicit external-writer guarantee:* Participating Mission Control instances serialize cleanly through the workspace lockfile; for unrelated external editors outside Mission Control, the final pre-rename fingerprint check narrows the race window to the atomic rename itself (explicitly documented as the OS limit without mandatory locks).
4. **Single-file atomic publication & crash recovery:**
   - Commit `ProposalApplyStarted(turn_id, proposal_id, target_path, content_digest)` on the session stream, stage the proposed bytes in a sibling temporary file in the target's verified physical directory, atomically rename into place, and commit `ProposalApplied(turn_id, proposal_id, applied_fingerprint)`.
   - If the server crashes between atomic rename and committing `ProposalApplied`, replaying `ProposalApplyStarted` checks the target file's raw-byte digest on recovery/retry: if it already matches `content_digest`, recovery finalizes `ProposalApplied` idempotently without re-writing the file, guaranteeing at most one logical application.
5. **Post-apply cache invalidation:** Successful `ProposalApplied` emits a workspace refresh event covering documents, dictionary, scorecards, and **all cached `read_rule_plan` scopes** for that workspace.

### AUTH-4. Backward-compatible Wave A contract extensions

- Extend `StartAgentSessionRequest` with optional `action : ActionId?` and `target : AgentActionTarget?` fields; decoding a Wave A request without them defaults cleanly to `General` + `Workspace`.
- Extend `pkgs/contracts` with `agent actions` and `agent apply` CLI paths (`mission-control.agent.actions`, `mission-control.agent.apply`), `list_agent_actions`, `apply_agent_proposal`, typed `ApplyAgentProposalReply`, and `(turn_id, proposal_id)`-scoped `VerificationAttached`, `ProposalApplyStarted`, and `ProposalApplied` event DTOs.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An unrelated external editor writes the file during the final atomic rename window | Re-check raw-byte fingerprint immediately before rename under the workspace lockfile and document that external-editor races outside participating Mission Control instances cannot be prevented without OS mandatory locks. |
| A provider omits `structured_output` or emits malformed JSON in `ReadOnly` mode | Fall back once to a bounded fenced `json` parser; on failure retain the raw transcript answer and record `ProposalParseFailed` with zero applyable edits. |
| Editing a rule pack or bundle `index.md` changes the rule plan for the whole workspace | Overlay the edit on the frozen pre-turn snapshot so verification evaluates the coherent post-edit plan, and invalidate all cached Rules scopes on apply. |

## Migration Plan

Additive change built on Wave A and Classification/Scoring Wave B/C. Existing Wave A `StartAgentSessionRequest` payloads and `General` session event logs decode and replay unchanged with default `General` action semantics.
