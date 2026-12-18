# app/ledger-repair Specification

## Purpose

Find damaged private records of a project, and give a person a safe way to get the readable records back. A repair never changes a readable record and never removes the only copy of a damaged one.

## Requirements

### Requirement: Automatic check
WHEN the server opens a project for the first time after its start, and WHEN a read of its private records fails, the server SHALL check all private ledger files of that project with no request. The check SHALL NOT delay the reply to a different request.

#### Scenario: Start of the server
- **WHEN** a record was damaged while no server was running and a user opens the project
- **THEN** the user sees the result of the check without the start of a command

#### Scenario: Decision is necessary
- **WHEN** the check finds a damaged record that the server cannot repair alone
- **THEN** `Today` shows one item for the project that opens the repair screen

### Requirement: Automatic repair
WHEN the automatic check finds a fault that has exactly one repair without a loss, the server SHALL make that repair with no confirmation and SHALL tell the user what it did. The server SHALL limit these repairs to the exact restore of a published record, an equal line, a missing last line ending, the receipts, and the description of the store.

#### Scenario: Published record
- **WHEN** record 7 is damaged and exactly one shared record belongs to its position
- **THEN** the server restores it, keeps a copy of the file, and the view gives a note with `Undo`

#### Scenario: Mixed faults
- **WHEN** record 7 was published and record 12 was not
- **THEN** the server restores record 7, and record 12 waits for the decision of a person

#### Scenario: Loss
- **WHEN** a repair sets a record aside, selects between two records or restores a record without all of its values
- **THEN** the server does not make it without a confirmation

#### Scenario: Undone repair
- **WHEN** a user undoes an automatic repair
- **THEN** the server does not make the same repair again without a confirmation

### Requirement: Check of all private records
WHEN a user asks for a check, the server SHALL read all private ledger files of the project and SHALL give each damaged record with its file, its position, the reason and the text that is still readable. The check SHALL change no file.

#### Scenario: Two damaged records
- **WHEN** records 12 and 30 of the links are damaged
- **THEN** one check gives both, and not only the first one

#### Scenario: Good records
- **WHEN** no record is damaged
- **THEN** the check says so and gives the number of records

#### Scenario: Missing description
- **WHEN** the folder has files with records and no description of the store
- **THEN** the check reports the missing description, and the project does not look empty

#### Scenario: Newer record
- **WHEN** record 5 is possibly of a newer version and record 12 is damaged
- **THEN** the check names both, and it offers a repair only for record 12

### Requirement: Preview of a repair
WHEN a user asks for a repair, the server SHALL give a preview with the choice for each damaged record, the records that it restores or sets aside, and the links and results that count after the repair. The server SHALL change no file for that repair before the user confirms the preview.

#### Scenario: Changed file
- **WHEN** a ledger file changes after the preview and before the confirmation
- **THEN** the server refuses the confirmation, changes nothing and gives a new preview

#### Scenario: Changed shared records
- **WHEN** the preview restores record 7 and a new version of the shared records arrives before the confirmation
- **THEN** the server refuses the confirmation if the new lines of the repair are different, and gives a new preview

#### Scenario: Discovery that is open again
- **WHEN** the damaged record belongs to a discovery
- **THEN** the preview shows the state, the revisions and the handoffs of that discovery after the repair

#### Scenario: Earlier version is open
- **WHEN** a server of an earlier version runs for the instance and a user confirms a repair with a newer command
- **THEN** the command changes nothing and asks the user to stop that server first

#### Scenario: Link that counts again
- **WHEN** the damaged record possibly withdrew a link
- **THEN** the preview says that links can count again and lists the active links of the project

### Requirement: Restore from the shared records
WHEN exactly one shared record belongs to the position of the damaged record, the server SHALL offer to restore it and SHALL select this choice first. The restored record SHALL have the same position, identifier, producer, times and content as the published one. The preview SHALL name each value that the shared record does not have.

#### Scenario: Published link
- **WHEN** record 12 is a link that the project published
- **THEN** after the repair the link is at position 12 with its first producer and date, and no marker exists

#### Scenario: Workspace of a handoff
- **WHEN** the damaged record is a published handoff
- **THEN** the preview says that the restored record does not have its workspace

#### Scenario: Two records for one position
- **WHEN** the receipts connect two shared records with position 40, or the shared record is already at a different position
- **THEN** the server does not offer to restore it

#### Scenario: Readable part disagrees
- **WHEN** the damaged line has a readable fact identifier that is not the one of the shared record
- **THEN** the server does not offer to restore it

#### Scenario: Not certain
- **WHEN** a shared record has the same title as the damaged one and no receipt or identifier connects them
- **THEN** the server does not offer to restore it

#### Scenario: Shared records are not available
- **WHEN** the machine has no copy of the shared records
- **THEN** the preview says so and offers to set the record aside

### Requirement: Set a record aside
WHEN a user confirms that a record is set aside, the server SHALL put a marker at its position with the time, the reason and the name of the person. The server SHALL leave the bytes of each other record as they were.

#### Scenario: Other records
- **WHEN** record 12 of 40 is set aside
- **THEN** the other 39 lines of the file have the same bytes as before

#### Scenario: One record of a group
- **WHEN** one change wrote records 11 to 14 and only record 12 is damaged
- **THEN** the other three records are readable after the repair, and the preview says that one part of that change is missing

#### Scenario: Line that is there two times
- **WHEN** line 12 is in the file two times with the same bytes
- **THEN** the repair removes the second one and puts no marker

#### Scenario: Two different records with one position
- **WHEN** two readable records have position 12 and they are not equal
- **THEN** the check names both, and the user selects the one that stays

#### Scenario: First record of a discovery
- **WHEN** the first record of a discovery is damaged and cannot be restored
- **THEN** the preview says that the other records of that discovery have no start, gives their number, and offers only to set the discovery aside as one unit

#### Scenario: Record of a possibly newer version
- **WHEN** a user explicitly says that a possibly newer record is damaged
- **THEN** the preview warns that an update could read it and then offers the same choices

### Requirement: Other files of the ledger
WHEN the file of receipts or the description of the store is damaged, the repair SHALL build it again from the readable records and the shared records. IF the records do not show that this version can read the store, THEN the server SHALL refuse to build the description.

#### Scenario: Receipts
- **WHEN** the file of receipts is damaged and the project published six records
- **THEN** after the repair the file connects the same six positions with their shared records

#### Scenario: Newer store
- **WHEN** the description of the store is damaged and one line has a newer format number
- **THEN** the server changes nothing and asks the user to update Mission Control

### Requirement: Copy before a change
WHEN a user confirms a repair, the server SHALL save a copy of each file that it changes before the first change, in the private folder of the project. IF it cannot save a copy, THEN the server SHALL change nothing. The server SHALL NOT delete a copy.

#### Scenario: Full disk
- **WHEN** the copy fails because the disk is full
- **THEN** the repair stops with the reason and each ledger file has the same bytes as before

#### Scenario: Stopped repair
- **WHEN** the process stops after the first of two files
- **THEN** each file is complete, the copies exist, the next check shows the damage that remains, and the user can undo the repair

#### Scenario: Damage that stays
- **WHEN** record 5 is possibly newer and the user repairs record 12
- **THEN** the repair of record 12 stays, and the check then shows only record 5

### Requirement: Undo of a repair
WHEN a user undoes a repair, the server SHALL put the copies back. IF a file changed after the repair, THEN the server SHALL refuse and say why.

#### Scenario: Undo at once
- **WHEN** a user undoes a repair and nobody added a record
- **THEN** each file has the bytes from before the repair

#### Scenario: New record after the repair
- **WHEN** a user adds a link after the repair and then undoes the repair
- **THEN** the server refuses, and the new link stays

### Requirement: Repair screen
WHEN the private records of the project are damaged, the view `Roadmap` SHALL give a button that opens the repair screen. The screen SHALL show the damaged records, the choice for each one, the result of the preview, the agent and the equal command.

#### Scenario: From the fault to a repaired plan
- **WHEN** a user selects `Repair records`, keeps the suggested choices and confirms
- **THEN** the view shows the plan with its work and results, says what the repair did, and gives `Undo`

#### Scenario: Newer version
- **WHEN** a newer version wrote a record and no record is damaged
- **THEN** the view asks the user to update Mission Control and has no repair button

#### Scenario: Keyboard and screen reader
- **WHEN** a user opens, completes and closes the screen with the keyboard only
- **THEN** the focus moves into the screen and back to the view, and each result is announced
