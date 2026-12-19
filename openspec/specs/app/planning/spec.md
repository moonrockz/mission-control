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
The system SHALL count for each milestone the distinct efforts, work items and pull requests that contribute to it in the ledger of the project, directly or through an effort, and the work items and pull requests of its counterparts. The system SHALL count each one only one time and SHALL show how many of the pull requests are merged.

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
The system SHALL show a milestone as reached only when the latest valid outcome in the ledger for that milestone is `Achieved`, and SHALL show who recorded it and when. The system SHALL NOT derive the result from merged pull requests, from closed work items, from the state of a counterpart or from the target date.

#### Scenario: All work is merged
- **WHEN** each pull request of a milestone is merged and nobody recorded an outcome
- **THEN** the milestone is not reached

#### Scenario: Person who is not the owner
- **WHEN** a producer with a different name than the owner records that a milestone is reached
- **THEN** the view shows the milestone as reached, with the name of the producer and the name of the owner

#### Scenario: Outcome is corrected
- **WHEN** a user retracts the only outcome of a milestone, which is `Achieved`
- **THEN** the milestone is not reached

#### Scenario: GitHub milestone is closed
- **WHEN** somebody closes the GitHub milestone that a milestone maps to and nobody recorded an outcome
- **THEN** the milestone is not reached, and the view shows the counterpart as closed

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

### Requirement: Roadmaps and milestones in Delivery
WHEN a user opens Delivery, the UI SHALL offer Roadmaps and Milestones before Build and Review across the entire suite with an optional project filter. The view SHALL show the milestones of the selected roadmap in order with the confidence, the target date, the result and the work, and SHALL open the document of each one. The view SHALL change no part of a document except the field `maps_to` of a milestone, and only after the user confirms the change.

#### Scenario: Shared milestone
- **WHEN** a user expands a milestone on either of two roadmaps
- **THEN** the progress line shows its position or a checkmark for a recorded achievement, and the summary opens the same attached work in Milestones with a way back to that roadmap

#### Scenario: Independent milestone
- **WHEN** a milestone belongs to no roadmap
- **THEN** Milestones includes it, with its work items and pull requests, even without an external mapping

#### Scenario: Work from multiple sources
- **WHEN** an issue contributes through a mapping and a direct link
- **THEN** the list shows it once with its available title, state and source, and an unknown state never counts as closed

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

### Requirement: Milestone with no counterpart
WHILE a milestone has no counterpart, the system SHALL show it as complete, with no warning and no missing source. WHILE no milestone of a workspace has a counterpart, the system SHALL NOT read a platform for the planning data.

#### Scenario: Computer without GitHub
- **WHEN** a user opens the view on a computer without the GitHub command, and no milestone has a counterpart
- **THEN** the view shows the plan, the work and the results, and says nothing about GitHub as a problem

#### Scenario: Offer of a mapping
- **WHEN** a user opens a milestone with no counterpart that can be changed
- **THEN** the detail has one control to map it, and no text that says that something is missing

### Requirement: Work of a counterpart
WHEN the system reads a counterpart, the system SHALL count its issues as work items and its pull requests as pull requests of the milestone, as if a person had linked each one. The system SHALL count an item one time when it is also in the ledger or in a second counterpart, and SHALL count a pull request as merged when the platform or the ledger says so.

#### Scenario: Issue that a person also linked
- **WHEN** a person tracked an issue and linked it to the milestone, and the issue is also in the GitHub milestone
- **THEN** the milestone counts one work item

#### Scenario: Pull request that a campaign also has
- **WHEN** a pull request belongs to a campaign that contributes to the milestone, and it is also in the GitHub milestone
- **THEN** the milestone counts one pull request

#### Scenario: Work for a mapped issue
- **WHEN** the ledger has a pull request that contributes to a tracked issue, and only the GitHub milestone has the issue
- **THEN** the milestone counts the issue and the pull request

#### Scenario: Issue tracked in a second workspace
- **WHEN** a project has two workspaces and a person tracked the issue in the other one
- **THEN** the milestone counts the issue one time

#### Scenario: Ledger cannot be read
- **WHEN** the ledger of the project is damaged and GitHub can be read
- **THEN** the work of the milestone is unknown with the reason, and the counterpart still shows its own counts

### Requirement: Facts of a counterpart
The system SHALL show for each counterpart its platform, its title, whether it is open or closed, how many of its issues are closed, how many of its pull requests are merged, and the time of the read. The system SHALL open its address on the platform.

#### Scenario: Issues are closed
- **WHEN** a GitHub milestone has 14 issues with 9 closed and 5 pull requests with 4 merged
- **THEN** the detail of the milestone shows 9 of 14 issues closed and 4 of 5 pull requests merged

#### Scenario: Repository has a new name
- **WHEN** the repository of a GitHub milestone has a new name and GitHub follows the earlier address
- **THEN** the counterpart shows its facts with its current address

### Requirement: Read of the counterparts
The system SHALL give the plan without a wait for a platform, with the counterparts as they were at the latest read. WHEN a user opens the view, the system SHALL read each counterpart whose facts are older than one minute, and WHEN a user selects `Refresh`, it SHALL read each one. It SHALL then show the new counts. The system SHALL NOT read a platform while no user asks for the plan.

#### Scenario: Change in GitHub
- **WHEN** a user adds an issue to the GitHub milestone and then selects `Refresh`
- **THEN** the milestone counts the issue, with no restart of the server

#### Scenario: Slow platform
- **WHEN** GitHub does not answer for some seconds
- **THEN** the view shows the plan and the work of the ledger at once, and says that it reads GitHub

#### Scenario: Refresh during a read
- **WHEN** a user adds an issue in GitHub and selects `Refresh` while an earlier read still runs
- **THEN** the view ends with the facts of a read that started after the request

#### Scenario: Many requests
- **WHEN** two views and a command ask for a refresh at the same time
- **THEN** the server runs at most 4 reads at one time, and reads no counterpart two times for requests that came before its read started

### Requirement: Counterpart that cannot be read
IF the system cannot read a counterpart, THEN the system SHALL name it with the reason in plain words and SHALL say that the counts of the milestone do not have all of its work. WHERE an earlier read is known, the system SHALL keep its facts and its counts and SHALL show their time. The system SHALL NOT show the work of that counterpart as zero.

#### Scenario: First read fails
- **WHEN** a milestone has 2 linked work items and the GitHub command is not signed in
- **THEN** the milestone shows 2 work items, says that the work in GitHub is not counted, and says how to sign in

#### Scenario: Later read fails
- **WHEN** the system read a counterpart at 10:00 and the read at 11:00 fails
- **THEN** the milestone keeps the counts of 10:00, and the view shows that time and the reason

#### Scenario: Counterpart does not exist
- **WHEN** GitHub has no milestone at the address, or the login cannot see it
- **THEN** the view says both possible reasons, and the other counterparts and milestones have their facts

#### Scenario: Platform without a reader
- **WHEN** a milestone maps to an address of a platform that has no reader
- **THEN** the view shows the address as a link and says that Mission Control cannot count its work

### Requirement: Limits of a read
The system SHALL read at most 1,000 issues and 1,000 pull requests of one counterpart, and at most 50 counterparts in one refresh, with the ones first that it did not read for the longest time. IF a counterpart has more items, THEN the system SHALL show the totals that the platform gives, SHALL count none of its items and SHALL say why.

#### Scenario: More counterparts than the limit
- **WHEN** a plan has 60 counterparts and a user selects `Refresh` two times
- **THEN** each counterpart was read one time or more, and after the first refresh the view names the ones that it did not read

#### Scenario: Very large milestone
- **WHEN** a milestone maps to a GitHub milestone with 5,000 issues
- **THEN** the counterpart shows 5,000 issues, and the milestone says that it counts none of them and that the limit is 1,000

### Requirement: Platforms are equal
The system SHALL use the same rules for the counterparts of each platform that it can read. The system SHALL use the word of the platform for its concept, such as `GitHub milestone`.

#### Scenario: Second platform
- **WHEN** a test adds a reader for a second platform with its own word and its own addresses
- **THEN** a milestone that maps to it counts its work, shows that word and accepts the mapping in the view, with no other change

### Requirement: Select a counterpart
WHEN a user starts to map a milestone, the system SHALL give the counterparts that the milestone has and the open ones that each platform offers for the project, with their titles and due dates. The system SHALL accept an address that the user writes. IF the list is not available, THEN the system SHALL give the reason and SHALL still accept an address.

#### Scenario: Select from the list
- **WHEN** the project has the remote `origin` on GitHub and the user starts to map a milestone
- **THEN** the list has the open milestones of that repository, and the ones that the milestone has are selected

#### Scenario: Counterpart is closed
- **WHEN** a milestone maps to a GitHub milestone that is closed and the user starts to change the mapping
- **THEN** the list has that counterpart, and the user can remove it

#### Scenario: GitHub is not available
- **WHEN** the GitHub command is not available
- **THEN** the user can write an address, and the preview says that nobody checked it

### Requirement: Change of a mapping
WHEN a user selects or removes counterparts, the system SHALL show the file and its exact lines before and after. WHEN the user confirms, the system SHALL change only the field `maps_to` and SHALL keep each other byte of the document. IF the document changed after the preview, THEN the system SHALL write nothing and SHALL show a new preview.

#### Scenario: Map a GitHub milestone
- **WHEN** a user selects a GitHub milestone, looks at the preview and confirms
- **THEN** the document has its address in `maps_to`, and the view counts its work

#### Scenario: Cancel
- **WHEN** a user closes the preview without a confirmation
- **THEN** the document has no change

#### Scenario: Document changed in an editor
- **WHEN** somebody saves the document between the preview and the confirmation
- **THEN** the system writes nothing and shows the preview for the new text

#### Scenario: Remove a mapping
- **WHEN** a user removes the only counterpart of a milestone and confirms
- **THEN** the document has no field `maps_to`, and the milestone keeps its linked work and its result

#### Scenario: Declared kind of milestone
- **WHEN** a user maps a document of the declared type `Release Gate`
- **THEN** the mapping is saved, and the work of the counterpart counts for the `Release Gate`

### Requirement: Document that cannot be changed
IF a milestone is in a source that is read-only, such as a mounted bundle, THEN the system SHALL NOT change its document, and SHALL show the text that a person can add to it.

#### Scenario: Milestone in a mount
- **WHEN** a user starts to map a milestone of a mounted bundle and selects a GitHub milestone
- **THEN** the view says that the document is read-only here and gives the lines of `maps_to` to copy

### Requirement: A mapping is not a tool of an agent
The system SHALL NOT give the change of a mapping as a tool to an agent. The system SHALL NOT write to a platform when it reads, maps or counts a counterpart.

#### Scenario: Agent asks for the tools
- **WHEN** an agent lists the tools of Mission Control
- **THEN** the list does not have the change of a mapping

#### Scenario: Calls to GitHub
- **WHEN** a user maps a milestone, refreshes the plan and removes the mapping
- **THEN** each call to the GitHub command is one of the fixed reads

### Requirement: Review a new GitHub milestone
WHEN a person starts creation from a milestone in Delivery, the system SHALL prefill the editable title, description and target date. The system SHALL let the person clear the description or date. IF the target is a month, THEN the system SHALL require a day or an empty date. The review SHALL show the GitHub login, destination repository on github.com and exact fields to send. The system SHALL NOT send plan text to GitHub during review.

#### Scenario: Work across projects
- **WHEN** a person opens a milestone of a declared subtype from Milestones with no repository selected
- **THEN** the person can enter the owner and repository and review the new milestone without leaving Delivery

#### Scenario: Choose the date to publish
- **WHEN** a milestone has a title, a description and the target month 2027-03
- **THEN** the form shows all three and the person can choose a specific date or clear the month before review

#### Scenario: No publication
- **WHEN** a person cancels the review or only refreshes the plan
- **THEN** the system creates nothing and keeps the plan as it was

### Requirement: Confirm one external write
WHEN a person confirms a current review, the server SHALL create one open GitHub milestone with only the reviewed fields. IF the review has expired, was used, or the source document, permission, destination, login or fields have changed, THEN the server SHALL refuse that confirmation before the write. The system SHALL NOT expose creation as an agent tool or a general GitHub command.

#### Scenario: Repeated confirmation
- **WHEN** two requests confirm the same review
- **THEN** the server submits at most one creation request

#### Scenario: Change accounts
- **WHEN** the active GitHub login changes before confirmation
- **THEN** the system refuses to create the milestone and requires a fresh review

#### Scenario: Source changed
- **WHEN** the document changes between review and confirmation
- **THEN** the system requires a new review and sends no creation request

#### Scenario: Restricted workspace
- **WHEN** the project is a demo or the person cannot edit the source
- **THEN** creation is unavailable and the system gives the reason

### Requirement: Map a created GitHub milestone
WHEN GitHub confirms creation, the system SHALL give the address and offer the existing mapping preview. The system SHALL require separate confirmation to change the document and SHALL preserve the milestone result. IF the response is uncertain, THEN the system SHALL direct the person to check GitHub before another attempt and SHALL NOT retry the write automatically.

#### Scenario: Save the mapping
- **WHEN** GitHub returns number 7 for acme/billing and the person confirms the local preview
- **THEN** the document includes `https://github.com/acme/billing/milestone/7` and the usual refresh counts the work

#### Scenario: Keep the address
- **WHEN** creation succeeds but the local edit fails or is cancelled
- **THEN** the user can use the returned address to map later without creating a second GitHub milestone

#### Scenario: Lost response
- **WHEN** the request times out after submission
- **THEN** the system reports uncertainty, names the repository and leaves the document unchanged
