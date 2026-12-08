# Spec Delta

## ADDED Requirements

### Requirement: Scorecard commands
The contracts SHALL give one typed definition of the command `read_scorecard`, of its request for a document, a live intent item or the workspace, and of its reply with the outcome, the fingerprint of the scored text of a document, the entries, the findings with their points, the rule problems, and the rubric.

#### Scenario: Scorecard reply round-trip
- **WHEN** the server encodes the scorecard of a document with three scored parts, two findings, one rule problem, a fingerprint and a rubric as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Request for each kind of target
- **WHEN** a caller encodes a request for the document `openspec/changes/add-status/proposal.md`, a request for a live intent item and a request for the workspace
- **THEN** each request decodes to the value that the caller encoded

#### Scenario: Rule problem without a rule
- **WHEN** the server encodes a rule problem for a policy file that did not load, with no rule name
- **THEN** the JSON of the rule problem has no rule name, and the UI decodes a rule problem without a rule name

#### Scenario: Entry of a part without a line
- **WHEN** the server encodes an entry of a scored part that has no line
- **THEN** the JSON of the entry has no line, and the UI decodes an entry without a line

### Requirement: Scorecard values on the wire
The contracts SHALL write each score, each points value and each weight as a JSON string with the canonical text of the decimal, which has no exponent for such a value. The contracts SHALL write an outcome as a union of a scored case, with the score and the grade, and an unscored case. IF a score, a points value or a weight is not from zero through 100, has more than 6 decimal places, or is a text that the decimal reader refuses, THEN the decode SHALL fail with a validation error.

#### Scenario: Decimal score as text
- **WHEN** the server encodes an outcome with the score 97.17 and the grade A
- **THEN** the JSON is `{"Scored":{"score":"97.17","grade":"A"}}`

#### Scenario: Unscored outcome
- **WHEN** the server encodes the outcome of a target that has no score
- **THEN** the JSON is the string `"Unscored"`

#### Scenario: Smallest score
- **WHEN** a part has one finding with 99.999999 points, and the server encodes its score
- **THEN** the JSON string of the score is `"0.000001"`, and the UI decodes a value that is equal to the server value

#### Scenario: Score out of range refused on decode
- **WHEN** a caller decodes an outcome with the score text `120`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score with seven decimal places refused on decode
- **WHEN** a caller decodes an outcome with the score text `97.1234567`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score text with too many digits refused on decode
- **WHEN** a caller decodes an outcome whose score text has 10000001 digits `9`
- **THEN** JSON decoding fails with a validation error, and the caller gets no outcome

#### Scenario: Evaluation reply with decimal scores
- **WHEN** the server encodes a `WorkspaceSdlc` reply whose item has the score 95.54, the lowest member score 85, four scored members and one error finding
- **THEN** the UI decodes a value that is equal to the server value

#### Scenario: Reply of the release before this change
- **WHEN** a caller decodes a `WorkspaceSdlc` reply in which an item has the integer score `94` and no outcome, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply to a save of the workflow settings
- **WHEN** the server encodes the reply of `save_workspace_workflow`
- **THEN** the reply has the same form as the reply of `evaluate_workspace_sdlc`, with an outcome for each score
