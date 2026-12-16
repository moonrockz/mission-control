# Spec Delta

## ADDED Requirements

### Requirement: Milestones in the ledger
The ledger SHALL accept `milestone:<id>` as the target of a `contributes-to` link from an effort, a work item, a pull request or a release, and as the subject of an outcome. The ledger SHALL refuse a milestone as the source of a link.

#### Scenario: Campaign contributes to a milestone
- **WHEN** a user links `effort:campaign:github-intake` to `milestone:traceable-intake` with the relation `contributes-to`
- **THEN** the milestone counts the campaign and its work

#### Scenario: Milestone as a source
- **WHEN** a user links `milestone:beta` to an effort
- **THEN** the ledger records nothing, and the message says that work contributes to a milestone

### Requirement: Milestone of a new record
WHEN a user names a milestone in a new link or outcome, the ledger SHALL look for that identifier in the active and the archived milestone documents. IF there is not exactly one document, or it is archived, THEN the ledger SHALL record nothing and SHALL name the identifiers that exist or the documents that it found. This check SHALL NOT depend on the profile `planning`.

#### Scenario: Spelling mistake
- **WHEN** a user links work to `milestone:traceable-intke`, which no document has
- **THEN** the ledger records nothing, and the message names `traceable-intake`

#### Scenario: Identifier of an archived milestone
- **WHEN** an archived milestone and an active milestone have the id `beta`, and a user links work to `milestone:beta` in a workspace without the profile `planning`
- **THEN** the ledger records nothing, and the message names both documents

#### Scenario: Only an archived milestone
- **WHEN** the only milestone with the id `beta` is archived and a user records an outcome for it
- **THEN** the ledger records nothing, and the message says that the milestone is archived

#### Scenario: Document is removed later
- **WHEN** a user removes the document of a milestone that has links
- **THEN** the history and the reports still show the links with the identifier

### Requirement: Publication of milestone records
WHEN a user selects a link or an outcome of a milestone for publication, the ledger SHALL publish the identifier of the milestone and SHALL NOT publish the path or the text of its document.

#### Scenario: Second clone
- **WHEN** a second clone with the same documents reads the shared journal and selects the shared scope
- **THEN** its planning data counts the published work for the milestone

### Requirement: Workstream as a kind of effort
The ledger SHALL accept `workstream` as a built-in kind of effort. WHEN a workspace declares a subclass of `Workstream`, the ledger SHALL record `Workstream` as the nearest built-in ancestor of that kind.

#### Scenario: Campaign in a workstream
- **WHEN** a user links `effort:campaign:github-intake` to `effort:workstream:work-intake` with the relation `contributes-to`
- **THEN** the progress of the workstream counts the work of the campaign

#### Scenario: Declared workstream
- **WHEN** a user registers an effort with the declared kind `Platform Stream`, a subclass of `Workstream`
- **THEN** the planning data shows the effort as a workstream with the kind `Platform Stream`

### Requirement: No new feature push
IF a user names an effort of the kind `feature-push` that no private record of the project has, in a registration, a link or an outcome, THEN the ledger SHALL record nothing and SHALL name the kinds that it accepts. WHEN a private record of the project has the effort with this kind, the ledger SHALL read it and accept links and observations for it.

#### Scenario: New registration
- **WHEN** a user registers an effort with the kind `feature-push`
- **THEN** the message says that the kind accepts no new effort and names `epic` and `campaign`

#### Scenario: Link to an effort that the ledger does not have
- **WHEN** a user links work to `effort:feature-push:s` and no record has the effort `s`
- **THEN** the ledger records nothing, and a later registration of `s` as an epic starts with correct links

#### Scenario: Effort with links and no registration
- **WHEN** an earlier version recorded a link to `effort:feature-push:q3` with no registration, and a user links more work to it
- **THEN** the ledger accepts the link

#### Scenario: Effort of an earlier version
- **WHEN** a user links work to a feature push that v0.18.0 recorded
- **THEN** the ledger accepts the link, and the progress counts it

#### Scenario: Repeated command
- **WHEN** a script repeats the registration of a recorded feature push with the same data
- **THEN** the command succeeds and records nothing new
