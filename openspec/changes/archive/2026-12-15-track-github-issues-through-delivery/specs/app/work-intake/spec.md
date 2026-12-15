# Spec Delta

## Purpose

Let a maintainer follow a selected external issue from a private work item to
the evidence for a delivered change. Tracking alone is a useful stopping point.

## ADDED Requirements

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
