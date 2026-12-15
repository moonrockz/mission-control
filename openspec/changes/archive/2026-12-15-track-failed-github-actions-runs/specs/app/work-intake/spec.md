# Spec Delta

## ADDED Requirements

### Requirement: Inspect a failed GitHub Actions attempt

WHEN a maintainer inspects a GitHub Actions run URL, the system SHALL offer a tracking reference only for a complete observation of a finished attempt with a failure conclusion.

#### Scenario: Inspect a calendar failure
- **WHEN** Maya inspects calendar run 9001 after attempt 1 fails
- **THEN** the preview shows the repository, workflow, run ID, attempt, commit, failure, source link, observation time and confirmation reference
- **AND** inspection creates no work or intent and makes no GitHub write

#### Scenario: Find the failure after a rerun
- **WHEN** the latest attempt succeeded and Maya supplies the URL for failed attempt 1
- **THEN** the preview identifies attempt 1 and makes no claim about the latest result

#### Scenario: Reject other outcomes
- **WHEN** a run is still active or the selected attempt succeeded, timed out or was cancelled
- **THEN** the result explains that a completed failure is required and gives no tracking reference

#### Scenario: Refuse an unsafe or incomplete read
- **WHEN** the URL names a job, local read access is denied, GitHub refuses access or the reply cannot identify the requested run and attempt
- **THEN** inspection offers no selection and preserves saved data
- **AND** an unsupported URL or a local access refusal causes no provider request

### Requirement: Confirm the failed attempt once

WHEN a maintainer confirms tracking with write access, the system SHALL read the selection again and save one private work item per GitHub run and failed attempt in the selected instance, project and workspace.

#### Scenario: Rerun between preview and confirmation
- **WHEN** Maya confirms the run URL with the reference for attempt 1 but that URL now resolves to attempt 2
- **THEN** tracking requests a new inspection and saves nothing even if attempt 2 also failed

#### Scenario: Refuse a changed observation
- **WHEN** the run identity, repository identity, workflow, commit or outcome differs at confirmation or the fresh read fails
- **THEN** the operation leaves all saved work and intent unchanged

#### Scenario: Global ID changes format
- **WHEN** GitHub changes the spelling of a global node ID but the numeric repository, run and attempt IDs and reviewed metadata stay the same
- **THEN** confirmation returns the same work item

#### Scenario: Retry after a lost reply
- **WHEN** two confirmations overlap or Maya retries the same confirmed observation after a restart
- **THEN** successful replies return the original work ID and save time and the workspace has one item for that attempt

#### Scenario: Select another failure
- **WHEN** Maya explicitly confirms a different failed attempt of the same run
- **THEN** the second item has a distinct identity and the original item and its links stay unchanged

### Requirement: Keep the original failure available offline

WHEN a maintainer lists or opens saved work offline, the system SHALL show the last confirmed failure with its attempt, commit, source and time independently of the status of any later attempt.

#### Scenario: A9001 A passing rerun
- **WHEN** attempt 2 passes and Maya opens the tracked failure after restart without GitHub
- **THEN** the item still shows attempt 1 as failed and delivery remains unverified
- **AND** tracking alone creates no discovery, product document, change, assignment or Mission Control run

#### Scenario: Mixed work across versions
- **WHEN** the workspace contains an issue with Project links, a Discussion and a failed attempt
- **THEN** text and JSONL identify all three work items and preserve the original issue, Project and Discussion formats
- **AND** an older client with a matching contract version can read the work it supports without an unknown source in its reply

#### Scenario: Incompatible client and server
- **WHEN** the client and server contract versions differ
- **THEN** the client reports the mismatch before sending a work request

#### Scenario: Server lacks Actions support
- **WHEN** the contract versions match but the server reports an unknown Actions command
- **THEN** the client asks for an upgrade without replaying a write

### Requirement: Promote a failure by choice

WHEN a maintainer approves the current promotion preview for a saved failure, the system SHALL link one discovery and one Draft to the reviewed attempt and commit using the existing work item.

#### Scenario: Omit the product title
- **WHEN** Maya previews or approves a promotion without giving the product request a title
- **THEN** the system requests a title and writes no reservation, discovery or Draft

#### Scenario: Review the product decision
- **WHEN** Maya previews a request to prevent missed reminders
- **THEN** the preview shows the attempt, commit, title, rationale, source, destination and approval digest without writing a document or discovery

#### Scenario: Resume the approved plan
- **WHEN** promotion stops after the discovery write and Maya repeats the approved request offline
- **THEN** the same discovery and one Draft identify the selected failure and no unrelated file is overwritten

#### Scenario: Passing checks on a rerun
- **WHEN** the selected attempt has a successful rerun and the product request is still Draft
- **THEN** publication still requires a verified Ready handoff and the rerun supplies no merge or delivery evidence
