# Design

## Context

See `proposal.md` for motivation and the delta specs under `specs/` for normative requirements.

Four existing mechanisms supply the base state and constraints:

- `pkgs/server/agents.mbt` commits `RecordProvenance(provenance=initial_provenance)` on every hosted session start, and records resumed provenance on follow-up turns only when `external_handle` is `Some(_)` (`pkgs/server/agents.mbt:2533`). `SessionSummaryView` (`pkgs/agents/core/projections.mbt:251`) ignores `ProvenanceRecorded`, `session_event_to_wire` (`pkgs/server/agents.mbt:314`) omits `ProvenanceRecorded`, `AgentsState::upsert_session_summary` (`apps/web/state/agents.mbt:621`) ignores equal-watermark updates, and `pkgs/agents/core/codec.mbt:1435` accepts multi-key `context_preparation` objects.
- `pkgs/server/agents_authoring.mbt:270` maps `ProductForm(_)` to `SubjectRef::Workspace(workspace_id~)` so neither the full start target nor the evidence packet is stored in `SubjectRef`. Note that `pkgs/contracts/app/form_assist.mbt:470` derives create `placement.bundle_dir` from `draft.title`, `ProductResourceKind` has three variants (`Product`, `Suite`, `Component`), and `UpdateProductPatch` carries `bundle_label` and `document_path` (no `resource_id`), where ordinary products share conventional filenames such as `product.md`.
- `pkgs/server/agent_orientation.mbt` builds `workflow`, `tools`, and `guidance` sections before branching on `action_id == "assist-form"` at line 132. Also note that `openspec/changes/improve-agent-sessions/` (merged in `#196`) adds `Hosted session orientation` requiring workflow and project guidance for hosted turns, so archiving it before aligning this spec requires modifying `Hosted session orientation` directly to distinguish `assist-form`.
- `apps/web/agents/composer.mbt` implements `Custom…` model entry, exact model-effort matching (`AgentsState::efforts` at `apps/web/state/agents.mbt:2734`), keyboard/IME submit, and `provider_mark`. In Products Studio (`apps/web/products/studio.mbt:465`), the Assist panel and form body (which renders inline suggestion controls at line 700+) are siblings, and document-level `Escape` priority is owned by `apps/web/state/shortcuts.mbt:195`. Semantic theme tokens emitted by `apps/web/theme/theme.mbt:714` use `--rui-*` (`--rui-foreground`, `--rui-muted-foreground`, `--rui-card`, `--rui-secondary`, `--rui-border`, `--rui-accent`) and `--mc-*` (`--mc-brand-fg`, `--mc-brand-surface`, `--mc-good-fg`, `--mc-good-surface`, `--mc-wait-fg`, `--mc-wait-surface`).
- Sibling branch `feat/home-today-mockup-alignment` (`align-home-today`) owns `apps/web/home/`, `apps/web/chrome/`, and splits `docs/guides/web-ui.md` into focused guides including `docs/guides/agent-sessions.md` and `docs/guides/products.md`.

## Goals / Non-Goals

**Goals:**

- Surface latest committed, reasoning-free `SessionProvenance` in `AgentSessionSummaryDto`, `AgentSessionDetailDto`, live events, and both the Sessions list and transcript header with backward-compatible wire and disk codecs.
- Enforce strict single-key decoding for `context_preparation` on disk and on the wire.
- Record privacy-safe `SessionTargetLabel` values for `assist-form` sessions across `Product`, `Suite`, and `Component` without ever persisting unsaved create titles, placement inputs, or draft fields.
- Scope `AgentOrientation` for `assist-form` cleanly under whole-section UTF-8 budgeting without contradicting archived `Hosted session orientation`.
- Bring Products Studio `Assist form` controls to parity with the Agents composer, including exact effort matching, reducer-level single-submit guarding, and global-priority `Escape` dismissal across both panel and inline suggestion controls.

**Non-Goals:**

- Storing `ProductFormTarget` or user draft text in `SubjectRef` or `SessionStarted`.
- Treating badge presentation hygiene (omitting raw `proof_ref` strings from visible UI text) as a wire confidentiality boundary; wire confidentiality applies to private reasoning text and `restricted_evidence_refs`, which never enter `AgentSessionProvenanceDto`.
- Changing CLI JSONL `v: "0.1.0"` output (`AgentSessionSummaryDto::cli_json`).
- Editing `apps/web/home/`, `apps/web/chrome/`, or `openspec/changes/align-home-today/`.

## Decisions

### Session identity and provenance flow

```mermaid
flowchart LR
  Start["start_agent_session / send_agent_turn"] --> Core["pkgs/agents/core: SessionStarted(+target_label) & ProvenanceRecorded"]
  Core --> View["SessionSummaryView (latest provenance + target_label)"]
  Core --> WireEv["Live ProvenanceRecorded event"]
  View --> Dto["AgentSessionSummaryDto (+provenance: AgentSessionProvenanceDto?)"]
  WireEv --> State["AgentsState (live update + equal-watermark merge)"]
  Dto --> State
  State --> List["Sessions list (target_label + model + context badge)"]
  State --> Header["Transcript header (model + context badge)"]
  Start --> Orient["AgentOrientation::packet (whole-section UTF-8 budget)"]
```

### WIRE-1. Optional `AgentSessionProvenanceDto` and live `ProvenanceRecorded` event

**Decision:**

1. Add `AgentContextPreparationDto` (`FreshContext(proof_ref~ : String)`, `InheritedContext(parent_session~ : String?)`, `UnknownContext`) and `AgentSessionProvenanceDto` (`model_id : String?`, `context_preparation : AgentContextPreparationDto`, `supervisor : String?`) in `pkgs/contracts/app/agents.mbt`.
   - Decode `AgentContextPreparationDto` with `single_case` (strictly one constructor key; no `"kind"` or `"type"` discriminator) and reject blank, whitespace-padded, control-character, or > 256-character `proof_ref` values.
   - Zero fields exist for private reasoning text (`ReasoningChunkRecorded`) or `restricted_evidence_refs`.
2. Add `provenance : AgentSessionProvenanceDto?` to `AgentSessionSummaryDto`, decoding missing or `null` `"provenance"` as `None`. Keep `AgentSessionSummaryDto::cli_json` unchanged so CLI JSONL `v: "0.1.0"` stays backward-compatible.
3. Add `ProvenanceRecorded(provenance~ : AgentSessionProvenanceDto)` to `AgentSessionEventPayload` so live streams push model/context changes immediately to subscribed clients.
4. Update all `AgentSessionSummaryDto` struct literals across `pkgs/contracts/app`, `pkgs/server`, `apps/web`, `apps/cli`, `tests/agents-laws`, `tests/agents-acceptance`, and `tests/web-laws`.

**Why:** Keeps list, search, and transcript views synchronized in real time across clients without per-row detail fetches, preserves legacy wire/CLI compatibility, and maintains `GOV-1` reasoning-free guarantees.

**Alternatives considered:** Omitting live `ProvenanceRecorded` events was rejected because background live events advance `last_committed_sequence` and cause stale model rows when client B submits a resumed turn with a different model.

### CORE-1. Strict disk decoding, `SessionTargetLabel`, and `SessionSummaryView` folding

**Decision:**

1. Tighten `decode_context_preparation` in `pkgs/agents/core/codec.mbt:1435` to require strictly `cobj.length() == 1` before matching `"FreshContext"` or `"InheritedContext"`, rejecting ambiguous multi-key objects and unknown keys instead of defaulting to `FreshContext`.
2. Add a validated smart constructor `SessionTargetLabel` in `pkgs/agents/core/identifiers.mbt`: non-empty after trim, no control characters, and maximum **80 Unicode scalar values** (`Char` count, never splitting surrogate pairs or multi-byte UTF-8 sequences).
3. Add explicit labeled field `target_label~ : SessionTargetLabel?` to `SessionCommand::StartSession` and `SessionEvent::SessionStarted` (MoonBit enum variants do not support default arguments; callers pass `target_label=None` where unused, while JSONL decoding in `pkgs/agents/core/codec.mbt` defaults missing or `null` `"target_label"` to `None` and omits the key when `None`).
4. Fold both `SessionStarted.target_label` and `ProvenanceRecorded.provenance` (replacing with latest committed provenance) into `SessionSummaryView` (`pkgs/agents/core/projections.mbt`). Keep `SubjectRef::Workspace(workspace_id~)` unchanged for `ProductForm`.

**Why:** Eliminates silent misclassification of corrupted disk provenance events, keeps existing JSONL logs replayable, and preserves the `SubjectRef` privacy boundary.

### SRV-1. Privacy-safe `target_label`, follow-up provenance, and scoped `AgentOrientation`

**Decision:**

1. **Privacy-safe `target_label` for `ProductForm` (`pkgs/server/agents_authoring.mbt` + `pkgs/server/form_assist_service.mbt`):**
   - Cover all three `ProductResourceKind` variants explicitly: `Product` (`"Product"`), `Suite` (`"Product Suite"`), `Component` (`"Component"`).
   - For **`CreateForm`**: derive strictly from mode + resource kind alone (`"New Product"`, `"New Product Suite"`, `"New Component"`). Never read `draft.title`, `placement.bundle_dir`, `placement.document_path`, or any user-typed draft field into `target_label` or `SessionStarted`.
   - For **`UpdateForm`**: derive strictly from the server-verified stored baseline (`bundle_label` and stored `document_path`, never unsaved draft edits):
     - Extract the meaningful identifier: when the filename is conventional (`product.md`, `suite.md`, `component.md`, `index.md`, `readme.md`, case-insensitive), use the immediate non-generic parent folder segment (for example `alpha` from `products/alpha/product.md`), falling back to `bundle_label` when the file sits at bundle root; otherwise use the document stem/basename.
     - Format as `"Edit \{kind}: \{identity}"` when a non-empty sanitized identity exists, else `"Edit \{kind}"`, truncated safely on Unicode scalar boundaries to at most 80 chars with control characters removed.
2. **Follow-up provenance & live broadcast (`pkgs/server/agents.mbt`):**
   - On `send_agent_turn`, always commit `RecordProvenance` with the turn's resolved model (`Some(ModelDescriptor)` or `None` for provider default): use `InheritedContext(parent_session=Some(existing_sid))` when resuming an `external_handle`, and `UnknownContext` when no `external_handle` is bound (never fabricating `FreshContext` without a fresh-context proof).
   - Emit `ProvenanceRecorded(provenance~)` from `session_event_to_wire` and project `view.provenance()` + `view.target_label()` in `summary_view_to_dto`.
3. **Scoped `AgentOrientation` (`pkgs/server/agent_orientation.mbt`):**
   - Preserve whole-section UTF-8 byte budgeting (`<= 1024` orientation cap and `<= available` remaining packet budget) with zero fixed-byte assumptions.
   - For `assist-form`, keep `session`, `workspace`, `project`, `branch`, and `launch view` as budget permits, omit `workflow`, general-session `tools`, and `guidance` (`AGENTS.md` / `.agents/skills/`), and emit a concise read-only form-assist tool hint only when `ManagedMcp` or `HostedCatalog` is attached and fits within remaining budget.
   - Immediately after archiving `improve-agent-sessions` in Task 1.1, update `openspec/changes/align-agent-surfaces-and-provenance/specs/app/agents/spec.md` to `MODIFIED` `Hosted session orientation` so archived specs have one consistent requirement distinguishing `assist-form` from general/authoring hosted turns.

### UI-1. Products Studio `Assist form` parity, exact effort matching, and global Escape

**Decision:**

1. **Model & exact effort matching (`apps/web/state/form_assist.mbt`):**
   - Add `custom_model : Bool` (default `false`) and `ChooseAssistModel(String, Bool)` on `ProductFormAssistState`.
   - Mirror `AgentsState::efforts` (`apps/web/state/agents.mbt:2734`) exactly: return `provider.default_efforts` ONLY when no explicit model is selected (`!custom_model && selected_model.is_empty()`); return `m.efforts` for an exact model ID match in `provider.models`; return `[]` for unknown custom model IDs. Reconcile `selected_effort` against allowed efforts on provider change, model change, custom model typing, provider list refresh, and submission.
2. **Single-submission guard (`apps/web/state/form_assist.mbt` + `apps/web/products/form_assist.mbt`):**
   - Extract one shared pure predicate `ProductFormAssistState::can_submit(self, model, draft)` enforcing `phase is AssistComposing`, `Connected`, registered workspace, read-only capable `effective_provider`, `(!custom_model || !selected_model.trim().is_empty())`, and non-empty eligible fields.
   - Enforce `can_submit` in BOTH the UI controls and the `SubmitAssistForm` reducer (preserving the existing frozen-request reconnect reconciliation path).
3. **Keyboard submit, global-priority Escape, shared provider marks, and disclosure (`apps/web/products/form_assist.mbt`, `apps/web/state/shortcuts.mbt`, `apps/web/ui/`):**
   - Add `on_keydown` on `#mc-assist-prompt` matching `apps/web/agents/composer.mbt` (`Enter`, `Ctrl+Enter`, `Cmd+Enter` when `can_submit && !shift && !alt && !is_composing && !repeat`).
   - Route `Escape` dismissal of Products Studio Assist through `Model::shortcut_action` `DismissOverlay` in `apps/web/state/shortcuts.mbt` (after higher-priority modal dialogs, diagram overlay, maximized diagnostics, settings, and open agent drawer/menus, and before lower-priority surfaces). Only dismiss when `products_authoring.assist.phase` is dismissible (`AssistComposing`, `AssistReviewing`, `AssistTerminalNotice`), never during `AssistStarting` / `AssistReconcilingStart` / `AssistRunning` / `AssistCancelling`; restore focus to the Studio Assist toggle button (`studio_assist_toggle_id`) on close.
   - Place a small shared pure `provider_mark` helper in `apps/web/ui/` (already imported by both `apps/web/agents` and `apps/web/products`) so both surfaces render identical Claude Code and OpenAI brand marks.
   - Update the Studio Assist disclosure (`apps/web/products/form_assist.mbt:183`) to state clearly that session history keeps the prompt, verified suggestion outcome, and the short resource mode/identity label (no unsaved draft fields).

### UI-2. Live-synced provenance badges on both list and transcript with real semantic tokens

**Decision:**

1. **Live & equal-watermark state consistency (`apps/web/state/agents.mbt`):**
   - Handle `ProvenanceRecorded(provenance~)` in `apply_event_to_record` (updating `summary.provenance` on both loaded transcript records and background list rows).
   - In `upsert_session_summary`, when `summary.last_committed_sequence == previous.last_committed_sequence`, merge authoritative `provenance` and `target_label` in place without reordering session list activity; continue rejecting strictly older snapshots (`<`).
   - When a background row observes a sequence gap (`ev.sequence > existing_sum.last_committed_sequence + 1L`), schedule a bounded background summary refresh without switching the active view.
2. **Dual-surface display (`apps/web/agents/transcript_view.mbt` + `apps/web/agents/sessions_drawer.mbt`):**
   - Render compact latest-committed-provenance pills—model label (`agent_model_label`) when present AND context-preparation badge (`Fresh context`, `Inherited context`, or `Unknown context`)—in **both** the transcript header (`.mc-agent-session-bar-meta`) and each session list card (`.mc-agent-session-card-meta`). Never display raw `proof_ref` strings in visible badge text.
   - Include `provenance.model_id` (and formatted model label) in session list search matching.
3. **Real semantic theme tokens (`apps/web/theme/styles/page.css`):**
   - Style provenance pills using existing tokens emitted by `apps/web/theme/theme.mbt`: `--rui-secondary` / `--rui-card` / `--rui-accent`, `--rui-foreground` / `--rui-muted-foreground`, `--rui-border`, `--mc-good-fg` / `--mc-good-surface`, `--mc-brand-fg` / `--mc-brand-surface`, and `--mc-wait-fg` / `--mc-wait-surface`.
   - Verify rendered contrast >= 4.5:1 for normal, hover, and selected-row states across all 8 theme/appearance combinations (`Moonrockz`, `Minimal`, `Warm Editorial`, `Cobalt` × `Light` and `Dark`) in Playwright.

### DOCS-1. Split-guide updates and screenshot sequencing with `align-home-today`

**Decision:**

- Do not edit `docs/guides/web-ui.md`, `apps/web/home/`, `apps/web/chrome/`, or `openspec/changes/align-home-today/`.
- Reconcile and archive `improve-agent-sessions` and `confine-rules-and-open-findings` first (Task 1.1) and immediately convert `app/agents` orientation delta to `MODIFIED` `Hosted session orientation`.
- Update `docs/guides/agent-sessions.md` and `docs/guides/products.md` and refresh screenshots after `feat/home-today-mockup-alignment` merges to `main`, verifying `mise run build:site -- --main && mise run check:site`.

## Adversarial Review Record

- **Reviewer:** Independent Codex (`gpt-6.3-astra`, reasoningEffort `high`), reviewed untracked proposal against `da60618be98f0604dcfb001edf49e0335c458637`.
- **Verdict prior to revision:** Did not hold (`F1`–`F10`: 6 P1, 4 P2).
- **Resolution plan (all 10 findings tracked as blocking closure checks in `tasks.md`):**
  - `F1` (orientation conflict + 180-byte claim) → `MODIFIED` `Hosted session orientation` after Task 1.1 archive + whole-section UTF-8 budget tests (Tasks 1.1, 2.1).
  - `F2` (create label draft privacy leak) → mode+kind only for creates + updated Studio disclosure + sentinel leak tests (Tasks 2.2, 3.2).
  - `F3` (`Suite` missing, nonexistent `resource_id`, `product.md` collisions, Unicode unit) → all 3 resource kinds, verified baseline parent/bundle disambiguation, `Char`-count <= 80 tests (Tasks 1.3, 2.2).
  - `F4` (multi-key `context_preparation` decoded as `FreshContext`) → strict single-key decoding on disk + wire + negative 4-target tests (Tasks 1.2, 1.3).
  - `F5` (stale model metadata across clients / missing handle / equal watermark) → follow-up `RecordProvenance` without handle, live `ProvenanceRecorded` wire event, equal-watermark merge + multi-client tests (Tasks 1.2, 2.2, 3.3).
  - `F6` (MoonBit enum default args & `tests/web-laws` fixtures) → explicit labeled `target_label~` + update all consumers including `tests/web-laws` (Tasks 1.2, 1.3).
  - `F7` (unknown custom model falling back to default efforts) → exact `AgentsState::efforts` parity + refresh/submit reconciliation tests (Task 3.1).
  - `F8` (duplicate `SubmitAssistForm` reducer dispatch) → shared `can_submit` guard in reducer + view + double-dispatch tests (Tasks 3.1, 3.2).
  - `F9` (`Escape` misses sibling inline suggestions + global shortcut conflict) → route through `shortcuts.mbt` `DismissOverlay` priority + focus restoration + cross-browser tests (Tasks 3.2, 3.4).
  - `F10` (undefined `--mc-surface-*` token names + missing list context badge) → use real `--rui-*`/`--mc-*` tokens + render model and context badge on both surfaces + 8-theme normal/hover/selected contrast checks (Tasks 3.3, 3.4).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Adding `provenance` to `AgentSessionSummaryDto` and `target_label~` to `StartSession` / `SessionStarted` requires updating callers across workspace packages | Update all struct literals and enum constructors across `pkgs/contracts/app`, `pkgs/agents/core`, `pkgs/server`, `apps/web`, `apps/cli`, `tests/agents-laws`, `tests/agents-acceptance`, and `tests/web-laws`, verified with `--deny-warn` across all targets. |
| Reconciling `improve-agent-sessions` (0/6 ticked) during archive requires verifying all 6 tasks were implemented in `#196` | Inspect `#196` (`f1390079`) against each checkbox in `openspec/changes/improve-agent-sessions/tasks.md` before ticking and archiving. |
| Merging before `feat/home-today-mockup-alignment` lands could cause CSS/bundle merge conflicts or miss split guides | Keep all edits strictly outside `apps/web/home/` and `apps/web/chrome/`, and run Task 4.1 (split guides + screenshots) after `feat/home-today-mockup-alignment` merges to `main`. |

## Migration Plan

1. **Backward compatibility:** Old session JSONL logs without `"target_label"` or `ProvenanceRecorded` replay with `target_label: None` and `provenance: None`. Older wire payloads omitting `"provenance"` decode with `provenance: None`. CLI JSONL `v: "0.1.0"` remains unchanged.
2. **Rollback:** Reverting the change is safe because new JSONL and RPC fields are additive and optional.
3. **OpenSpec archive ordering:** Archive `improve-agent-sessions` and `confine-rules-and-open-findings` in Task 1.1, immediately align `app/agents` orientation as `MODIFIED` `Hosted session orientation`, and archive `align-agent-surfaces-and-provenance` only after all implementation and review gates pass.
