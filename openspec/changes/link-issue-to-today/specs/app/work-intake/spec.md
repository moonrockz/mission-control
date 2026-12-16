# Spec Delta

## ADDED Requirements
### Requirement: Choose the issue assistance method

WHEN a person requests issue assistance in the web UI or interactive CLI, the system SHALL use only the saved Claude Code preference for isolated API use, an existing Claude Code connection or a user-run subscription handoff with separate chosen and verified method information, redacted recovery steps and no automatic fallback.

#### Scenario: Configure separately
- **WHEN** a person opens the activity with no healthy saved choice for this account and provider host
- **THEN** the activity gives a reason, a route to settings and manual continuation without a method control, inferred billing choice or provider request

#### Scenario: Cancel a settings edit
- **WHEN** a person visits Claude Code settings while approval is pending and cancels a change
- **THEN** the saved choice stays unchanged, the draft remains available and no request starts or resumes


#### Scenario: Change the saved method
- **WHEN** the person changes or clears the choice in Preferences or interactive CLI configuration
- **THEN** the server stores no secret, keeps the draft, rejects prior previews on return and application even after a switch back and requires fresh source consent


#### Scenario: Return from a separate session
- **WHEN** a person reviews the minimal input, checks the login in the same environment and returns a bounded structured response
- **THEN** only matching suggestions for current authorized sources and the unchanged draft enter field review and the client identifies external permissions and billing as unverified

#### Scenario: Access revoked before export
- **WHEN** access or a source revision changes after preview and before export or copy
- **THEN** both clients release no content, retain edits and require a fresh preview


#### Scenario: Reject a return
- **WHEN** the response is malformed, mismatched, excessive, contains an invented reference or follows a draft or access change
- **THEN** the client rejects the return and keeps all edits

#### Scenario: Diagnose a conflict
- **WHEN** a key can override the requested login or an environment, authentication, policy, isolation, billing, limit or connection check fails
- **THEN** the client shows the supported cause or uncertainty and a recovery step without exposing credentials, guessing balances, switching method or losing work


### Requirement: Connect a planning proposal before delivery

WHEN a person confirms a preview for a tracked issue, the system SHALL create a new planning proposal exclusively or link a selected existing proposal once in the workspace without authorizing delivery.

#### Scenario: Select an existing change
- **WHEN** a person inspects an accessible active proposal and confirms the current selection twice
- **THEN** the same work item opens the same change and the proposal bytes remain intact

#### Scenario: Reject an unsafe destination
- **WHEN** the path is occupied, the link conflicts, the source changed or access was lost
- **THEN** the operation stops before writing and offers a new inspection

### Requirement: Import and deliver a linked draft

WHEN a person confirms the reviewed purpose, scope and writable product bundle, the system SHALL import one linked Draft with the source reference and require a current reviewed Ready revision and verified handoff before binding delivery to the existing change.

#### Scenario: Return after import
- **WHEN** a person repeats import after a lost reply and later hands off the current approved revision
- **THEN** one Discovery, one Product Intent and one proposal remain with the required checks bound to that handoff

#### Scenario: Drift after review
- **WHEN** the proposal expands a saved exclusion
- **THEN** the person can compare and defer or reconcile, stale writes fail and the older approval cannot authorize the new content

### Requirement: Review optional issue assistance

WHEN a person chooses assistance in the web UI or interactive CLI, the system SHALL require a separate confirmed request for only the displayed selected context and permit only reviewed current fields to enter an unsaved draft.

#### Scenario: Title only
- **WHEN** the person omits a temporary excerpt and asks for proposal suggestions
- **THEN** no excerpt, private identifier, path, thread or attachment is sent or recorded and only supported evidence can justify a suggestion

#### Scenario: Compare before applying
- **WHEN** suggestions include related work, scope, acceptance examples or open questions
- **THEN** the person can inspect evidence, answer or defer a question, edit each field and preserve prior edits until explicit selection and separate save

#### Scenario: Explain without mutation
- **WHEN** a person asks about drift, the next action or checks
- **THEN** the result identifies missing proof or disagreement without changing a link, obligation, approval or check

#### Scenario: Refuse a stale or invented result
- **WHEN** a reference is outside the selection, access changes or a source revision changes before application
- **THEN** the client preserves edits and offers a fresh comparison without applying the result

### Requirement: Preserve existing Claude Code connections in work-intake

WHEN a person saves an existing Claude Code connection, the system SHALL respect the selected host route and organization policy without requiring an Anthropic key for Bedrock or changing ordinary sessions.

#### Scenario: Isolated Bedrock request
- **WHEN** the person confirms fresh sources on a qualified host with an explicit Bedrock route, region, model and supported AWS credentials
- **THEN** the restricted turn uses only the approved environment without running helpers, loading user settings or falling back to another route

#### Scenario: External authentication required
- **WHEN** a permitted profile or SSO configuration requires a separate Claude Code session
- **THEN** offer the reviewed external transfer with validated return and unverified billing and keep native verification separate

#### Scenario: Uncertain or changed route
- **WHEN** providers conflict, access is unclear or the selected route changes after approval
- **THEN** refuse transfer, preserve edits and direct the person to settings without a request or automatic switch

#### Scenario: Return to Agents
- **WHEN** a person with existing trusted configuration and no direct API key opens Agents before or after each saved assistance override
- **THEN** Claude streams a response and resumes the same session with the original home, allowed environment, working directory, model and policy without new setup checks

#### Scenario: Report an enterprise failure
- **WHEN** a person chooses to review diagnostics after a failure
- **THEN** show only an editable safe summary for manual sharing or discard and record real results only from user attestation for the specific build, host and workflow

### Requirement: Share account connections for work-intake

WHEN Claude Code is selected, the system SHALL resolve the same stable account and host connection across clients and surfaces unless the person saves an explicit assistance override.

#### Scenario: Inherit the trusted connection
- **WHEN** an existing account upgrades without editing preferences
- **THEN** keep the existing Agents and Studio connection and assess the same route for restricted assistance without new permissions or automatic spend

#### Scenario: Override and reset
- **WHEN** a person saves an assistance override and later changes the account default
- **THEN** new Agents and Studio requests inherit the changed default, assistance stays pinned to its selected profile until reset and no existing session silently changes route

#### Scenario: Missing connection
- **WHEN** a selection is unavailable, deleted, outside the account or host or prohibited by policy
- **THEN** preserve edits and explain recovery without using another profile or trusting an earlier preview

## MODIFIED Requirements

### Requirement: Deliver the selected revision

WHEN a maintainer requests delivery publication from a tracked item by materialization or by binding a planning proposal, the system SHALL require a current verified handoff for that intent revision and link the resulting change to that exact handoff.

#### Scenario: Ready gate fails
- **WHEN** delivery is requested and the source is Draft, the handoff is absent or stale, or the active workflow gate fails
- **THEN** the system identifies the unmet condition and creates no delivery change or delivery link and leaves any planning proposal intact

#### Scenario: A revision points to another document
- **WHEN** a current handoff on the same discovery names a different product document from the reserved one
- **THEN** delivery stops without a new change even if the source bytes match

#### Scenario: A revision races publication
- **WHEN** another author records revision 4 during a request for revision 3
- **THEN** either revision 4 wins and the request is refused or the published change remains bound to revision 3

#### Scenario: Lose the materialization reply
- **WHEN** publication of the change succeeds and the reply or the final local link is lost
- **THEN** recovery checks the recorded output identity and contents, restores the same link if they match and reports a conflict otherwise without overwriting files

#### Scenario: Continue refinement
- **WHEN** revision 3 produced a change and the author records revision 4
- **THEN** the item still identifies revision 3 as the delivered input and reports revision 4 separately
