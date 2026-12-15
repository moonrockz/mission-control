# app/work-intake Specification

## Purpose

Let a maintainer follow a selected external issue from a private work item to
the evidence for a delivered change. Tracking alone is a useful stopping point.

## Requirements

### Requirement: Inspect one source without recording work

WHEN a maintainer inspects a supported issue URL, the system SHALL show the resolved issue identity, canonical link, title, state and observation time without saving work or changing GitHub.

#### Scenario: Inspect an issue outside the personal queue
- **WHEN** the maintainer inspects `https://github.com/example/calendar/issues/42` with Today assignments disabled
- **THEN** the preview identifies the repository and issue, offers a confirmation reference and creates no work item, discovery, document or run

#### Scenario: Wrong kind or unavailable provider
- **WHEN** the URL is unsupported, the provider returns a pull request, or the issue is inaccessible
- **THEN** the maintainer receives a specific refusal without a partial item or a change to the Today queue

### Requirement: Track once in a workspace

WHEN a maintainer confirms tracking for a resolved issue in one Mission Control instance, project and workspace, the system SHALL create one durable local work item for that source or return its existing identity.

#### Scenario: R1 Retry after a lost reply
- **WHEN** the save for calendar issue 42 succeeds, the reply is lost and the maintainer repeats the request after restart
- **THEN** the maintainer receives the original identity and exactly one item tracks that issue in the workspace

#### Scenario: Two maintainers confirm together
- **WHEN** two requests confirm the same issue at the same time in the same workspace
- **THEN** both successful replies identify the same item and only one creation is recorded

#### Scenario: Distinct scopes
- **WHEN** another repository also has an issue 42 or the same issue is tracked in a second workspace
- **THEN** each distinct source and workspace pair has its own local identity

#### Scenario: Independent installations
- **WHEN** two Mission Control instances track the same issue in their own base folders
- **THEN** neither instance reads or reuses the other instance's private work record

#### Scenario: The selected URL now identifies another issue
- **WHEN** the source identity at confirmation differs from the preview
- **THEN** tracking stops and asks for a new inspection without recording either issue

#### Scenario: Return to a tracked item offline
- **WHEN** GitHub is unavailable after tracking and the maintainer lists local work or opens an item by identity
- **THEN** the last observed title, state, link and time remain available with their local identity and no claim of a live refresh

### Requirement: Promote only by choice

WHEN a maintainer promotes a tracked issue to a selected writable product bundle, the system SHALL link one discovery and one Draft intent to the item and preserve the source reference without starting delivery.

#### Scenario: Stop after tracking
- **WHEN** tracking succeeds and the maintainer takes no further action
- **THEN** no discovery, product intent, change, assignment or live run is created

#### Scenario: Review the proposed Draft
- **WHEN** the maintainer previews a promotion of an issue with a 161-character title
- **THEN** the preview requires a shorter discovery title and no reservation or write occurs until the maintainer confirms a valid plan with its current digest

#### Scenario: Recover a partial promotion
- **WHEN** the first attempt stops after recording the discovery or after writing the Draft
- **THEN** a retry resumes the same promotion, preserves the existing identities and creates no duplicate document or discovery

#### Scenario: Protect an existing document
- **WHEN** a promotion would overwrite unrelated content or an edited partial Draft
- **THEN** the system preserves the file, reports the conflict and shows which steps remain incomplete

### Requirement: Deliver the selected revision

WHEN a maintainer requests an OpenSpec change from a tracked item, the system SHALL require a current verified handoff for that intent revision and link the resulting change to that exact handoff.

#### Scenario: Ready gate fails
- **WHEN** the source is Draft, the handoff is absent or stale, or the active workflow gate fails
- **THEN** the system identifies the unmet condition and creates no change or delivery link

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

### Requirement: Return to evidence from the original item

WHEN a maintainer opens a tracked item, the system SHALL report source state, the linked change and its recorded delivery and verification outcomes separately, with references to the evidence and tested revision.

#### Scenario: A slug is reused
- **WHEN** an older factory stream for the same slug has passing evidence but the reserved stream has none
- **THEN** only the reserved stream in the selected workspace and store can contribute evidence and the item remains unverified

#### Scenario: The factory stream closed too early
- **WHEN** the engineer closes the stream before recording all required checks for the merge
- **THEN** the item retains the merge result without verified delivery and the system does not append evidence to the closed stream

#### Scenario: The fix is verified
- **WHEN** the clean workspace is at the recorded merge and the linked change has fresh passing evidence for every required check at the merged revision
- **THEN** the item shows verified delivery, the merge revision and the matching evidence even if the GitHub issue is still open

#### Scenario: The issue is closed but proof is missing
- **WHEN** the issue is closed and evidence is missing, stale, failed, ambiguous or belongs to a different change or revision
- **THEN** the item does not report verified delivery and distinguishes missing evidence from a known failure

### Requirement: Inspect a repository Discussion

WHEN a maintainer inspects a GitHub repository Discussion URL, the system SHALL show its kind, GitHub ID, canonical URL, title, answer status and observation time without saving work or changing GitHub.

#### Scenario: Inspect the accepted workaround
- **WHEN** the maintainer inspects `https://github.com/example/calendar/discussions/73` with an accepted answer
- **THEN** the preview identifies Discussion 73 as answered and gives the ID for confirmation without collecting the post, replies or answer text

#### Scenario: Refuse unsupported links
- **WHEN** the maintainer supplies an organization Discussion, a comment link or a URL outside github.com
- **THEN** the command asks for a supported link without contacting GitHub

#### Scenario: Incomplete observation
- **WHEN** GitHub denies access, returns errors with partial data or returns a different repository or number
- **THEN** the command reports failure and leaves all saved observations unchanged

### Requirement: Track a Discussion once

WHEN the maintainer confirms a Discussion with the inspected GitHub ID, the system SHALL check the ID again and retain exactly one local work item for that Discussion in the selected instance, project and workspace.

#### Scenario: Retry and refresh
- **WHEN** a save succeeds but its reply is lost and the maintainer retries after restart or confirms the same ID concurrently
- **THEN** all successful replies identify the same item and the workspace contains one copy

#### Scenario: Follow a repository rename
- **WHEN** the maintainer confirms the same Discussion ID at the new repository URL
- **THEN** the existing item shows the new observation and retains all local promotion and delivery links

#### Scenario: Refuse a replacement
- **WHEN** the URL resolves to a different GitHub ID at confirmation
- **THEN** the command requests another inspection and saves neither a new item nor a refresh

#### Scenario: Stop after tracking
- **WHEN** the maintainer only tracks an answered Discussion
- **THEN** no discovery, intent, assignment, change or run starts and GitHub stays unchanged

### Requirement: Read mixed work across an upgrade

WHEN the maintainer lists or opens local work offline, the system SHALL distinguish issues from Discussions and preserve all existing issue identities, approvals and delivery links.

#### Scenario: Return to two sources
- **WHEN** the workspace contains a saved issue and a Discussion with the same number in another repository and GitHub is offline
- **THEN** the list shows two distinct IDs and source kinds in text and JSONL and each ID opens its own last observation without a provider request

#### Scenario: A server lacks the new commands
- **WHEN** a new client requests tracking and the server reports an unknown command
- **THEN** the client asks for a server upgrade without repeating the write

#### Scenario: Resume an older issue
- **WHEN** the maintainer upgrades with a pending issue promotion or publication and retries with the original inputs
- **THEN** the retry uses the original ID and reservation and the issue still has the original `work.item` output format

### Requirement: Promote the reviewed request from a Discussion

WHEN the maintainer approves the current promotion plan for a Discussion, the system SHALL link one discovery and one Draft in the selected writable bundle to the reviewed source.

#### Scenario: Review a precise request
- **WHEN** the maintainer previews a shorter title and a rationale for quiet hours
- **THEN** the preview shows the proposed content, Discussion link, destination and approval digest without writing to the bundle or ledger

#### Scenario: Stale preview
- **WHEN** the saved Discussion link changes after preview and before the first approval
- **THEN** the old digest is refused and the maintainer must review the new plan before any write

#### Scenario: Retry after a partial promotion
- **WHEN** the command stops after recording the discovery and the source title changes before the same approved request is retried
- **THEN** the retry uses the reserved plan exactly once and preserves any conflicting or edited document

### Requirement: Separate an accepted answer from verified delivery

WHEN a maintainer follows a Discussion through delivery, the system SHALL require a valid Ready handoff to publish the selected revision and matching merge evidence to report verified delivery.

#### Scenario: D73 An answer does not authorize delivery
- **WHEN** the maintainer records the Draft from answered Discussion 73 as revision 1 and selects that current revision for publication
- **THEN** the command requires a Ready revision and its verified handoff, writes no change and shows no verified delivery

#### Scenario: Recover publication after a lost reply
- **WHEN** publication of the reviewed revision succeeds but the reply is lost and the maintainer repeats the command
- **THEN** both results identify the same Discussion item, published change and reserved stream and exactly one change exists

#### Scenario: Verify quiet hours
- **WHEN** the reserved stream for revision 3 is closed as merged, the clean checkout is at the full merge commit and all required checks have fresh passing evidence at that commit
- **THEN** the item shows the change, revision 3, merge and verified result even if the answer is later removed

#### Scenario: Evidence without a confirmed merge
- **WHEN** checks pass but the reserved stream is open or the checkout has local edits
- **THEN** verification remains unknown even if the Discussion has an accepted answer

#### Scenario: Unrelated evidence
- **WHEN** the Discussion is answered but the passing checks belong to another merge or stream
- **THEN** the item does not show verified delivery

### Requirement: Inspect GitHub Projects for a tracked issue

WHEN a maintainer inspects the GitHub Projects of a tracked issue, the system SHALL show the visible unarchived project items for that issue with a separate confirmation reference for each selection and no saved changes.

#### Scenario: Choose from two boards
- **WHEN** the release and support boards both contain calendar issue 42
- **THEN** inspection shows each project ID, title, URL, item ID, issue identity, observation time and available Status separately
- **AND** the maintainer can distinguish the boards even if their titles match

#### Scenario: No visible items or no Status
- **WHEN** the issue has no visible active items or a visible item has no usable single-select field named Status
- **THEN** the first result is an empty selection and the second shows that item with Status unavailable

#### Scenario: Refuse a partial answer
- **WHEN** GitHub returns partial errors, another issue, invalid content, ambiguous identities, more than 20 active items or an incomplete page
- **THEN** the command explains the refusal and issues no confirmation reference

#### Scenario: Check local access first
- **WHEN** the work item is missing, belongs to another workspace, is a Discussion or lacks the required access
- **THEN** the command refuses the operation before it contacts GitHub or saves data

### Requirement: Confirm one GitHub Project item

WHEN a maintainer confirms an inspected GitHub Project item with write access, the system SHALL recheck the selection and save only the selected observation against the existing issue in that instance, project and workspace.

#### Scenario: Save one selection
- **WHEN** the maintainer confirms the release board alone
- **THEN** only that link is saved, the reply identifies the original work item and no issue, work item, intent, run or GitHub write is created

#### Scenario: Reject a stale selection
- **WHEN** the fresh read omits the selection, shows an archived item, fails access or differs from the preview in an identity, project URL, title or Status
- **THEN** confirmation fails without changing any saved link and asks for a new inspection

#### Scenario: Status changes back between reads
- **WHEN** release changes from Done to Open and back to Done between reads, all selected values match and no newer local save exists
- **THEN** confirmation accepts the observation without claiming that Status stayed constant

#### Scenario: Retry and refresh
- **WHEN** a reply is lost after a successful save and the same selection is confirmed again after a restart with unchanged GitHub data
- **THEN** the same link and work item return once with the original save time
- **AND** a fresh inspection and confirmation after a board change updates only that project's observation

#### Scenario: Concurrent changes
- **WHEN** confirmations overlap for two boards and one writer also retries an older observation of the release board
- **THEN** both distinct links survive, each project has at most one link and an older confirmation cannot overwrite a newer save

### Requirement: Keep GitHub Project observations separate from delivery

WHEN a maintainer lists saved GitHub Project links offline, the system SHALL show each last confirmed observation and its time for the selected work item independently of issue state, intent approval and delivery evidence.

#### Scenario: P42 Two boards disagree
- **WHEN** the release board says Done and support says In progress for the same open issue with no verified merge
- **THEN** both saved values appear after restart, the issue stays open, the work list contains the original item once and delivery remains unverified

#### Scenario: Preserve existing work
- **WHEN** a maintainer links a project during an interrupted promotion or publication, resumes the operation and then refreshes the project
- **THEN** the approval and published revision remain usable with the original evidence and each operation completes once

#### Scenario: Retain the last observation
- **WHEN** a later inspection omits the saved project or fails, or a local write fails before replacement
- **THEN** the previous observation remains available offline with its original time and no claim of current membership

### Requirement: Preserve existing work clients

WHEN a maintainer uses the GitHub Project commands, the system SHALL support text and versioned JSONL output while preserving existing work commands and their stored and public record formats.

#### Scenario: Read project records
- **WHEN** the maintainer requests JSONL for inspection, confirmation or offline listing
- **THEN** each result uses the registered `work.project` version `0.1.0` with the original work ID and distinguishes a preview from a saved observation

#### Scenario: Older client or server
- **WHEN** an old client lists work after a link is saved or a new client sends a project command to an old server
- **THEN** the old client reads the same issues and Discussions and the new client reports an unsupported command without replaying a write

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
