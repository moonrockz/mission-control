# app/agent-ui Specification

## Purpose

Provide an accessible layer-4 Rabbita Web and Desktop UI for enlisting AI agents, reconciling watermarked live-streaming session transcripts across reconnects, launching server-resolvable contextual authoring actions, rendering independent verification and proposal apply controls, and invalidating cached Rules views on apply.

## Requirements

### Requirement: Layered pure agent UI boundary
The web UI module SHALL place `apps/web/agents` at layer 4 and agent state reducers in `apps/web/state` free of `extern "js"` bindings and network transport imports, SHALL compose the drawer in `apps/web/app.mbt` routing shared actions through `ActionChosen`, and SHALL isolate all agent RPC calls and `agent_session_event` SignalR subscriptions inside `apps/web/connection`.

#### Scenario: Pure agent sub-packages compile without JS FFI
- **WHEN** `apps/web` is checked and tested
- **THEN** `apps/web/agents` and `apps/web/state` contain zero `extern "js"` declarations and zero imports from `apps/web/connection` or `apps/web/browser`

### Requirement: Agent Sessions drawer and effective-policy composer
WHEN an open project is connected, the UI SHALL provide an Agent Sessions drawer and composer that filters `MutationPolicy` strictly by `effective_allowed_mutations` (defaulting to `ReadOnly`, resetting invalid modes on provider switch, and rechecking on submit), disables unavailable providers with hints, and disables mutations while `Reconnecting…` (retaining pending `client_request_id` drafts for reconnect reconciliation).

#### Scenario: Trusted policy ceiling disables provider write mode in composer
- **WHEN** the server reports `claude` as `Available` with declared `WorkspaceWrite` capability under a workspace ceiling of `effective_allowed_mutations = [ReadOnly]`
- **THEN** the composer enables `ReadOnly` and disables `WorkspaceWrite` and `IsolatedWorktree` for `claude`

#### Scenario: Disconnected state disables agent mutations and reconciles pending requests via ClientRequestId
- **WHEN** the connection drops after submitting `Start` or `Send` with `client_request_id` before a reply arrives
- **THEN** the UI retains the draft in `PendingReconciliation`, disables duplicate submission while `Reconnecting…`, reconciles against server sessions on reconnect, and never launches a duplicate turn

### Requirement: Watermark-reconciled live transcript and session switching
WHILE an agent session is open, the UI SHALL reconcile `read_agent_session` (`last_committed_sequence`) with live `agent_session_event` items by buffering live events during in-flight reads, skipping sequences `<= last_committed_sequence`, re-fetching once on a sequence gap, discarding obsolete replies via `(session_id, read_generation)`, and attaching late `(turn_id, proposal_id)` events to their owning turn.

#### Scenario: Permuted snapshot and live events reproduce an exact ordered fold without duplicates
- **WHEN** the UI receives live event 4 while a reconnect `read_agent_session` (covering through `last_committed_sequence = 3`) is in flight, or switches to another session before an old read reply arrives
- **THEN** the reducer applies events 1 through 4 exactly once in order for the active session and discards obsolete replies from the prior session

#### Scenario: Late verification for Turn A attaches to Turn A after Turn B starts
- **WHEN** Turn A completes, Turn B starts, and `VerificationAttached(turn_id = A, proposal_id = P)` arrives over SignalR
- **THEN** the transcript attaches the verification report to Turn A without modifying Turn B

### Requirement: Server-resolvable contextual authoring triggers
The UI SHALL provide `Enlist agent` actions binding writable workspace documents (`AuthorDocument`), exact `FindingRef` items (`ResolveFindings`), editable Data Dictionary targets (`AuthorDataDictionary`), and editable workspace rule packs (`AuthorRegoRule`), and SHALL disable contextual authoring (emitting no authoring RPC) for mounted documents, built-in rule sets, `All rules`, and read-only gates.

#### Scenario: Enlisting an agent from one of two findings on the same line binds the exact FindingRef
- **WHEN** a user clicks `Enlist agent` on the second of two findings from the same rule on the same line in Scoring
- **THEN** the composer opens pre-bound to `ResolveFindings` with that exact `FindingRef` (`document_fingerprint`, `part_id_or_ordinal`, `occurrence_index`) in `ReadOnly` mode

#### Scenario: Unsupported mounted document or built-in rule selection emits no authoring RPC
- **WHEN** a user views a mounted external Knowledge Base document or selects a built-in rule set in Rules
- **THEN** contextual authoring (`AuthorDocument` / `AuthorRegoRule`) is disabled with an explanatory hint and no authoring RPC is dispatched for that target

### Requirement: Independent verification rendering, gated proposal apply, and Rules cache invalidation
WHEN an authoring turn produces a `VerificationReport`, the UI SHALL render checks and optional `ScoreDelta` independently of apply eligibility, SHALL show `Apply proposal` ONLY for an `Eligible` `ReadOnly` proposal, SHALL handle typed `ApplyAgentProposalReply` variants cleanly, and SHALL invalidate all cached `read_rule_plan` scopes for that workspace on `Applied`.

#### Scenario: Direct-write VerificationReport without a proposal or score delta shows no Apply button
- **WHEN** a `WorkspaceWrite` Data Dictionary turn commits a `VerificationReport` with no `ReadOnly` proposal and `score_delta = None`
- **THEN** the UI renders the verification checks and omits the `Apply proposal` button

#### Scenario: Applying a rule-pack proposal invalidates all cached Rules scopes for the workspace
- **WHEN** a user has loaded both the policy root and a bundle scope in Rules and `apply_agent_proposal` returns `Applied` for a root-pack edit
- **THEN** the UI reloads the currently visible Rules scope and clears cached replies for all other scopes of that workspace so revisiting the bundle scope fetches fresh data

#### Scenario: Typed StaleConflict reply shows non-fatal recovery notice
- **WHEN** `apply_agent_proposal` returns `ApplyAgentProposalReply::StaleConflict`
- **THEN** the UI displays a non-fatal stale-conflict recovery notice without clearing the transcript

### Requirement: Compact prompt controls
WHEN the user starts a session in the drawer or the Agents view, the UI SHALL group the prompt, agent, model, effort and submit control together, show the selected action, applicable target and mutation policy, and collapse alternative choices and explanations until requested.

#### Scenario: Start from New rule pack
- **WHEN** the user selects New rule pack in Rules
- **THEN** the drawer focuses the prompt with Author Rego Rule, one occurrence of `rules/custom-rules.yaml` and Read-only visible
- **AND** the user can change the target kind and path, see validation errors and return to the prompt without losing text

#### Scenario: Narrow drawer and keyboard
- **WHEN** the composer has 320 CSS pixels of width
- **THEN** the controls wrap without horizontal scrolling, have accessible names and visible focus, and can be operated by keyboard
- **AND** Escape closes an open choice first and returns focus to its control

#### Scenario: Select a different agent
- **WHEN** the user changes from Claude Code to Codex with a custom model, explicit effort and a policy Codex cannot use
- **THEN** the prompt and compatible target remain, the model and effort return to defaults and the policy returns to Read-only
- **AND** unavailable agents and disallowed policies remain disabled with reasons and submission requires an allowed policy

### Requirement: Model and effort for each turn
WHEN a user composes a turn, the UI SHALL offer the provider default, suggested models and a custom model identifier, and SHALL offer only effort levels advertised for the selected model, with a default option. WHILE composing a follow-up, the UI SHALL keep the session agent and permissions fixed.

#### Scenario: Unsupported effort
- **WHEN** a model change removes support for the selected effort
- **THEN** the UI clears that override and explains why only the default is available if there are no advertised levels

#### Scenario: Continue a conversation
- **WHEN** a user sends a follow-up with a different model and effort
- **THEN** the request contains the visible choices and the original session ID
- **AND** a safe retry after a connection loss sends the identical request with its original request ID

### Requirement: Workspace Sessions
WHILE the Agents view has an active workspace, the UI SHALL load its providers, actions and sessions, show the workspace name, allow filtering by action, agent or session ID, and show the selected conversation or a new session composer. The UI SHALL keep selection by session ID across refreshes and ignore obsolete replies.

#### Scenario: Reopen one of two similar sessions
- **WHEN** two sessions have the same agent and action
- **THEN** each row shows the target label when available, a distinct identifier, agent, action, status and turn count
- **AND** selecting a row loads that transcript with its applicable follow-up, cancel, retry, verification and apply controls
- **AND** filtering the list keeps the selected conversation and unsent prompt intact

#### Scenario: Empty, failed and disconnected history
- **WHEN** the list is loading, empty, filtered to zero matches, or failed
- **THEN** the UI distinguishes these states and offers New session, Clear search or Retry as applicable
- **AND** on disconnect the UI retains loaded content and drafts, disables writes and refreshes on reconnect

#### Scenario: Change workspace during a read
- **WHEN** the user switches from workspace A to B and a reply for A arrives
- **THEN** no session, prompt, provider choice or target from A appears in B
- **AND** no pending request for A can be sent against B

#### Scenario: Return to the drawer
- **WHEN** the user leaves Agents and reopens the drawer in the same workspace
- **THEN** the drawer shows the same draft or selected transcript with its unsent follow-up and no duplicate turn

### Requirement: Session organization and identity
WHILE the user views Sessions, the UI SHALL show Active and Archived for the current workspace and allow the user to archive and restore Ready and Failed sessions in the local profile. The UI SHALL show the Claude Code mark and the OpenAI mark next to the respective agent names in choices, prompts, replies and lists.

#### Scenario: Archive then restore
- **WHEN** the user archives a ready Codex session
- **THEN** the session moves to Archived and shows the transcript with the OpenAI icon and a Restore session control
- **AND** restoring it returns the same session to Active with its unsent draft intact

#### Scenario: Running and closed sessions
- **WHEN** the workspace contains a running session and a closed session
- **THEN** the running session appears in Active without Archive and the closed session appears in Archived without restore or write controls

### Requirement: Contextual form sessions
WHEN the user requests Assist form, the UI SHALL use the available provider, model and effort choices with read-only access fixed, keep unrelated conversation drafts intact and require an open product form to start a new request.

#### Scenario: No suitable provider
- **WHEN** the workspace is disconnected, unregistered or has no available provider supporting read-only operation
- **THEN** the UI explains the limitation, sends no start request and keeps manual editing available

#### Scenario: An unsent prompt already exists
- **WHEN** the user starts assistance from Studio and returns to the drawer
- **THEN** the prior selection and unsent prompt remain intact
- **AND** a generic composer cannot dispatch a targetless form action

### Requirement: Form session history and cancellation
WHEN the user views an assist session, the UI SHALL show its workspace-scoped history and status, allow cancellation of a running turn and omit follow-up, file application and historical merge controls.

#### Scenario: Recover after a disconnect
- **WHEN** a session ends during disconnection and the originating form is still open
- **THEN** the UI reconciles the committed result once with the matching pending turn and draft and ignores duplicate events
- **AND** a historical transcript alone cannot put suggestions into a different or reopened form

#### Scenario: Cancel from Sessions
- **WHEN** the user cancels the running assist turn in Sessions
- **THEN** Studio reflects the cancelled outcome without modifying the draft or another session

### Requirement: Rich session replies
WHEN an assistant turn finishes, the web UI SHALL render its answer in Sessions and the drawer with the shared Markdown preview, without frontmatter, with highlighted code, wrap and copy controls and themed diagrams with zoom and full-screen controls.

#### Scenario: Streaming a diagram
- **WHEN** an active or cancelling answer contains a partial Mermaid fence
- **THEN** the source stays readable without a diagram error
- **AND** a completed valid diagram renders after the turn finishes

#### Scenario: Reading a reply
- **WHEN** a completed reply starts with a horizontal rule and includes a table and fenced code
- **THEN** the rule and table render and the code can be copied and wrapped without widening the drawer

### Requirement: Keyboard composition
WHEN a user presses Enter, Control+Enter or Command+Enter in an enabled valid composer outside IME composition, the web UI SHALL submit once using the send action and advertise the shortcuts on that control.

#### Scenario: Multiline follow-up
- **WHEN** a user presses Shift+Enter or confirms IME composition with Enter
- **THEN** the browser handles the key without sending

#### Scenario: Dismiss a selector
- **WHEN** Escape is pressed with a composer menu open
- **THEN** the menu closes and the draft remains intact

### Requirement: Session provenance display
WHILE viewing a session transcript or session list, the UI SHALL render compact latest-committed-provenance metadata (the recorded model label when present and the context-preparation badge for `FreshContext`, `InheritedContext`, or `UnknownContext`) using existing semantic theme tokens with at least 4.5:1 text contrast across normal, hover, and selected states in all 8 themes and appearances, without exposing private reasoning text or raw proof references in visible badges.

#### Scenario: List and transcript stay synchronized across model changes
- **WHEN** client A lists a session with model A and receives live events or equal-watermark detail reads after a follow-up turn commits provenance with model B
- **THEN** both the session list card (and its search matching) and the transcript header show model B and the latest context-preparation badge without reordering unrelated activity or letting older snapshots overwrite newer metadata
- **AND** sessions without `provenance` render cleanly without empty placeholders

#### Scenario: Form assist labels and contrast across all themes
- **WHEN** two `assist-form` sessions with distinct `target_label` values and committed provenance render in `Moonrockz`, `Minimal`, `Warm Editorial`, and `Cobalt` across `Light` and `Dark` appearances
- **THEN** each session card shows its `target_label`, `Assist form` action, model label when present, and context-preparation badge
- **AND** badge text maintains at least 4.5:1 contrast against normal, hover, and selected surfaces
