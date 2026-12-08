# ears/parsing Specification

## Purpose
Give EARS parse errors as typed values that name the clause keyword and the place where the parse failed, and give the origin of each requirement as a source range, so that callers match cases and point to the problem.

## Requirements

### Requirement: Keyword values in errors
The library SHALL name a clause keyword in a parse error as a keyword value (`Where`, `While`, `When` or `If`), not as text.

#### Scenario: Empty clause
- **WHEN** a caller parses `When , the sensor shall reply.`
- **THEN** the error is the empty clause case with the keyword value `When`

### Requirement: Error positions
A parse error SHALL carry the position in the normalized sentence where the parse failed.

#### Scenario: Missing separator
- **WHEN** a caller parses `When polled the sensor shall reply.`
- **THEN** the error is the missing separator case, with a position in the `When` clause

### Requirement: Source ranges
The library SHALL give the origin of each requirement and each diagnostic as an mdc source range, with the positions of its first and last characters and its offsets in the input.

#### Scenario: Sentence over two lines
- **WHEN** a caller parses a requirement block in which a sentence starts at line 2, column 3 and ends at line 3, column 7
- **THEN** the origin of the requirement is a source range from 2:3 to 3:7

### Requirement: Role ranges
The library SHALL give, for each parsed requirement, the range in the input of each of its roles: each precondition, the trigger, the feature, the system, the modal verb and the response. Each role range SHALL be inside the source range of the requirement. The range of a precondition, of the trigger and of the feature SHALL start at the keyword of its clause. The range of the system SHALL start at its determiner, when the system has one.

#### Scenario: Event-driven sentence
- **WHEN** a caller parses `WHEN a score is below the floor, the gate SHALL fail.`
- **THEN** the trigger has the range of `WHEN a score is below the floor`, the system has the range of `the gate`, the modal verb has the range of `SHALL`, and the response has the range of `fail.`, with its period

#### Scenario: Pronoun as the system
- **WHEN** a caller parses `The store SHALL list files. It SHALL sort them by path.`
- **THEN** the system of the second requirement has the range of the word `It`, and the resolved system of that requirement is `store`

#### Scenario: Clause on two lines
- **WHEN** a caller parses a requirement whose trigger clause has a line break and two spaces between two of its words
- **THEN** the range of the trigger starts at `WHEN` and ends after the last word of the clause, and it has the line break and the spaces of the input
