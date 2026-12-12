# Spec Delta

## ADDED Requirements

### Requirement: Workspace problems command
The contracts SHALL give one typed definition of the command `list_workspace_problems`, of its request with the workspace, and of its reply with the problems, the numbers of errors, warnings and infos, and the number of omitted problems. The contracts SHALL name the command in the list of the server commands. Each problem SHALL have a severity, a source, a subject, an optional line and a message.

#### Scenario: Problems reply round-trip
- **WHEN** the server encodes a reply with a `Warning` of the rule `openspec-requirement-not-ears` for a document on line 14, an `Error` of the rule plan for the configuration file `mission-control.toml` and a `Warning` of the Prose Term Audit with no line, as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value, and only the first problem has a line

#### Scenario: Empty reply
- **WHEN** the server encodes a reply with no problem, the numbers 0, 0 and 0, and 0 omitted problems
- **THEN** the decoded value equals the server value

### Requirement: Problem source and subject on the wire
The contracts SHALL write the source of a problem as one case of a discriminated union: a rule with its name, the rule plan, the configuration, the Prose Term Audit, or a workflow problem with its code. The contracts SHALL write the subject of a problem with the subject kinds of a rule finding. The contracts SHALL write the severity of a problem as `Error`, `Warning` or `Info`.

#### Scenario: JSON of each source
- **WHEN** the contracts encode the sources of a rule finding of `link-broken`, a rule plan problem, a configuration problem, a Prose Term Audit finding and a workflow problem with the code `NotUsable`
- **THEN** the JSON values are `{"Rule":{"rule":"link-broken"}}`, `"RulePlan"`, `"Configuration"`, `"TermAudit"` and `{"Workflow":{"code":"NotUsable"}}`, and no value has a `kind` field

#### Scenario: Subject of a configuration problem
- **WHEN** the contracts encode a problem whose subject is the configuration file `mission-control.toml`
- **THEN** the JSON of the subject is `{"Configuration":{"path":"mission-control.toml"}}`

#### Scenario: Source that is not known
- **WHEN** a caller decodes a problem with the source `"Lint"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Valid problems reply
IF a problems reply has more than 1,000 problems, a line that is less than 1, a number that is less than 0, or a message that is longer than 4,096 bytes in UTF-8, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Line zero
- **WHEN** a caller decodes a reply in which a problem has the line 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Message that is too long
- **WHEN** a caller decodes a reply in which a problem has a message of 4,097 bytes
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply at the limit
- **WHEN** a caller decodes a reply with 1,000 problems (40 errors, 900 warnings and 60 infos), 240 omitted problems, and the numbers 40, 900 and 300
- **THEN** the decoded reply has 1,000 problems and 240 omitted problems

### Requirement: Counts of a problems reply
IF a problems reply has omitted problems and fewer than 1,000 problems, a number for a severity that is less than the number of its problems of that severity, numbers whose sum is not the number of its problems plus the number of omitted problems, or a problem of a lower severity while it omits a problem of a higher severity, THEN the JSON decoder of the contracts SHALL fail with a validation error. The decoder SHALL calculate the sums in 64 bits.

#### Scenario: Counts that do not agree
- **WHEN** a caller decodes a reply with two problems, 0 omitted problems, and the numbers 1, 0 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Omitted problems below the limit
- **WHEN** a caller decodes a reply with no problem, 5 omitted problems, and the numbers 5, 0 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Counts that contradict the problems
- **WHEN** a caller decodes a reply with two `Error` problems, 0 omitted problems, and the numbers 0, 2 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Omitted error with a warning in the reply
- **WHEN** a caller decodes a reply with 100 `Error` and 900 `Warning` problems, 10 omitted problems, and the numbers 110, 900 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Sum that does not fit in 32 bits
- **WHEN** a caller decodes a reply with no problem, 0 omitted problems, and the numbers 2,147,483,647, 2,147,483,647 and 2
- **THEN** JSON decoding fails with a validation error
