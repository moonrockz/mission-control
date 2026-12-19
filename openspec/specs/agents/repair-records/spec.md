# agents/repair-records Specification

## Purpose

Help a person find out what a damaged ledger record said, so that the person can add the missing link or effort again.

## Requirements

### Requirement: Session about a damaged record
WHEN a user starts the action `repair-records`, the server SHALL start a read-only session with the readable text of the damaged records, the records around them and the list of work of the project. The user SHALL see this text before it goes to the agent. The server SHALL refuse a write policy.

#### Scenario: Text before the start
- **WHEN** the damaged text has a path of the machine
- **THEN** the composer shows that text, and no agent gets it before the user selects `Send`

#### Scenario: No damaged record
- **WHEN** a caller starts the action and the project has no damaged record, no marker and no discovery that was set aside
- **THEN** the server refuses and starts no agent

### Requirement: Suggestions after damage
WHEN an answer has suggestions, the server SHALL accept only an effort, a link or a withdrawal that the ledger would accept, and SHALL say how many it removed. The server SHALL NOT accept a suggestion for a result of a milestone and SHALL NOT change a record from an answer.

#### Scenario: Accepted link
- **WHEN** a user accepts the suggestion to link issue 153 to `traceable-intake`
- **THEN** the ledger gets a new record at its end with the name of the user and the current time, and its rationale names the damaged record and the agent

#### Scenario: Damage is not repaired
- **WHEN** the records are still damaged
- **THEN** the suggestions are visible, and the view says that the user must first confirm the repair

#### Scenario: Result of a milestone
- **WHEN** the damaged record looks like the result of a milestone
- **THEN** the agent can say so in its text, and the user records the result in the form of the milestone
