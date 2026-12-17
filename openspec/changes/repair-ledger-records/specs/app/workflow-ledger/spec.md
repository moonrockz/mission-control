# Spec Delta

## ADDED Requirements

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
