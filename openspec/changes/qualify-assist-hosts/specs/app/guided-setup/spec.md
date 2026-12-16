# Spec Delta

## ADDED Requirements
### Requirement: Choose the setup assistance method

WHEN a person requests setup assistance in the web UI or interactive CLI, the system SHALL use only the saved Claude Code preference for isolated API use, an existing Claude Code connection or a user-run subscription handoff with separate chosen and verified method information, redacted recovery steps and no automatic fallback.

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


### Requirement: Qualify the local assistance host

WHEN a person requests setup or issue assistance in the web UI or interactive CLI, the system SHALL permit a qualifying native provider on Windows, WSL, macOS and Linux only after it verifies trusted policy, source isolation, disabled tools, disabled discovery and disabled session storage.

#### Scenario: Isolated native request
- **WHEN** the person confirms selected synthetic sources on an eligible host
- **THEN** only the reviewed data goes to the local provider and each accepted suggestion stays in the draft until saved

#### Scenario: Uncertain policy
- **WHEN** the provider is in WSL and the host policy cannot be checked or native Windows has a managed policy
- **THEN** the client explains why assistance is unavailable and keeps manual edits without making a provider request

#### Scenario: Interrupted turn
- **WHEN** the person cancels or the provider times out or fails
- **THEN** the client keeps the draft, ignores late results and offers manual editing without retry or fallback

#### Scenario: No environment markers
- **WHEN** a Linux process has no WSL environment variables or interop registration
- **THEN** the host check uses independent kernel evidence and refuses an unknown host before any provider launch

### Requirement: Preserve existing Claude Code connections in guided-setup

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

### Requirement: Share account connections for guided-setup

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
