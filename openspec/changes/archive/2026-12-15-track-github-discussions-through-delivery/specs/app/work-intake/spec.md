# Spec Delta

## ADDED Requirements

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
