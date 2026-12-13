## Why

Recent changes (`#193`, `#196`, `#197`, `#198`, `#199`, and `#200`) improved Agent Sessions, Products Studio `Assist form`, and review governance independently, leaving four concrete gaps across the agent surfaces:

1. **Products Studio `Assist form` fell behind the Agents composer (`#193` / `#196`).** When a provider advertises suggested models, Studio offers no `Custom…` model entry, falls back to provider default efforts for unknown models, lacks a reducer-level single-submit guard, ignores `Enter` / `Control+Enter` / `Command+Enter` submission and `Escape` dismissal, renders no Claude Code or OpenAI brand marks, and leaves `assist-form` sessions with `target_label: None` in **Agents → Sessions** (so multiple form-assist sessions look identical except for trailing ID suffixes).
2. **`AgentOrientation` (`#196`) injects general-session detours into `assist-form` turns.** On `assist-form` runs, `AgentOrientation::packet` prepends workflow, scorecard, rule-plan, dictionary, and `AGENTS.md` / `.agents/skills/` guidance onto the form-assist stdin packet even though `assist-form` already receives a deterministic read-only form evidence packet and strict JSON output contract.
3. **Committed `SessionProvenance` (`#200`) is invisible in Agents Sessions and lacks strict live/disk invariants.** Every hosted session already records `ProvenanceRecorded` on start, but `SessionSummaryView` ignores `ProvenanceRecorded`, `AgentSessionSummaryDto` carries no provenance summary, live session events omit `ProvenanceRecorded`, follow-up turns without an external handle skip `RecordProvenance`, the disk decoder does not reject multi-key `context_preparation` objects, and the Sessions UI does not display the latest committed model or context-preparation badge.
4. **Merged OpenSpec changes still sit unarchived on `main`.** `openspec/changes/improve-agent-sessions/` (merged in `#196`) and `openspec/changes/confine-rules-and-open-findings/` (merged in `#198`) remain active under `openspec/changes/`, creating spec drift against `openspec/specs/`.

## What Changes

- **Studio `Assist form` parity with the Agents composer:**
  - Add a `Custom…` model option and custom model ID input when a read-only provider advertises suggested models, match exact model effort lists (no default-effort fallback for unknown custom models), reconcile efforts on provider refresh and submission, and guard `SubmitAssistForm` in the reducer against duplicate dispatches.
  - Add keyboard submission (`Enter`, `Control+Enter`, `Command+Enter` outside IME composition, ignoring key repeat) on the Assist guidance input and route `Escape` dismissal through the global dismissal priority so it works from the prompt, review bar, and inline suggestion cards while preserving drafts and never hiding cancel controls during active turns.
  - Show the shared Claude Code and OpenAI brand marks alongside provider choices in Products Studio `Assist form`, and update the Assist disclosure text to accurately describe retained structural label metadata.
- **Privacy-preserving `target_label` for `assist-form` sessions:**
  - Add an optional, validated short `target_label` (`SessionTargetLabel`, <= 80 Unicode scalar values, no control characters) on `StartSession` / `SessionStarted` (folded into `SessionSummaryView`).
  - Derive create labels strictly from mode and resource kind (`New Product`, `New Product Suite`, `New Component`) without reading unsaved titles or placement paths, and derive edit labels strictly from the server-verified stored baseline (disambiguating conventional filenames such as `product.md` using the meaningful parent folder or bundle identity).
- **Scoped `AgentOrientation` for `assist-form`:**
  - Refine hosted session orientation so `assist-form` keeps compact launch metadata (`session`, `workspace`, `project`, `branch`, `launch view`) and a concise form-assist tool hint conditional on remaining UTF-8 byte budget while omitting workflow and general-session scorecard/dictionary/`AGENTS.md` exploration guidance.
- **Strict, live-synced, reasoning-free `SessionProvenance` projection and UI display:**
  - Tighten `decode_context_preparation` in `pkgs/agents/core/codec.mbt` and wire decoding in `pkgs/contracts/app/agents.mbt` to require strictly one constructor key and valid non-blank `proof_ref`.
  - Fold `ProvenanceRecorded` into `SessionSummaryView`, record updated provenance on follow-up turns even when no external handle exists, emit live `ProvenanceRecorded` wire events, and merge equal-watermark authoritative summaries in `AgentsState` so list, search, and transcript views stay in sync.
  - Render compact latest-committed-provenance pills (model label when present + context-preparation badge) in both the Sessions transcript header and session list using existing semantic theme tokens (`--rui-*`, `--mc-*`), verifying >= 4.5:1 contrast across normal, hover, and selected states in all 8 theme and appearance combinations (`Moonrockz`, `Minimal`, `Warm Editorial`, `Cobalt` × `Light` and `Dark`).
- **Stale merged OpenSpec change cleanup and split-guide documentation alignment:**
  - During implementation, reconcile and archive already-merged `improve-agent-sessions` and `confine-rules-and-open-findings` (leaving `align-home-today` untouched), and synchronize `Hosted session orientation` as a `MODIFIED` requirement so zero orientation contradiction remains.
  - Update the split user guides (`docs/guides/agent-sessions.md` and `docs/guides/products.md`) and capture refreshed Agents and Products screenshots after `feat/home-today-mockup-alignment` (`align-home-today`) merges to `main`.

## Out of Scope

- Authoring `#199` product capability or risk-policy fields (`components`, `availability`, `source_paths`, `risk_policy`, `risk_classification`) in Products Studio or `Assist form`.
- Promoting `list_workspace_reviews` or `list_personal_work` from `ExternalOnly` to `HostedAndExternal` in the Tool Registry.
- Modifying `apps/web/home/`, `apps/web/chrome/`, `openspec/changes/align-home-today/`, or monolithic `docs/guides/web-ui.md` (owned by the sibling `feat/home-today-mockup-alignment` work).
- Exposing private reasoning text (`ReasoningChunkRecorded`), `restricted_evidence_refs`, or raw form draft fields in `AgentSessionProvenanceDto` or `target_label`.
- Changing CLI JSONL `v: "0.1.0"` summary schemas or cutting a release.

## Capabilities

### New Capabilities

None. This change aligns and extends existing capabilities across contracts, agent server behavior, agent UI, and Products Studio.

### Modified Capabilities

- `contracts/commands`: Add optional backward-compatible `AgentSessionProvenanceDto`, strict constructor-wrapper `AgentContextPreparationDto`, live `ProvenanceRecorded` wire event payload, and privacy-preserving `AssistForm` `target_label` summaries.
- `app/agents`: Scope hosted session orientation for `assist-form` within UTF-8 byte budgets, derive privacy-safe create/edit `target_label` values across Product/Suite/Component, tighten disk union decoding, record provenance on follow-up turns without external handles, and broadcast/project latest committed provenance.
- `app/agent-ui`: Display compact latest-committed-provenance metadata (model + context-preparation badge) in both the Sessions transcript header and session list with live + equal-watermark sync and >= 4.5:1 contrast across all 8 themes and appearances.
- `app/products`: Bring Products Studio `Assist form` controls to parity with the Agents composer (`Custom…` model entry, exact model effort matching, reducer-guarded single submission, keyboard submit, global-priority `Escape` dismissal covering inline suggestions, provider brand marks, and accurate disclosure copy).

## Impact

- **Affected published modules:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/app`) — `AgentSessionProvenanceDto`, `AgentContextPreparationDto`, optional `provenance` on `AgentSessionSummaryDto`, and `ProvenanceRecorded` on `AgentSessionEventPayload` across native, JS, wasm, and wasm-gc (keeping `cli_json` unchanged).
  - `moonrockz/mission-control-agents` (`pkgs/agents/core`) — `SessionTargetLabel`, explicit `target_label~ : SessionTargetLabel?` on `StartSession` / `SessionStarted`, strict single-key `decode_context_preparation`, and `target_label` + `provenance` folding in `SessionSummaryView`.
  - `moonrockz/mission-control-server` (`pkgs/server`) — scoped `AgentOrientation` for `assist-form`, privacy-safe Product/Suite/Component `target_label` derivation, follow-up `RecordProvenance` without external handle, live `ProvenanceRecorded` event mapping, and `summary_view_to_dto` projection.
  - `moonrockz/mission-control-web` (`apps/web`) — Studio `Assist form` parity & global `Escape` routing (`apps/web/state/form_assist.mbt`, `apps/web/state/shortcuts.mbt`, `apps/web/products/form_assist.mbt`), Sessions provenance badges & live/equal-watermark sync (`apps/web/state/agents.mbt`, `apps/web/agents/transcript_view.mbt`, `apps/web/agents/sessions_drawer.mbt`), shared provider mark helper, semantic theme styling (`apps/web/theme/styles/page.css`), and rebuilt `pkgs/server/ui/bundle.mbt`.
  - `moonrockz/mission-control-cli` (`apps/cli`) — test fixture updates for the additive `provenance` field on `AgentSessionSummaryDto` (preserving CLI JSONL `v: "0.1.0"` compatibility).
- **Affected test suites:** `pkgs/contracts/app`, `pkgs/agents/core`, `pkgs/server`, `apps/web`, `apps/cli`, `tests/agents-laws`, `tests/agents-acceptance`, `tests/web-laws`, and `tests/launch-browser`.
