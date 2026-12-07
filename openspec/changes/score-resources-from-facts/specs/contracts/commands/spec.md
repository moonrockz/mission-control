# Spec Delta

## ADDED Requirements

### Requirement: Scorecard commands
The contracts SHALL give one typed definition of the command `read_scorecard`, of its request for a document, a live intent item or the workspace, and of its reply with the outcome, the entries, the findings with their points, and the rubric.

#### Scenario: Scorecard reply round-trip
- **WHEN** the server encodes the scorecard of a document with three scored parts, two findings and a rubric as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Request for each kind of target
- **WHEN** a caller encodes a request for the document `openspec/changes/add-status/proposal.md`, a request for a live intent item and a request for the workspace
- **THEN** each request decodes to the value that the caller encoded

### Requirement: Scorecard values on the wire
The contracts SHALL write each score, each points value and each weight as the decimal text of the value in a JSON string. The contracts SHALL write an outcome as a union with a scored case, which has the score and the grade, and an unscored case. IF a value has a score that is not a decimal text from zero through 100, THEN the decode SHALL fail with a validation error.

#### Scenario: Decimal score as text
- **WHEN** the server encodes an outcome with the score 97.17 and the grade A
- **THEN** the JSON is `{"Scored":{"score":"97.17","grade":"A"}}`

#### Scenario: Unscored outcome
- **WHEN** the server encodes the outcome of a target that has no score
- **THEN** the JSON is the string `"Unscored"`

#### Scenario: Score out of range refused on decode
- **WHEN** a caller decodes an outcome with the score text `120`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Evaluation reply with decimal scores
- **WHEN** the server encodes a `WorkspaceSdlc` reply whose item has the score 95.54, the lowest member score 85, four scored members and one error finding
- **THEN** the UI decodes a value that is equal to the server value
