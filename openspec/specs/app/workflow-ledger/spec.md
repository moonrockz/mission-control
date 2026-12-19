# app/workflow-ledger Specification

## Purpose

Trace a product idea from discovery through refinement, delivery and feedback. A campaign can deliver one revision while the product team continues to refine a later revision.

## Requirements

### Requirement: Intent before delivery
WHEN a user records discovery, refinement, a decision, deferral or withdrawal, the ledger SHALL retain the stable intent identity, revision, producer, time, source reference and approved rationale without requiring a branch, change or live run.

#### Scenario: Deferred idea
- **WHEN** a researcher records an idea and later defers it with a reason
- **THEN** the history shows both facts and no delivery run is created

#### Scenario: Refinement
- **WHEN** a team replaces a draft with a new revision
- **THEN** the earlier revision remains addressable and the history identifies the revision it preceded

### Requirement: Ready handoff
WHEN a user offers an intent revision for delivery, the ledger SHALL require the current Ready revision and evidence for the applicable workflow gate and bind the decision to the exact source digest and workflow digest.

#### Scenario: Changed input
- **WHEN** a user requests handoff for revision 3 after revision 4 replaces it
- **THEN** the ledger refuses stale evidence and records no new handoff

#### Scenario: Failed gate
- **WHEN** a Ready document lacks evidence for a required gate
- **THEN** the user receives the unmet condition and cannot establish a handoff through the ledger

#### Scenario: Delivery starts
- **WHEN** a change takes revision 3 and the author later refines revision 4
- **THEN** the change still refers to revision 3 and revision 4 requires its own readiness decision

### Requirement: Independent relationships
WHEN a user links an effort, work item, run, intent revision or artifact, the ledger SHALL retain typed, project-qualified identities and relationship history without altering the live run hierarchy.

#### Scenario: Overlapping groups
- **WHEN** one campaign change contributes to an epic, a sprint, a spree and a feature push
- **THEN** each group can find that change and its run has only its original execution parent

#### Scenario: Two repositories
- **WHEN** pull request 12 in each of two repositories contributes to one effort
- **THEN** both references remain distinct and removing one link preserves its earlier history

#### Scenario: Another attempt
- **WHEN** a team starts a second run of a campaign
- **THEN** the campaign retains both run identities and outcomes

### Requirement: Source authority
WHEN the ledger records a delivery or outcome observation, the system SHALL identify the source, source revision and observation time, suppress repeated identical facts and preserve corrections and subsequent feedback.

#### Scenario: Release and feedback
- **WHEN** a merged pull request appears twice and a release later produces a new discovery
- **THEN** the report counts one merge and links the discovery to its originating release and intent revision

#### Scenario: Disagreement
- **WHEN** a recorded merge claim conflicts with current forge evidence
- **THEN** the report exposes the discrepancy without changing forge status or authorizing a gate

### Requirement: Explicit publication
WHEN a user requests publication, the system SHALL preview and publish only explicitly selected shareable fields under `wf/` streams to the configured state journal branch (defaulting to `__mission-control__`, while honoring an explicit legacy `[workflow_ledger].branch` such as `workflow-ledger`) and distinguish local, pending, published and conflict results.

#### Scenario: Private run
- **WHEN** a local run contains a prompt, raw log, private path and a blocked action
- **THEN** none of those fields or the raw live run enter the preview or Git tree and the original remains outside Git

#### Scenario: Offline retry
- **WHEN** a user retries the same selected batch after losing connectivity
- **THEN** the batch stays pending until acknowledged and appears once on the shared branch

#### Scenario: Rejected reconciliation
- **WHEN** a second clone proposes an incompatible disposition of the same revision
- **THEN** both histories remain recoverable and the rejected decision stays out of shared reports

#### Scenario: Default consolidated branch publication
- **WHEN** a repository enables `[state_store]` with default settings and confirms a workflow ledger publication preview
- **THEN** the shareable facts publish under `wf/` streams on `__mission-control__` without disturbing other namespaces

#### Scenario: Legacy explicit workflow-ledger branch preserved
- **WHEN** a repository explicitly sets `[workflow_ledger] enabled = true` and `branch = "workflow-ledger"` without configuring `[state_store]`
- **THEN** publication continues targeting `workflow-ledger` without silent migration

### Requirement: Opt-in access
WHEN a user reads ledger status or requests a portable report through the CLI, the system SHALL return project-scoped text or versioned JSON with source freshness and perform no implicit publication.

#### Scenario: Disabled journal
- **WHEN** a project has no shared journal configured
- **THEN** a local query leaves Git references, the factory ledger, live runs and forge records unchanged

#### Scenario: Unavailable adapter
- **WHEN** a target lacks a requested persistence adapter
- **THEN** the operation reports the unsupported capability without changing another store

### Requirement: Declared kinds of effort
WHEN a user registers an effort with a kind that the workspace declares as a subclass of `mc:Effort`, the ledger SHALL record the IRI and the label of the kind and its nearest built-in ancestor. IF the kind is not declared, THEN the ledger SHALL refuse the registration and name the kinds that it accepts.

#### Scenario: Declared kind
- **WHEN** a workspace declares `Discovery Track` as a subclass of `mc:Effort` and a user registers an effort with that kind
- **THEN** each ledger report shows the effort with the kind `Discovery Track`

#### Scenario: Spelling mistake
- **WHEN** a user registers an effort with the kind `Epik`, which no file declares
- **THEN** the ledger records nothing, and the message names `Epic` and the declared kinds

### Requirement: Recorded kinds stay readable
WHEN the ledger reads a recorded effort, the ledger SHALL give the kind as it was recorded, also when the declaration is changed or removed. IF a record has a kind that this version does not know, THEN the ledger SHALL keep its text and read the other records.

#### Scenario: Declaration is removed
- **WHEN** a user removes the declaration of `Discovery Track` after an effort with that kind was registered
- **THEN** the report still shows the effort with the kind `Discovery Track`

#### Scenario: Records of an earlier version
- **WHEN** the ledger reads a record that v0.18.0 wrote with the kind `FeaturePush`
- **THEN** the effort has the kind `FeaturePush`, and its links and history are complete

#### Scenario: Kind of a later version
- **WHEN** the ledger reads a record whose kind is an unknown text or an unknown constructor
- **THEN** the report shows the effort with that kind, and the other records of the project are complete

#### Scenario: Damaged declared kind
- **WHEN** the ledger reads a record with a declared kind that has no IRI
- **THEN** the ledger reports a corrupt record and does not show it as an unknown kind

### Requirement: Identity of an effort
WHEN a link or an observation names an effort that the project registered, the ledger SHALL use the kind of the registration in the new record. IF the given kind is not the kind of the registration, THEN the ledger SHALL refuse the record and name the registered kind. The identity of a declared kind SHALL be its IRI.

#### Scenario: Label changes after the registration
- **WHEN** a user registers the effort `E1` with the kind `Discovery Track`, changes the label of that class to `Research Track`, and links a work item to `effort:Research Track:E1`
- **THEN** the progress of `E1` counts the work item, and the report still shows `Discovery Track`

#### Scenario: Link after the declaration is removed
- **WHEN** a user removes the declaration and links a work item to `effort:Discovery Track:E1`
- **THEN** the ledger accepts the link and the progress of `E1` counts it

#### Scenario: Wrong kind
- **WHEN** the effort `E1` is an `Epic` and a user links a work item to `effort:sprint:E1`
- **THEN** the ledger records nothing, and the message says that `E1` is an `Epic`

### Requirement: Effort references with a declared kind
WHEN a user gives an effort as `effort:<kind>:<id>`, the command SHALL read the text after the last colon as the identifier and all text before it as the kind.

#### Scenario: Kind given as an IRI
- **WHEN** a user links a work item to `effort:urn:acme:track:E1`
- **THEN** the command reads the kind `urn:acme:track` and the identifier `E1`

### Requirement: Publication of declared kinds
IF the IRI, the label or the text of a kind has a private local path, THEN the ledger SHALL NOT publish the effort, or a link or observation that names it, and SHALL give the reason in the preview without the path.

#### Scenario: Private path in the IRI of a kind
- **WHEN** a user selects an effort whose declared kind has the IRI `file:///home/alice/private/track` for publication
- **THEN** the preview excludes the effort as a private path, and neither the preview nor the journal has the text of the IRI

#### Scenario: Kind with a public IRI
- **WHEN** a user publishes an effort whose kind has the IRI `https://acme.example/terms#DiscoveryTrack`
- **THEN** a second clone that reads the journal shows the effort with the same kind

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

### Requirement: No record is lost in silence
WHEN the ledger opens its private records, the ledger SHALL keep each line that has a line ending, also when it cannot read the line, except in a last group of lines that a stopped write did not finish. IF the end of a file is not complete, THEN the ledger SHALL save a copy of the incomplete part before it removes it.

#### Scenario: Damaged last record
- **WHEN** a file has three complete lines and the third one has no valid JSON
- **THEN** the read fails with the number of that line, and the file has the same bytes as before

#### Scenario: Last record of a newer format
- **WHEN** the last complete line has a format number that this version does not know
- **THEN** the read says that a newer version wrote the record, and the file has the same bytes as before

#### Scenario: Stopped write
- **WHEN** a process stops in the middle of a write and leaves a last line with no line ending
- **THEN** the next read gives all earlier records, and a copy of the incomplete line exists

#### Scenario: Editor removes the last line ending
- **WHEN** the last line is a valid record with the next position and has no line ending
- **THEN** the ledger keeps the record and adds the line ending

#### Scenario: Stopped write of a group
- **WHEN** one change has four records and a process stops after the second one
- **THEN** the next read gives no record of that change, and a copy of the two lines exists

### Requirement: Damage and newer records
WHEN the ledger cannot read a record, the ledger SHALL tell a person whether the record is damaged or whether a newer version possibly wrote it. A readable envelope with a higher version number, or with an unknown name of a record, an entity, a relation or a status, SHALL count as possibly newer.

#### Scenario: Unknown entity
- **WHEN** a valid link record names an entity with the unknown name `Sprint Goal`
- **THEN** the message says that a newer version possibly wrote the record and that an update can read it

#### Scenario: Missing field
- **WHEN** a link record has a known name and no target
- **THEN** the message says that the record is damaged and names the missing field

### Requirement: Marker of a record that was set aside
WHEN the ledger reads a marker, the ledger SHALL keep the positions of all other records and SHALL use them as before. The reports and the planning data of the project SHALL give the number of the records and discoveries that were set aside.

#### Scenario: Marker between two links
- **WHEN** record 12 is a marker and records 11 and 13 are links
- **THEN** both links count, they keep the positions 11 and 13, and the report says that one record was set aside

#### Scenario: Marker at the end
- **WHEN** the last record of a file is a marker and a user adds a link
- **THEN** the ledger accepts the link at the next position

#### Scenario: Report from before the repair
- **WHEN** a user read a report, repaired record 12 and reads the report again
- **THEN** the second report has the data from after the repair

#### Scenario: Marker is private
- **WHEN** a user publishes the records of a project that has a marker
- **THEN** the preview and the journal have no marker and no text from the damaged record

### Requirement: Handoff after a repair
IF a record of a discovery was set aside, THEN the ledger SHALL refuse a handoff of that discovery until a user records a new revision. The new revision SHALL NOT have a number that a lost record possibly had. IF a record of the links was set aside, THEN the ledger SHALL refuse earlier facts of the ledger as evidence for a gate.

#### Scenario: Lost withdrawal
- **WHEN** the withdrawal of a discovery was damaged and set aside, and a user offers its revision 2 for delivery
- **THEN** the ledger refuses and asks for a new revision

#### Scenario: Number of the new revision
- **WHEN** revision 2 is the last readable one, one later record is a marker, and a user records a new revision
- **THEN** the new revision has the number 4

#### Scenario: Lost dispute
- **WHEN** one record of the links is a marker, and a handoff has a fact from before the marker as evidence
- **THEN** the ledger refuses and asks the user to record that fact again

### Requirement: Holds after a repair
IF a record about archived runs was set aside, THEN the ledger SHALL refuse to remove the local data of an archived run until a user records a new disposition or a new hold for that run.

#### Scenario: Lost hold
- **WHEN** the record of a hold was damaged and set aside, and a user removes the local data of that run
- **THEN** the ledger refuses, removes nothing and asks for a new disposition or hold
