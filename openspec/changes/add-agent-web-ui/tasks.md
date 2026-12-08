# Tasks

## 1. Pure agent UI state, watermark reconciliation, and connection wiring (`apps/web/state`, `apps/web/connection`, `moonbase-wfh.4`)

- [ ] 1.1 [Adversarial P1 #1, #3, #4; P2 #6, #7] Implement pure agent state reducers in `apps/web/state/agents.mbt` covering `effective_allowed_mutations` filtering and provider-switch reset, `(session_id, read_generation)` snapshot-vs-live-stream reconciliation with `last_committed_sequence` and gap re-fetch, `PendingReconciliation(client_request_id)` idempotent reconnect recovery, `(turn_id, proposal_id)` late verification attachment, typed `ApplyAgentProposalReply` handling, and full-workspace `read_rule_plan` scope invalidation on `Applied`; add JS property laws in `tests/web-laws/` permuting snapshot/event/duplicate/gap/session-switch delivery, testing `A completed -> B started -> A verified`, and testing Rules multi-scope cache invalidation, and verify `moon test apps/web/state tests/web-laws --target js --deny-warn`.
- [ ] 1.2 [Adversarial P1 #3, #4] Wire all agent RPC commands (`list_agent_providers`, `list_agent_actions`, `list_agent_sessions`, `read_agent_session`, `start_agent_session`, `send_agent_turn`, `cancel_agent_session`, `apply_agent_proposal`) and `agent_session_event` SignalR subscription through root shell effects in `apps/web/app.mbt` and `apps/web/connection`; verify transport drop-after-accept test runs the planted provider at most once and `moon check apps/web --target js --deny-warn`.

## 2. Layer-4 Agent Sessions drawer, composer, verification/proposal views, and contextual triggers (`apps/web/agents`, `apps/web/theme`, `moonbase-wfh.4`)

- [ ] 2.1 [Adversarial P1 #2; P2 #6] Implement pure layer-4 view components in `apps/web/agents` (`sessions_drawer`, `composer`, `transcript_view`, `verification_and_proposal_card`) and responsive styles in `apps/web/theme/styles/page.css` (zero `extern "js"`, accessible focus/ARIA/Escape semantics); verify table-driven view tests cover a `WorkspaceWrite` report without proposal or score delta, an `Eligible` proposal, an `Applied`/`BlockedByVerification`/`StaleConflict` proposal, and a provider with `WorkspaceWrite` capability under a `ReadOnly` ceiling via `moon test apps/web/agents --target js --deny-warn`.
- [ ] 2.2 [Adversarial P1 #5; P3 #9] Integrate contextual `ActionChosen` triggers into `apps/web/review` (writable documents and exact `FindingRef` items), `apps/web/knowledge` (editable Data Dictionary and editable Rules packs/policies), and `apps/web/chrome` (separate `ToggleAgentDrawer` chrome button + idempotent `Open Agent Sessions` and `Enlist Agent` Command Palette entries); verify tests covering two findings on the same line, changed document fingerprint, mounted external KB document (no authoring RPC), built-in rule set (no authoring RPC), and invoking `Open Agent Sessions` when the drawer is already open via `moon test apps/web --target js --deny-warn`.

## 3. Bundle generation, browser verification, desktop smoke trial, and Wave B `Strict` gate (`moonbase-wfh`, `moonbase-wfh.4`)

- [ ] 3.1 Run `mise run web:assets` and `mise run web:bundle` to update `pkgs/server/ui/bundle.mbt`, and add headless browser scenarios in `tests/launch-browser/` covering effective policy display, live streamed turns and forced reconnect against a planted fake CLI, proposal verification/apply, typed `StaleConflict`, and Rules cache invalidation; verify `mise run test:browser` passes across Chromium, WebKit, and Firefox.
- [ ] 3.2 [Adversarial P2 #8: desktop runtime smoke] Run a desktop runtime smoke trial using `apps/desktop-host` with the bundled page, isolated `MISSION_CONTROL_HOME`, and a planted fake provider exercising keyboard palette launch (`Open Agent Sessions`), narrow-drawer `Escape` + focus restoration, and one forced reconnect during a streamed turn; record the executed desktop platforms and evidence in the campaign issue.
- [ ] 3.3 Run full `Strict` verification (`mise run check && mise run test:browser`) on the Wave B integration branch (covering `add-agent-authoring-actions` and `add-agent-web-ui`) and confirm all checks pass with zero warnings.

## Workflow follow-up

- Adversarial review completed (Codex `gpt-6.2-sol`, high effort); keep all blocking implementation checks above open until their closure evidence is recorded.
- Run UI design review (`.agents/skills/ui-design/SKILL.md`) and code review on the working branch before merging into the Wave B integration branch.
- Archive `add-agent-authoring-actions` and then `add-agent-web-ui` when Wave B lands on `main`.
