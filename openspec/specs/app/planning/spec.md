# app/planning Specification

## Purpose

Shows a team its targets, the order in which it expects to reach them and the work that moves toward each one, from the planning documents and the workflow ledger.

## Requirements

### Requirement: Planning data of a workspace
WHEN a user asks for the planning data of a workspace, the system SHALL give each active roadmap, milestone and workstream with its document, its exact type and its links. The system SHALL include a milestone that is on no roadmap.

#### Scenario: Milestone on no roadmap
- **WHEN** a workspace has a milestone and no roadmap
- **THEN** the reply has the milestone, and marks it as a milestone on no roadmap

#### Scenario: Workstream without a document
- **WHEN** the ledger has an effort of the kind `Workstream` and no document has its identifier
- **THEN** the reply shows the workstream with its registered title and says that it has no document

#### Scenario: New document
- **WHEN** a user saves a new milestone in the bundle
- **THEN** the next reply has the milestone, with no restart of the server

### Requirement: Work for a milestone
The system SHALL count for each milestone the distinct efforts, work items and pull requests that contribute to it in the ledger of the project, directly or through an effort. The system SHALL count each one only one time and SHALL show how many of the pull requests are merged.

#### Scenario: One pull request through two efforts
- **WHEN** two campaigns contribute to one milestone and one pull request belongs to both
- **THEN** the milestone counts one pull request and two efforts

#### Scenario: Link is withdrawn
- **WHEN** a user withdraws the only link from a campaign to a milestone
- **THEN** the milestone does not count the work of that campaign

#### Scenario: Circle of efforts
- **WHEN** two efforts contribute to each other and one of them contributes to a milestone
- **THEN** the system counts each effort one time and gives a reply

#### Scenario: Ledger cannot be read
- **WHEN** the ledger of the project is damaged
- **THEN** the planning view shows the documents and the reason why the work is unknown, and does not show zero

### Requirement: Source of the planning work
The planning data SHALL use one scope of the ledger at a time, private or shared, and SHALL name it in the reply. The scope SHALL be private when the user selects none, as for the ledger reports. The system SHALL NOT add the records of the two scopes together.

#### Scenario: Clone with no local records
- **WHEN** a second clone has only the shared journal and a user selects the shared scope
- **THEN** the planning data counts the published work

#### Scenario: Correction that is not published
- **WHEN** a user retracts a link locally and does not publish the retraction
- **THEN** the private scope does not count the link, and the shared scope counts it

#### Scenario: Private scope is empty
- **WHEN** the private scope has no record and the shared scope has some
- **THEN** the view says that the shared scope has records, and does not show only zeros

### Requirement: Result of a milestone
The system SHALL show a milestone as reached only when the latest valid outcome in the ledger for that milestone is `Achieved`, and SHALL show who recorded it and when. The system SHALL NOT derive the result from merged pull requests, from closed work items or from the target date.

#### Scenario: All work is merged
- **WHEN** each pull request of a milestone is merged and nobody recorded an outcome
- **THEN** the milestone is not reached

#### Scenario: Person who is not the owner
- **WHEN** a producer with a different name than the owner records that a milestone is reached
- **THEN** the view shows the milestone as reached, with the name of the producer and the name of the owner

#### Scenario: Outcome is corrected
- **WHEN** a user retracts the only outcome of a milestone, which is `Achieved`
- **THEN** the milestone is not reached

### Requirement: Target date of a milestone
WHILE the target date of a milestone is before the current date and the milestone is not reached, the system SHALL show the milestone as overdue. WHEN the target is a month, the target date SHALL be the last day of that month.

#### Scenario: Target is a month
- **WHEN** a milestone has the target `2027-01` and the current date is 2027-01-31
- **THEN** the milestone is not overdue, and it is overdue on 2027-02-01

#### Scenario: Day of the target
- **WHEN** the current date is the target date
- **THEN** the milestone is not overdue

#### Scenario: Reached late
- **WHEN** a milestone with a target in January is reached in February
- **THEN** the view shows it as reached and not as overdue

### Requirement: Roadmap view in Products
WHILE `Products` is selected and a project is open, the UI SHALL provide the view `Roadmap` next to `Catalog` and `Capabilities`. The view SHALL show the milestones of the selected roadmap in order with the confidence, the target date, the result and the work, and SHALL open the document of each one. The view SHALL NOT change a document.

#### Scenario: Follow a milestone to its work
- **WHEN** a user selects a milestone in the view
- **THEN** the detail shows its conditions, its owner, its workstream and the efforts that contribute to it

#### Scenario: No planning documents
- **WHEN** a project has no planning document
- **THEN** the view says what a milestone is and shows a document that the user can copy

#### Scenario: Keyboard and screen reader
- **WHEN** a user goes through the view with the keyboard and a screen reader
- **THEN** each milestone gives its position, its name, its result and its target as text, and no information is in the color only

#### Scenario: Ledger that cannot be read
- **WHEN** the ledger is damaged, or has a record of a newer version
- **THEN** the view shows the plan, says in plain words which of the two it is and what to do, and shows no path of the machine

### Requirement: Work that can be linked
WHEN a user asks for the work of a milestone, the system SHALL give the efforts, the work items and the pull requests that the project knows, each one time. The system SHALL say for each one whether it is linked to the milestone and to which other milestones it contributes, and SHALL name each source that it cannot read.

#### Scenario: Pull request from two sources
- **WHEN** the same pull request is in the ledger and in the sources of `Today`
- **THEN** the list has it one time, with its title

#### Scenario: Source that is not available
- **WHEN** the GitHub command is not available
- **THEN** the list has the efforts and the tracked work, and names the source that is missing

### Requirement: Change the links of a milestone
WHEN a user saves a selection of work for a milestone, the system SHALL add and remove the links in one step in the private ledger, with the reason and with the name of the person that the server knows. WHEN one part of the change is not possible, the system SHALL record no part of it and SHALL give the reason.

#### Scenario: Link two items
- **WHEN** a user selects one campaign and one work item and saves
- **THEN** the ledger has two active links and the milestone counts both

#### Scenario: New campaign
- **WHEN** a user gives the title of a new campaign and saves
- **THEN** the ledger has the campaign and its link to the milestone

#### Scenario: One link is refused
- **WHEN** a selection has one item that the ledger accepts and one that it refuses
- **THEN** the ledger has no new record, and the view keeps the selection and shows the reason

#### Scenario: Undo
- **WHEN** a user saves a change and selects `Undo`
- **THEN** the active links are the same as before the change, and the history has both changes

### Requirement: Record a result in the view
WHEN a user records the result of a milestone in the view, the system SHALL record an outcome with the status, the summary and the name of the person. The system SHALL NOT accept an empty summary.

#### Scenario: Milestone is reached
- **WHEN** a user selects `Achieved`, says how the conditions were checked and saves
- **THEN** the view shows the milestone as reached with the name of the person and the date
