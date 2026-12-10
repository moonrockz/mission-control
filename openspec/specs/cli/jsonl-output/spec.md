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
The command SHALL write these record types: `finding` for a validation result, `summary` for the result of a run, `rule` for an active rule, `profile` for a profile, `test` for a test case of a rule pack, `setting` for a setting, `web.ready`, `desktop.started`, `server.status` and `server.stopped` for the launch commands, `desktop.installed` for an installation, `project` and `project.removed` for the `project` commands, and `error` for a failure of the command.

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

### Requirement: Launch records
WHEN a launch command succeeds and the format is `jsonl`, the command SHALL write these records: `web.ready` for `web` and `serve`, `desktop.started` for `desktop`, one `server.status` for each instance that runs for `status`, and `server.stopped` for `stop`. Each record SHALL have the instance name.

#### Scenario: Web is ready
- **WHEN** a user runs `mission-control web --no-open --format jsonl`
- **THEN** the last line of standard output is a `web.ready` record with the instance, the version, the address and the link

#### Scenario: Nothing to stop
- **WHEN** no server runs and a user runs `mission-control stop --format jsonl`
- **THEN** the last line of standard output is a `server.stopped` record whose field `was_running` is `false`

### Requirement: Project records
WHEN a `project` command succeeds and the format is `jsonl`, the command SHALL write one `project` record for each project that it adds, shows or lists, and one `project.removed` record for a project that it removes. Each record SHALL have the ID, the name and the path of the project.

#### Scenario: List for a script
- **WHEN** the list has two projects and a user runs `mission-control project list --format jsonl`
- **THEN** standard output has two lines, and each is a `project` record

#### Scenario: Empty list for a script
- **WHEN** the list is empty and a user runs `mission-control project list --format jsonl`
- **THEN** standard output is empty and the command exits with 0

### Requirement: Installation record
WHEN `desktop install` or `desktop update` succeeds and the format is `jsonl`, the command SHALL write one `desktop.installed` record with the instance, the version of the app, the path of the program, and whether the command changed the app. WHERE the command replaced an app that says its version, the record SHALL have the old version also.

#### Scenario: Update in a script
- **WHEN** `mission-control desktop update --format jsonl` replaces the app 0.6.0 with 0.7.0
- **THEN** standard output is one `desktop.installed` record with the versions 0.7.0 and 0.6.0, and its field `changed` is `true`

#### Scenario: Nothing to update
- **WHEN** the newest app is installed and a script runs `mission-control desktop update --format jsonl`
- **THEN** standard output is one `desktop.installed` record, and its field `changed` is `false`

### Requirement: Workspace source records
WHEN `mission-control workspace sources` succeeds and the format is `jsonl`, the command SHALL write one `workspace.source` record per composed source, including each knowledge bundle, and one `workspace.source.problem` record per configuration problem. Each `workspace.source` record and each `workspace.source.problem` record SHALL conform to the `0.3` JSON Schema of its type, with embedded contract unions encoded in wrapper form.

#### Scenario: Workspace source record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source` record
- **THEN** the line has `"v":"0.3.0"`, encodes `location` and `refusal` in wrapper form without `kind` discriminator fields, and matches the `workspace.source/0.3` JSON Schema

#### Scenario: Workspace source problem record conforms to schema
- **WHEN** `mission-control workspace sources --format jsonl` emits a `workspace.source.problem` record for a malformed config file, an invalid mount name, an invalid bundle entry or a discovery limit
- **THEN** the line has `"v":"0.3.0"`, encodes `problem` in wrapper form with no top-level `kind` or `limit_kind` field, and matches the `workspace.source.problem/0.3` JSON Schema

#### Scenario: Bundle record
- **WHEN** `mission-control workspace sources --format jsonl` runs in a workspace with the OKF bundle `kb/finance`
- **THEN** the command writes a `workspace.source` record on version `0.3.0` with `origin_kind` `bundle`, the bundle kind `okf`, the OKF version `0.3`, the strategy `okf-scan`, and wrapper-encoded `location` `{"Subpath":"kb/finance"}`

### Requirement: Wrapper union encoding in JSONL records
WHEN a JSONL record embeds a contract discriminated union, the command SHALL encode that union in wrapper form according to the union encoding rule in `CODING_STANDARDS.md` and SHALL advance the record compatibility line before `1.0.0`. The repository SHALL retain each earlier compatibility-line JSON Schema file unchanged.

#### Scenario: Workspace record uses wrapper position on line 0.2
- **WHEN** `mission-control workspace list --format jsonl` emits a `workspace` record
- **THEN** the line has `"v":"0.2.0"`, encodes `position` in wrapper form (`"Unversioned"` or `{"OnLine":{"line":...,"revision":...}}`), matches the `workspace/0.2` JSON Schema, and `apps/cli/schemas/workspace/0.1.json` remains unchanged

#### Scenario: Project record uses constructor-name folder state on line 0.2
- **WHEN** `mission-control project list --format jsonl` emits a `project` record
- **THEN** the line has `"v":"0.2.0"`, encodes `folder` as `"Present"` or `"Missing"`, matches the `project/0.2` JSON Schema, and `apps/cli/schemas/project/0.1.json` remains unchanged

#### Scenario: Older compatibility-line record refused on input
- **WHEN** the JSONL reader reads a `workspace` line with `"v":"0.1.0"` or a `workspace.source.problem` line with `"v":"0.2.0"`
- **THEN** the reader refuses the line with an unsupported version error naming the record type and version

### Requirement: Delivery run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.run`, version `0.1.0`, for each run.

#### Scenario: Run record
- **WHEN** `run list` completes in JSONL mode for a project with three runs
- **THEN** standard output has three lines, each an object with the keys `v` and `delivery.run` only

#### Scenario: Not a reserved key
- **WHEN** a reader parses a `delivery.run` line
- **THEN** the reader finds the record key `delivery.run`, which is not one of the reserved keys `v`, `seq`, `ts`, `run` and `src`

### Requirement: Delivery parked run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.parked_run`, version `0.1.0`, for each parked run, with the project ID, the name, the branch when the parked run has one, the time of the last commit, the reason `merged` or `idle`, and the number of the merged pull request for the reason `merged`.

#### Scenario: Parked run record
- **WHEN** `run list` completes in JSONL mode for a project with two parked runs
- **THEN** standard output has two `delivery.parked_run` lines, each an object with the keys `v` and `delivery.parked_run` only

### Requirement: Product record type
WHEN `mission-control product list` writes a declared product, product suite, or standalone component in JSONL format, the command SHALL write one `product` record at version `0.1.0` conforming to `product/0.1` JSON Schema, naming the project ID, workspace ID, kind (`product`, `suite`, or `component`), title, version, versioning strategy, lifecycle, owner, suite and member products, custom attributes, charter summary, requirements, connections, declared components, and problem count.

#### Scenario: Product record matches schema
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `kind` `product`, `suite`, or `component`
- **THEN** the record has top-level key `product`, version `0.1.0`, no reserved key conflict, and matches `apps/cli/schemas/product/0.1.json`
