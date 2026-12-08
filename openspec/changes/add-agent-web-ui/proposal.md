# Proposal

## Why

After Wave A and `add-agent-authoring-actions`, Mission Control's server and CLI support live-streaming Claude Code and Codex sessions, domain authoring actions, coherent OKF/EARS/RDF/Rego/Rubric verification, and lockfile-coordinated single-file proposal application—yet browser and desktop users have no UI to enlist an agent, watch streamed output and tool activity, review proposals and score deltas, or launch contextual authoring actions from the documents, findings, data dictionary, and rules views they already work in.

Example: a user inspecting a document in the Review perspective opens the Scoring tab, sees a failing EARS finding, clicks `Enlist agent`, confirms `Claude` in `ReadOnly` mode (filtered by effective trusted policy ceilings), watches live sequence-reconciled text and tool calls arrive in the Agent Sessions drawer, inspects the verified proposal with its exact `+1.25` rubric score delta, clicks `Apply proposal`, and sees the document, scorecard, and any cached Rules scopes refresh immediately.

## What Changes

- Add a pure layer-4 `apps/web/agents` view sub-package (zero `extern "js"` and zero transport imports, composed at the root shell `apps/web/app.mbt` and routed through `ActionChosen` + shell effects) and corresponding pure state reducers in `apps/web/state/agents.mbt`, wired strictly through `apps/web/connection` for shared agent RPCs (`list_agent_providers`, `list_agent_actions`, `list_agent_sessions`, `read_agent_session`, `start_agent_session`, `send_agent_turn`, `cancel_agent_session`, `apply_agent_proposal`) and live `agent_session_event` SignalR notifications.
- Provide an accessible, responsive **Agent Sessions** drawer/panel reachable from the workspace chrome (explicit toggle button) and the Command Palette (idempotent `Open Agent Sessions` and `Enlist Agent`) showing:
  - Session list and `New Session` composer filtering mutation policies by **`effective_allowed_mutations`** (provider capabilities intersected with the server's trusted policy ceiling for the workspace), defaulting to `ReadOnly`, re-checking availability/policy on provider switch and submit, and disabling unavailable providers with remediation hints.
  - Watermark-reconciled live transcript view: uses `read_agent_session.last_committed_sequence` and `(session_id, read_generation)` gating to buffer live events during in-flight reads, skip sequences `<= last_committed_sequence`, request a single re-fetch on sequence gaps, and ignore obsolete replies after session switches; supports `Cancel turn` and follow-up turns.
  - Idempotent reconnect recovery for interrupted `Start` / `Send` RPCs using `client_request_id` (retaining the draft in `PendingReconciliation` across disconnects and reconciling against `list_agent_sessions`/`read_agent_session` before retrying so a provider is never launched twice).
  - Decoupled verification and proposal cards: render `VerificationReport` and optional `ScoreDelta` independently for both `ReadOnly` and `WorkspaceWrite`/`IsolatedWorktree` turns (attaching late `(turn_id, proposal_id)` verification events to their owning turn even after a later turn starts), and show `Apply proposal` **only** when a `ReadOnly` proposal has server admission state `Eligible`—handling typed `ApplyAgentProposalReply` outcomes (`Applied`, `StaleConflict`, `BlockedByVerification`, `AlreadyApplied`, `NotFound`, `OutOfScope`) cleanly and invalidating all cached `read_rule_plan` scopes for the workspace on `Applied`.
- Add contextual `Enlist agent` triggers on Review/KB writable documents (`AuthorDocument`), Scoring findings via server-resolvable `FindingRef` (`ResolveFindings`), Knowledge -> Data Dictionary (`AuthorDataDictionary`), and editable Knowledge -> Rules packs/policies (`AuthorRegoRule`); clearly disable or restrict unsupported selections (mounted external KB documents, built-in rule sets, `All rules`, read-only gates) to explicit `ReadOnly` `General` inspection without silently substituting a different authoring target.
- Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, add pure JS reducer laws in `tests/web-laws/`, add headless browser scenarios in `tests/launch-browser/`, and run a desktop runtime smoke trial against `apps/desktop-host` exercising narrow-drawer keyboard/Escape focus restoration and forced reconnect during streaming.

Out of scope:

- Editing `[agents]` configuration files through a dedicated graphical form (users can already edit config files via Settings -> Config Editor).
- Multi-agent graph visualization or `moonbitlang/workflow` pipeline authoring UI.
- Direct interactive terminal (PTY) emulation inside the browser.

## Capabilities

### New Capabilities

- `app/agent-ui`: Rabbita Web and Desktop UI for enlisting AI agents, watermark-reconciled live session streaming, idempotent reconnect recovery, server-resolvable contextual authoring triggers, independent verification/proposal rendering, and Rules cache invalidation on apply.

### Modified Capabilities

- `app/command-palette`: Add idempotent `Open Agent Sessions` and `Enlist Agent` actions to the searchable command palette.

## Tracking

- Campaign epic: `moonbase-wfh` (campaign flow approved; Wave B, change 4 of 4). Change issue: `moonbase-wfh.4` (depends on `moonbase-wfh.3`).
- Depends on Wave A (`add-agent-runtime-core`, `add-cli-agent-providers`), `add-agent-authoring-actions`, and Wave B/C UI views from the classification and scoring campaign (`add-rule-views`).
- Adversarial review recorded: Codex `gpt-6.2-sol` (`reasoningEffort: high`) against base `9e70b894c61c`; all 9 findings (plus layer-4 architecture handoff) reconciled in this revision, with runtime/behavioral closure checks tracked as blocking tasks in `tasks.md`.

## Impact

- `moonrockz/mission-control-web`: new pure layer-4 `apps/web/agents` sub-package, pure agent reducer in `apps/web/state/agents.mbt`, shell composition and effects in `apps/web/app.mbt`, SignalR/RPC wiring in `apps/web/connection`, contextual `ActionChosen` triggers in `apps/web/review`, `apps/web/knowledge`, and `apps/web/chrome`, and theme/CSS updates in `apps/web/theme`.
- `moonrockz/mission-control-server`: updated minified UI bundle `pkgs/server/ui/bundle.mbt` generated by `mise run web:bundle`.
- `moonrockz/mission-control-tests`: pure JS reducer/view laws in `tests/web-laws/` and headless Chromium/WebKit/Firefox scenarios in `tests/launch-browser/`.
- Dependencies between changes: final change of Wave B; archives after `add-agent-authoring-actions`.
