# cli/jsonl-output Specification

## Purpose
Give every `mission-control` command one machine-readable output format, JSONL, with a stable and versioned record shape, so that other command-line tools can read the output line by line and send records back in.

Each line is one JSON object. The key `v` holds the semantic version of the record type. The one other key names the record type and holds its fields:

```json
{"v":"0.1.0","finding":{"severity":"error","rule":"decision-needs-owner","bundle":"design","path":"/decisions/0001.md","line":1,"message":"The decision has no owner."}}
{"v":"0.1.0","summary":{"errors":1,"warnings":0,"info":0,"fails":true,"checked":12}}
```

Before version `1.0.0`, a change of the minor part breaks compatibility and a change of the patch part adds optional fields. From version `1.0.0`, a change of the major part breaks compatibility and a change of the minor part adds optional fields.

## Requirements

### Requirement: Output format option
The `mission-control` command SHALL accept `--format text` and `--format jsonl` for each command, and SHALL use `text` when the user gives no format. IF the user gives another format, THEN the command SHALL print a usage message that names the value and SHALL exit with 2.

#### Scenario: Unknown format
- **WHEN** a user runs `mission-control kb validate --format xml`
- **THEN** the command prints a usage message that names `xml` and exits with 2

### Requirement: Record lines
WHEN the format is `jsonl`, the command SHALL write each record as one JSON object on one line of standard output. Each object SHALL have the key `v` and exactly one key that names the record type, and the value of that key SHALL be an object with the fields of the record.

#### Scenario: Finding line
- **WHEN** a user runs `mission-control kb validate docs --format jsonl` and the run gives one finding
- **THEN** one line of standard output is an object with the keys `v` and `finding` only

### Requirement: Reserved keys
The output contract SHALL reserve the keys `v`, `seq`, `ts`, `run` and `src` at the top level of a line, and SHALL not use a reserved key as the name of a record type. The command SHALL write only the reserved key `v` in this version.

#### Scenario: No other top-level keys
- **WHEN** a user reads any line that the command writes in JSONL mode
- **THEN** the top-level keys of the line are `v` and one record type name

### Requirement: Record versions
The value of `v` SHALL be a semantic version text with three parts (`MAJOR.MINOR.PATCH`) and no pre-release or build part. Each record type SHALL have its own version, independent of the version of the command. Each record type SHALL start at version `0.1.0`.

#### Scenario: First version
- **WHEN** the command writes a `finding` record
- **THEN** the value of `v` is `0.1.0`

### Requirement: Version compatibility
WHEN a reader that supports version S of a record type reads version R of that type, the reader SHALL accept the record only when R and S have the same major part and, while the major part is 0, the same minor part. The reader SHALL ignore the fields that it does not know in an accepted record.

#### Scenario: Newer patch before 1.0.0
- **WHEN** a reader that supports `finding` `0.1.0` reads a `finding` record with `v` `0.1.3` and an extra field
- **THEN** the reader accepts the record and ignores the extra field

#### Scenario: Newer minor before 1.0.0
- **WHEN** a reader that supports `finding` `0.1.0` reads a `finding` record with `v` `0.2.0`
- **THEN** the reader refuses the record with an unsupported version error that names the record type and the version

### Requirement: Record types
The command SHALL write these record types: `finding` for a validation result, `summary` for the counts and the result of a run, `rule` for an active rule, `profile` for a profile, `test` for the result of a rule pack test case, `setting` for a configuration setting, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record

### Requirement: Document fields
Each record that names a document SHALL have the fields `bundle` and `path`, with the bundle label and the bundle path of the document.

#### Scenario: Finding names its document
- **WHEN** the command writes a finding for `/decisions/0001.md` in the bundle `design`
- **THEN** the `finding` object has `"bundle":"design"` and `"path":"/decisions/0001.md"`

### Requirement: Output streams
The command SHALL write records only to standard output, and SHALL write messages for people only to standard error. IF the command fails before it completes, THEN the command SHALL write an `error` record as the last line of standard output in JSONL mode and SHALL exit with 1.

#### Scenario: Unreadable bundle
- **WHEN** a user runs `mission-control kb validate docs --format jsonl` and the command cannot read a file of the bundle
- **THEN** the last line of standard output is an `error` record that names the file, and the command exits with 1

### Requirement: Input records
WHEN the command reads JSONL records from standard input, the command SHALL parse each line once into a record. IF a line has no record type key, has more than one record type key, names an unknown record type or has a version that the command does not support, THEN the command SHALL print a message that names the line number and the problem and SHALL exit with 2.

#### Scenario: Two record type keys
- **WHEN** a line of standard input is `{"v":"0.1.0","finding":{},"summary":{}}`
- **THEN** the command prints a message that names the line number and both keys, and exits with 2

### Requirement: Record schemas
The repository SHALL contain one JSON Schema for each compatibility line of each record type, such as `finding/0.1`. Each schema SHALL mark each field with the record version that added it.

#### Scenario: Schema for the first finding version
- **WHEN** a user looks for the schema of `finding` `0.1.0`
- **THEN** the schema `finding/0.1` describes the fields of the record
