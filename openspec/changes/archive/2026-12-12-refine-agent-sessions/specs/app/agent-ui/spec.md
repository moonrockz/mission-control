## ADDED Requirements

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
