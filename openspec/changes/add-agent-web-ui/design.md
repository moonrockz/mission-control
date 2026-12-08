# Design

## Context

`apps/web` is a JS-only Rabbita application (`moonbit-community/rabbita`, `rui`) governed by strict layered purity boundaries (`apps/web/AGENTS.md`): layer-4 view sub-packages and `apps/web/state` contain zero `extern "js"` bindings and zero transport imports, composed at the root shell (`apps/web/app.mbt`) which routes shared commands through `ActionChosen` and translates pure effects into `apps/web/connection` RPC/SignalR calls and `apps/web/browser` DOM/focus effects. Wave A and `add-agent-authoring-actions` provide watermarked `read_agent_session`, `effective_allowed_mutations` on `list_agent_providers`, `client_request_id` idempotency on `start_agent_session`/`send_agent_turn`, `(turn_id, proposal_id)`-scoped live events, and typed `ApplyAgentProposalReply`.

This design covers Change 4 (`add-agent-web-ui`) of Wave B: presenting agent enlistment, watermark-reconciled live streaming, idempotent reconnect recovery, server-resolvable contextual authoring triggers, and independent verification/proposal review cleanly across wide and narrow viewports in both browser and desktop surfaces.

## Goals / Non-Goals

**Goals:**
- Preserve `apps/web`'s layered architecture: place `apps/web/agents` at layer 4 (zero `extern "js"`, zero `connection`/`browser` imports), compose the drawer in `apps/web/app.mbt`, route shared triggers through `ActionChosen`, and emit all RPCs exclusively through root shell effects.
- Guarantee exact-once, in-order transcript reconciliation across SignalR reconnects and session switches using `last_committed_sequence` watermarks, in-flight live-event buffering, gap re-fetch, and `(session_id, read_generation)` reply gating.
- Prevent duplicate agent launches across dropped connections via client-generated `client_request_id` reconciliation (`PendingReconciliation` state before retry).
- Decouple `VerificationReport` / optional `ScoreDelta` rendering from `ReadOnly` `Apply proposal` eligibility so direct-write turns and non-scoring dictionary reports never render an invalid Apply control.
- Filter composer policies by server-supplied `effective_allowed_mutations`, bind only server-resolvable editable contextual targets, invalidate all cached Rules scopes for the workspace after `ApplyAgentProposalReply::Applied`, and verify desktop host behavior via a concrete desktop smoke check.

**Non-Goals:**
- Embedding an interactive xterm/PTY emulator in the browser.
- Computing OKF/EARS/RDF/Rego validation or rubric grades in the frontend (all verification data and score deltas come verbatim from server DTOs).
- Creating a new visual configuration form for `[agents]` TOML/YAML files.

## Decisions

Follow one worked journey: a user on `Review -> Scoring` clicks `Enlist agent` on a failing EARS finding carrying a server-resolvable `FindingRef`. `ActionChosen` opens the Agent Sessions drawer pre-bound to `ResolveFindings` and that `FindingRef`. The composer filters policies to `Claude`'s `effective_allowed_mutations` (`[ReadOnly, WorkspaceWrite]` capped by trusted config), defaults to `ReadOnly`, attaches a fresh `client_request_id`, and dispatches a shell effect to `apps/web/connection`. If SignalR drops mid-turn, pending RPCs enter `PendingReconciliation`, reconnect re-fetches `list_agent_sessions` and `read_agent_session` with a new `read_generation`, live events arriving during the read are buffered and applied only when `sequence > last_committed_sequence`, late `VerificationAttached(turn_id, proposal_id)` attaches cleanly to its owning turn, and clicking `Apply proposal` handles typed `ApplyAgentProposalReply::Applied` by refreshing the workspace and invalidating every cached `read_rule_plan` scope for that workspace.

### UI-1. Layer-4 `apps/web/agents` views, watermarked reducer, and idempotent mutation recovery

- Place `apps/web/agents` at layer 4 (`supported_targets = "js"`, zero `extern "js"`, zero `connection`/`browser` imports), composed in `apps/web/app.mbt`:
  - `sessions_drawer`: collapsible right-side drawer on wide viewports / full-height sheet on narrow viewports with Escape close and focus restoration to the invoking control.
  - `composer`: provider picker (showing availability/version; disabling unavailable providers), action picker, `MutationPolicy` segmented selector filtered strictly by `provider.effective_allowed_mutations` (resetting to `ReadOnly` whenever switching to a provider whose effective modes exclude the prior selection, and re-checking availability + policy on submit), optional model override, and prompt input.
  - `transcript_view`: turn cards, streaming assistant text, collapsible tool-activity & reasoning rows, cumulative `Usage` pill, `Cancel turn` while `Running`, and follow-up composer while `Ready` or `Failed`.
  - `verification_and_proposal_card`:
    - Renders `VerificationReport` checks and optional `ScoreDelta` independently for **any** turn (`ReadOnly`, `WorkspaceWrite`, or `IsolatedWorktree`).
    - Renders `Apply proposal` **only** when a `ReadOnly` `Proposal` is present AND its server-supplied `ProposalAdmissionState` is `Eligible` (showing clear read-only status badges for `PendingVerification`, `BlockedByVerification`, `Applying`, `Applied`, `Stale`, or `Superseded`).
    - Handles typed `ApplyAgentProposalReply` variants directly (`Applied`, `StaleConflict` with non-fatal recovery notice and optional rebase follow-up prompt, `BlockedByVerification`, `AlreadyApplied`, `NotFound`, `OutOfScope`).
- **Watermark reconciliation & request generation (`apps/web/state/agents.mbt`):**
  - Each `read_agent_session` call increments `read_generation` for the active `session_id` and transitions that session into `Syncing(read_generation, buffered_events)`.
  - While `Syncing`, incoming `agent_session_event` items for that `session_id` are appended to `buffered_events`.
  - When `read_agent_session` returns `(detail, last_committed_sequence)` for the current `(session_id, read_generation)`:
    1. Replace projected turns with `detail`, set `applied_sequence = last_committed_sequence`.
    2. Replay `buffered_events` in ascending `sequence` order, skipping any event with `sequence <= applied_sequence`.
    3. If a sequence gap (`event.sequence > applied_sequence + 1`) is observed during live streaming, trigger one bounded catch-up `read_agent_session`.
    4. Any reply whose `(session_id, read_generation)` does not match the currently selected session and generation is discarded.
  - Late `VerificationAttached(turn_id, proposal_id)` and `ProposalApplied(turn_id, proposal_id)` events update the matching `turn_id` in the transcript even if a newer turn has already started.
- **Idempotent mutation recovery (`client_request_id`):**
  - `Start` and `Send` attach a client-generated `client_request_id`. If the connection drops before the RPC reply returns, the reducer keeps the draft in `PendingReconciliation(client_request_id)` (disabling duplicate submit) until reconnect reconciles `list_agent_sessions` / `read_agent_session`; if not found committed on the server, the user can retry safely with the same `client_request_id` so the server deduplicates and runs the provider at most once.

### UI-2. Layer-4 navigation, contextual target binding, and Rules cache invalidation

#### Root shell composition and effect routing

```mermaid
flowchart TD
  Doc[Review / KB Writable Doc] -->|ActionChosen: EnlistDocument| Shell[Root Shell apps/web/app.mbt]
  Find[Scoring FindingRef] -->|ActionChosen: EnlistFinding| Shell
  Dict[Knowledge -> Data Dictionary] -->|ActionChosen: EnlistDictionary| Shell
  Rule[Knowledge -> Editable Rule Pack] -->|ActionChosen: EnlistRulePack| Shell
  Pal[Command Palette: Open Agent Sessions / Enlist Agent] -->|ActionChosen| Shell
  Chrome[Chrome Toggle Button] -->|ActionChosen: ToggleAgentDrawer| Shell
  Shell --> Drawer[Layer-4 apps/web/agents Drawer]
  Shell -->|Pure Effects| Conn[apps/web/connection RPC + SignalR]
  Shell -->|Pure Effects| Browser[apps/web/browser Focus + Escape]
```

- **Exact contextual target rules (zero silent fallback to wrong targets):**
  - **Review / KB Document:** `AuthorDocument` enabled only for writable in-tree workspace documents (`DocumentPath`/`ResourceId`). Mounted external KB documents (outside the writable workspace root) disable `AuthorDocument` with an explicit tooltip (`"Mounted documents are read-only; start a General session to inspect"`) and never emit an `AuthorDocument` RPC target.
  - **Scoring Findings:** `ResolveFindings` binds the exact server-resolvable `FindingRef` (`workspace_id`, `document_path`, `document_fingerprint`, `rule_id`, `part_id_or_ordinal`, `occurrence_index`) so two findings from the same rule on the same line remain distinct.
  - **Knowledge -> Data Dictionary:** `AuthorDataDictionary` binds the active editable workspace dictionary target.
  - **Knowledge -> Rules:** `AuthorRegoRule` enabled only for editable workspace rule packs and standalone workspace Rego policies; built-in rule sets, `All rules`, and read-only gates disable `AuthorRegoRule` with an explanatory hint and emit no contextual `AuthorRegoRule` RPC.
- **Idempotent palette commands vs. chrome toggle:**
  - Command Palette `Open Agent Sessions` is **idempotent**: it opens and focuses the drawer when closed, and keeps it open (moving focus into it) when already open.
  - Command Palette `Enlist Agent` opens the drawer directly in the composer (pre-bound to the current view's supported editable target, or `General` when none applies).
  - The workspace chrome toolbar button dispatches a separate `ToggleAgentDrawer` action.
- **Rules cache invalidation on apply:**
  - When `apply_agent_proposal` returns `ApplyAgentProposalReply::Applied` for `workspace_id`, the reducer clears **all** cached `read_rule_plan` entries for `workspace_id` (both policy root and every bundle scope), immediately re-fetches the currently visible Rules scope if the Rules view is open, and ensures returning to any previously visited bundle scope triggers a fresh `read_rule_plan`.

### UI-3. Desktop host smoke verification and bundle discipline

- Re-use `@assets` SVG icons and `@theme` CSS tokens (`apps/web/theme/styles/page.css`), running `mise run web:assets` and `mise run web:bundle` to update `pkgs/server/ui/bundle.mbt`.
- Beyond `mise run test:browser` (Playwright Chromium/WebKit/Firefox on Linux), include a concrete desktop runtime smoke task exercising the bundled page in `apps/desktop-host` with isolated `MISSION_CONTROL_HOME` and a planted fake provider: keyboard launch (`Ctrl/Cmd+K -> Open Agent Sessions`), narrow-drawer `Escape` with focus restoration, and one forced SignalR reconnect during a streamed turn, recording which desktop platforms ran the check.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| High-frequency streamed deltas could cause excessive DOM re-renders on long turns | Coalesce consecutive text deltas in `apps/web/state/agents.mbt` and render collapsed tool/reasoning details by default. |
| Out-of-order snapshot replies vs. live SignalR events during reconnect or fast session switching | Gate every reply on `(session_id, read_generation)` and reconcile live events strictly against `last_committed_sequence`, verified by a permutation property law in `tests/web-laws/`. |
| Desktop host runtime behavior is not exercised by Linux Playwright CI alone | Track an explicit desktop smoke task against `apps/desktop-host` with isolated `MISSION_CONTROL_HOME` and record the executed desktop platforms in the campaign evidence. |

## Migration Plan

Additive UI change bundled into `pkgs/server/ui/bundle.mbt`. Existing routes, layouts, and `localStorage` keys stay unchanged when the Agent Sessions drawer is closed.
