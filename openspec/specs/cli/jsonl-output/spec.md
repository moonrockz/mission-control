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
The command SHALL write these record types: `finding`, `summary`, `rule`, `profile`, `test`, `setting`, `web.ready`, `desktop.started`, `server.status`, `server.stopped`, `desktop.installed`, `project`, `project.removed`, the `dictionary.*` types, the `tool.*` types (`tool.summary`, `tool.description`, `tool.result`), `dry.report`, `decision.replay`, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record

#### Scenario: Records of a dictionary command
- **WHEN** `dictionary audit docs --format jsonl` completes with one finding
- **THEN** standard output has one `dictionary.finding` record and then one `dictionary.audit` record, and no `finding` record and no `summary` record

#### Scenario: Records of a tool command
- **WHEN** `mission-control tool list --format jsonl` completes with exposed tools
- **THEN** standard output emits one `v: "0.1.0"` `tool.summary` record per tool matching the `tool.summary/0.1` JSON Schema

#### Scenario: Source assessment
- **WHEN** `mission-control dry --format jsonl` assesses a collection
- **THEN** the command emits a single `v: "0.1.0"` record matching the `dry.report/0.1` schema with a format 1 assessment, coverage and a change score from 0 to 100 or null

#### Scenario: Invalid assessment
- **WHEN** a reader receives a `dry.report` with an empty assessment, an unknown assessment format or a score outside the range
- **THEN** it rejects the record

#### Scenario: Decision replay record
- **WHEN** `mission-control decision evaluate --format jsonl` or `mission-control decision replay --format jsonl` completes
- **THEN** standard output emits a `v: "0.1.0"` `decision.replay` record matching the `decision.replay/0.1` JSON Schema with `policy_digest`, `input_digest`, `allow`, `verification`, mandatory checks, advisory checks, and canonical input

### Requirement: Document fields
Each record that names a document of a knowledge bundle SHALL have the fields `bundle` and `path`, with the bundle label and the bundle path of the document. A record that names a file that is not a document of a knowledge bundle SHALL give the path of the file in the field `file`, and SHALL NOT have the fields `bundle` and `path`.

#### Scenario: Finding names its document
- **WHEN** the command writes a finding for `/decisions/0001.md` in the bundle `design`
- **THEN** the `finding` object has `"bundle":"design"` and `"path":"/decisions/0001.md"`

#### Scenario: Dictionary finding names its file
- **WHEN** `dictionary audit` writes a finding for line 41 of `docs/guides/web-ui.md`, which is in no knowledge bundle
- **THEN** the `dictionary.finding` object has `"file":"docs/guides/web-ui.md"` and has no field `bundle` and no field `path`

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

#### Scenario: Delivery records use wrapper unions on line 0.2
- **WHEN** `mission-control run list --format jsonl` emits a `delivery.run` record and a `delivery.parked_run` record
- **THEN** each line has `"v":"0.2.0"`, encodes its unions in wrapper form, and matches the `0.2` JSON Schema of its type (`apps/cli/schemas/delivery.run/0.2.json` or `apps/cli/schemas/delivery.parked_run/0.2.json`), and `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json` remain the same as in release v0.14.0

#### Scenario: Product record uses wrapper unions on line 0.2
- **WHEN** `mission-control product list --format jsonl` emits a `product` record
- **THEN** the line has `"v":"0.2.0"`, encodes its unions in wrapper form, and matches `apps/cli/schemas/product/0.2.json`, and `apps/cli/schemas/product/0.1.json` remains the same as in release v0.14.0

#### Scenario: Released delivery or product line refused on input
- **WHEN** the JSONL reader reads a `delivery.run`, `delivery.parked_run` or `product` line with `"v":"0.1.0"`, in the form that release v0.14.0 writes or in the wrapper form
- **THEN** the reader refuses the line with an unsupported version error naming the record type and version, and it reads no field of the line

### Requirement: Delivery run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.run`, version `0.2.0`, for each run, that matches the `delivery.run/0.2` JSON Schema. The record SHALL give `kind` and `health` as the constructor name in a string, such as `"Campaign"` and `"OffPlan"`. The record SHALL give `pull_request` as `{"Unknown":<reason>}` when the server does not know the pull requests, as `"NotOpen"` when the run has no open pull request, or as `{"Open":<pull request>}`.

#### Scenario: Run record
- **WHEN** `run list` completes in JSONL mode for a project with three runs
- **THEN** standard output has three lines, each an object with the keys `v` and `delivery.run` only, and each `v` is `"0.2.0"`

#### Scenario: Not a reserved key
- **WHEN** a reader parses a `delivery.run` line
- **THEN** the reader finds the record key `delivery.run`, which is not one of the reserved keys `v`, `seq`, `ts`, `run` and `src`

#### Scenario: Run with an open pull request
- **WHEN** `run list` completes in JSONL mode, the server knows the pull requests, and the campaign run `extensions-wave-a` on `campaign/extensions-wave-a` has the health `OffPlan` and the open draft pull request #121
- **THEN** the `delivery.run` object has `"kind":"Campaign"`, `"health":"OffPlan"` and `"pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}`, and it has no field `state` and no field `head_branch`

#### Scenario: Run with no open pull request
- **WHEN** `run list` completes in JSONL mode, the server knows the pull requests, and a run has no open pull request
- **THEN** the `delivery.run` object of the run has `"pull_request":"NotOpen"`

#### Scenario: Run with unknown pull requests
- **WHEN** `run list` completes in JSONL mode and the server gives the pull request state `Unknown` with the reason `gh is not installed`
- **THEN** the `delivery.run` object of each run has `"pull_request":{"Unknown":"gh is not installed"}`

#### Scenario: Each kind and health
- **WHEN** `run list` completes in JSONL mode
- **THEN** the field `kind` of each `delivery.run` object is one of `"Spike"`, `"Campaign"`, `"Change"` and `"Branch"`, and the field `health` is one of `"OffPlan"`, `"Stuck"`, `"Drifting"`, `"OnPlan"` and `"Idle"`

### Requirement: Delivery parked run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.parked_run`, version `0.2.0`, for each parked run, that matches the `delivery.parked_run/0.2` JSON Schema, with the project ID, the name, the branch when the parked run has one, the time of the last commit, and the reason. The record SHALL give the reason as `{"Merged":<number>}`, with the number of the merged pull request, or as `"Idle"`.

#### Scenario: Parked run record
- **WHEN** `run list` completes in JSONL mode for a project with two parked runs
- **THEN** standard output has two `delivery.parked_run` lines, each an object with the keys `v` and `delivery.parked_run` only, and each `v` is `"0.2.0"`

#### Scenario: Parked branch of a merged pull request
- **WHEN** `run list` completes in JSONL mode and the branch `feat/old` is parked with the reason `Merged` and #96
- **THEN** the `delivery.parked_run` object has `"name":"feat/old","branch":"feat/old"`, the time of the last commit, and `"reason":{"Merged":96}`, and it has no field `merged_pull_request`

#### Scenario: Idle change on the base
- **WHEN** `run list` completes in JSONL mode and the change `add-docx-format-adapter` on the base is parked with the reason `Idle`
- **THEN** the `delivery.parked_run` object has `"name":"add-docx-format-adapter"`, no field `branch`, the time of the last commit, and `"reason":"Idle"`

### Requirement: Product record type
WHEN `mission-control product list` writes a declared product, product suite, or standalone component in JSONL format, the command SHALL write one `product` record at version `0.2.0` matching `apps/cli/schemas/product/0.2.json`, including optional `shared_components`, `policy_summary`, and nested component `attributes`, `source_paths`, and `policy_summary` fields, with every union in wrapper form.

#### Scenario: Product record matches schema
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `kind` `"Product"`, `"Suite"` or `"Component"`
- **THEN** the record has top-level key `product`, version `0.2.0`, no reserved key conflict, and matches `apps/cli/schemas/product/0.2.json`

#### Scenario: Kind as a constructor name
- **WHEN** `mission-control product list --format jsonl` writes a declared product, a product suite and a standalone component
- **THEN** the field `kind` of the three `product` objects is `"Product"`, `"Suite"` and `"Component"`

#### Scenario: Inline charter and missing charter
- **WHEN** `mission-control product list --format jsonl` writes the suite `Office` with an inline `## Charter` and a standalone component with no charter
- **THEN** the `product` object of `Office` has `"charter":{"Present":{"source":"InlineSection","title":"Office",...}}`, the object of the component has `"charter":"Missing"`, and no charter has a field `status`

#### Scenario: Linked charter
- **WHEN** `mission-control product list --format jsonl` writes a product whose charter is the linked document `/charter.md` of the bundle `kb/billing`
- **THEN** the `product` object has `"charter":{"Present":{"source":{"LinkedDocument":{"bundle_label":"kb/billing","document_path":"/charter.md"}},...}}`, and the object of `Present` has no field `bundle_label` and no field `document_path`

#### Scenario: Versioning strategy and lifecycle
- **WHEN** `mission-control product list --format jsonl` writes the suite `Office` with the custom versioning strategy `yearly` and the lifecycle `Active`, and its component `Editor` with the lifecycle `Active`
- **THEN** the `product` object has `"versioning_strategy":{"Custom":"yearly"}` and `"lifecycle":"Active"`, and the item of `Editor` in `components` has `"lifecycle":"Active"`

#### Scenario: Each versioning strategy and lifecycle
- **WHEN** `mission-control product list --format jsonl` writes a `product` record
- **THEN** each field `versioning_strategy` in the object and in its `components` is one of `"SemVer"`, `"CalVer"`, `"DateBased"` and `{"Custom":<text>}`, and each field `lifecycle` is one of `"Experimental"`, `"Active"`, `"Deprecated"` and `{"Custom":<text>}`

#### Scenario: Target kind of a connection
- **WHEN** `mission-control product list --format jsonl` writes a product with a connection to a product, a connection to a component and a connection whose target the server cannot find
- **THEN** the field `target_kind` of the three items of `connections` is `"Product"`, `"Component"` and `"Unresolved"`

#### Scenario: Standalone component holds no members
- **WHEN** `mission-control product list --format jsonl` writes a standalone component
- **THEN** the `product` object has `"kind":"Component"`, no field `suite`, `"member_products":[]` and `"components":[]`

#### Scenario: Free text stays text
- **WHEN** `mission-control product list --format jsonl` writes a product whose component has `kind: ui` and whose requirements document has `status: stable`
- **THEN** the item of the component in `components` has `"kind":"ui"`, and the item of the document in `requirements` has `"status":"stable"`

#### Scenario: Product record includes optional shared components, component attributes, and policy summary
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `shared_components`, `policy_summary`, and nested component `attributes` and `source_paths`
- **THEN** the record has top-level key `product`, version `0.2.0`, wrapper-form unions, and matches `apps/cli/schemas/product/0.2.json`

### Requirement: Dictionary record types
WHEN a command of `mission-control dictionary` writes JSONL, the command SHALL write records of the types `dictionary.term`, `dictionary.write`, `dictionary.finding`, `dictionary.audit` and `dictionary.problem`, each at version `0.1.0`. Each record SHALL conform to the `0.1` JSON Schema of its type, and SHALL give each value of a fixed set as the name of its case, such as `"NonPreferred"`.

#### Scenario: Records match their schemas
- **WHEN** `mission-control dictionary audit docs --format jsonl` writes two findings
- **THEN** standard output has two `dictionary.finding` lines and one `dictionary.audit` line, each an object with the key `v` and its record key only, and each matches its schema in `apps/cli/schemas/`

#### Scenario: Not a reserved key
- **WHEN** a reader parses a `dictionary.term` line
- **THEN** the reader finds the record key `dictionary.term`, which is not one of the reserved keys `v`, `seq`, `ts`, `run` and `src`

### Requirement: Dictionary term record
WHEN `dictionary show` writes JSONL, the command SHALL write one `dictionary.term` record for each term that it shows, with the fields `iri`, `label`, `kind` (`Concept`, `Class` or `Property`), `deprecated`, `alt_labels`, `origin` and `graph`, and with `definition`, `replaced_by` and `file` when the term has them. The field `file` SHALL be the path of the dictionary file from the workspace root, for a term of the local dictionary folder.

#### Scenario: Term of the local dictionary
- **WHEN** `dictionary show Stage --format jsonl` shows the class `Stage` of `.mission-control/dictionary/delivery-model.ttl`
- **THEN** the record has `"kind":"Class"`, `"label":"Stage"`, `"deprecated":false`, the non-preferred labels in `alt_labels`, and `"file":".mission-control/dictionary/delivery-model.ttl"`

#### Scenario: Term of a mounted source
- **WHEN** the term is in a mounted dictionary source
- **THEN** the record has the graph of the source and no field `file`

### Requirement: Dictionary write record
WHEN `dictionary add`, `alias` or `deprecate` completes in JSONL mode, the command SHALL write one `dictionary.write` record with the fields `file`, `changed` and `change`. WHEN `dictionary format` completes, the command SHALL write one such record for each file that it read. The field `changed` SHALL be `false` when the command did not write the file.

#### Scenario: New concept
- **WHEN** `dictionary add "Stage" --definition "A place where a work item is." --format jsonl` adds the concept
- **THEN** standard output has one `dictionary.write` line with `"file":".mission-control/dictionary/local.ttl"`, `"changed":true` and `"change":{"Add":{"iri":"https://mission-control.local/dict/stage","label":"Stage"}}`

#### Scenario: Same label a second time
- **WHEN** a user runs the same `dictionary alias` command a second time in JSONL mode
- **THEN** the record has `"changed":false` and the command exits with 0

### Requirement: Wrapper form of a dictionary write
The field `change` of a `dictionary.write` record SHALL be a union in the wrapper form of `Wrapper union encoding in JSONL records`: an object with the name of the case as its one key and the fields of the case as the value of that key. The record SHALL NOT have a discriminator field such as `action`, `kind` or `type`.

#### Scenario: One key
- **WHEN** a reader parses the field `change` of a `dictionary.write` record
- **THEN** the value is an object with exactly one key, which is `Add`, `Alias`, `Deprecate` or `Format`

#### Scenario: Flat form
- **WHEN** a test gives the schema `dictionary.write/0.1` a record with `"action":"Add"` and no field `change`
- **THEN** the schema refuses the record

### Requirement: Cases of a dictionary write
The field `change` of a `dictionary.write` record SHALL be one of these cases: `Add` with `iri` and `label`; `Alias` with `iri`, `label` and `alt_label`; `Deprecate` with `iri` and `label`, and with `replaced_by` when the term has a replacement; and `Format` with `canonical`. The field `canonical` SHALL be `true` when the file was in the canonical form when the command read it.

#### Scenario: Alias
- **WHEN** `dictionary alias Stage "workflow node" --format jsonl` adds the label
- **THEN** the field `change` is `{"Alias":{"iri":"https://mission-control.local/ns/delivery#Stage","label":"Stage","alt_label":"workflow node"}}`

#### Scenario: Deprecation with a replacement
- **WHEN** `dictionary deprecate "Spec Delta" --replaced-by "Requirements specification" --format jsonl` marks the term
- **THEN** the field `change` has the one key `Deprecate`, and its payload has the IRI of `Requirements specification` in `replaced_by`

#### Scenario: Check of a file that is not canonical
- **WHEN** `dictionary format --check --format jsonl` reads `artifact-kinds.ttl`, which is not in the canonical form, and `local.ttl`, which is
- **THEN** the record of `artifact-kinds.ttl` has `"changed":false` and `"change":{"Format":{"canonical":false}}`, the record of `local.ttl` has `"change":{"Format":{"canonical":true}}`, and the command exits with 1

#### Scenario: Format of a file that is not canonical
- **WHEN** `dictionary format --format jsonl` writes `artifact-kinds.ttl`, which was not in the canonical form
- **THEN** the record has `"changed":true` and `"change":{"Format":{"canonical":false}}`

### Requirement: Dictionary finding record
WHEN `dictionary audit` writes JSONL, the command SHALL write one `dictionary.finding` record for each finding, with the fields `file`, `line`, `label`, `kind` (`Deprecated` or `NonPreferred`), `iri` and `excerpt`, and with `preferred` and `preferred_iri` when the finding has a preferred term. The field `file` SHALL be the path from the workspace root with `/` between the names, and the field `line` SHALL be the 1-based line number.

#### Scenario: First line of a file
- **WHEN** the first line of `notes.md` has a non-preferred label and a later line has a second one
- **THEN** the first record has `"line":1`, and the field `findings` of the `dictionary.audit` record is the number of the `dictionary.finding` records

#### Scenario: Non-preferred label
- **WHEN** the audit finds `workflow state` in line 41 of `docs/guides/web-ui.md`, and the preferred term is `Stage`
- **THEN** the record has `"file":"docs/guides/web-ui.md"`, `"line":41`, `"label":"workflow state"`, `"kind":"NonPreferred"`, `"preferred":"Stage"`, the IRI of `Stage` in `iri` and in `preferred_iri`, and the text of the line in `excerpt`

#### Scenario: Deprecated term with a replacement
- **WHEN** the audit finds the deprecated term `Spec Delta`, whose replacement is `Requirements specification`
- **THEN** the record has `"kind":"Deprecated"`, the IRI of `Spec Delta` in `iri`, and the IRI of `Requirements specification` in `preferred_iri`

#### Scenario: Deprecated term without a replacement
- **WHEN** the audit finds the deprecated term `Sprint`, which has no replacement
- **THEN** the record has `"kind":"Deprecated"` and no fields `preferred` and `preferred_iri`

### Requirement: Preferred term of a finding record
WHEN `dictionary audit` writes a `dictionary.finding` record, the command SHALL write the fields `preferred` and `preferred_iri` together, or none of the two. The schema of the `dictionary.finding` record SHALL refuse a record that has only one of the two fields.

#### Scenario: Label without its IRI
- **WHEN** a reader checks a `dictionary.finding` record that has `preferred` and no `preferred_iri` against the schema of the record
- **THEN** the schema refuses the record

#### Scenario: IRI without its label
- **WHEN** a reader checks a `dictionary.finding` record that has `preferred_iri` and no `preferred` against the schema of the record
- **THEN** the schema refuses the record

### Requirement: Dictionary audit record
WHEN `dictionary audit` reads its files in JSONL mode, the command SHALL write one `dictionary.audit` record after the findings, with the number of Markdown files that it read in `files` and the number of findings in `findings`.

#### Scenario: Summary line
- **WHEN** an audit reads 12 files, has two findings and no failure
- **THEN** the last line of standard output is `{"v":"0.1.0","dictionary.audit":{"files":12,"findings":2}}`

### Requirement: Dictionary problem record
WHEN the load of the dictionary or the walk of an audit gives a problem and the format is `jsonl`, the command SHALL write one `dictionary.problem` record for each problem, with the text of the problem in `message`. The command SHALL write the problems of the load before the other records of the command.

#### Scenario: Syntax error in one file
- **WHEN** `bad.ttl` has a syntax error and a user runs `dictionary show --format jsonl`
- **THEN** standard output has one `dictionary.problem` record whose `message` names `bad.ttl` and the line of the error, then the `dictionary.term` records of the other files, then an `error` record, and the command exits with 1

### Requirement: Error record of a dictionary command
IF a dictionary command exits with 1 for a reason other than the findings of an audit or the result of `format --check`, THEN the command SHALL write an `error` record with the reason as the last line of standard output in JSONL mode. WHEN a dictionary command exits with 2, the command SHALL write the usage message to standard error and SHALL write no record.

#### Scenario: File that is not in the canonical form
- **WHEN** `local.ttl` has a comment line and a user runs `dictionary alias Stage "workflow node" --format jsonl`
- **THEN** the last line of standard output is an `error` record whose `message` names `local.ttl` and `mission-control dictionary format`, and the command exits with 1

#### Scenario: Audit with a file that it cannot read
- **WHEN** an audit in JSONL mode has one finding and cannot read `docs/guides/secret.md`
- **THEN** standard output has the `dictionary.finding` record, the `dictionary.audit` record, and then an `error` record that names `docs/guides/secret.md` as the last line

#### Scenario: Usage error
- **WHEN** a user runs `dictionary audit --format jsonl` with no path
- **THEN** standard output is empty, standard error has the usage message, and the command exits with 2

### Requirement: Reader of the delivery records
IF a `delivery.run` line or a `delivery.parked_run` line at a version `0.2.x` gives `kind`, `health`, `pull_request` or `reason` in a form that its record type requirement does not name, or gives an `Open` pull request or the reason `Merged` with no `branch`, THEN the JSONL reader SHALL refuse the line with an invalid field error that names the record type and that union field.

#### Scenario: Lower-case kind
- **WHEN** the JSONL reader reads a `delivery.run` line with `"v":"0.2.0"` that has the new form in each field except `kind`, which is `"kind":"campaign"`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `kind`

#### Scenario: Snake-case health
- **WHEN** the JSONL reader reads a `delivery.run` line with `"v":"0.2.0"` that has the new form in each field except `health`, which is `"health":"off_plan"`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `health`

#### Scenario: Pull request with a state field
- **WHEN** the JSONL reader reads a `delivery.run` line that has the new form in each field except `pull_request`, which is `{"state":"none"}` or `{"state":"open","number":121,"title":"t","draft":false,"url":"u"}`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `pull_request`

#### Scenario: Open pull request with no branch
- **WHEN** the JSONL reader reads a `delivery.run` line that has the new form in each field, has no `branch`, and has `"pull_request":{"Open":{"number":1,"title":"t","draft":false,"url":"u"}}`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `pull_request`

#### Scenario: Wrapper object with two cases
- **WHEN** the JSONL reader reads a `delivery.run` line that has the new form in each field except `pull_request`, which is `{"Unknown":"x","Open":{}}`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `pull_request`

#### Scenario: Lower-case reason of a parked run
- **WHEN** the JSONL reader reads a `delivery.parked_run` line that has the new form in each field except `reason`, which is `"reason":"merged","merged_pull_request":96` or `"reason":"idle"`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.parked_run` and `reason`

#### Scenario: Merged change with no branch
- **WHEN** the JSONL reader reads a `delivery.parked_run` line that has the new form in each field, has no `branch`, and has `"reason":{"Merged":5}`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.parked_run` and `reason`

#### Scenario: Old line on standard input
- **WHEN** a user gives `mission-control kb validate --stdin` a `delivery.run` line with `"v":"0.2.0"` that has the new form in each field except `kind`, which is `"kind":"campaign"`
- **THEN** the command prints a message that names line 1 and the field `kind`, and exits with 2

### Requirement: Reader of the product record
IF a `product` line at a version `0.2.x` gives `kind`, `charter`, `versioning_strategy`, `lifecycle`, the `target_kind` of a connection, or the `versioning_strategy` or `lifecycle` of a component in a form that the requirement "Product record type" does not name, or gives `"kind":"Component"` with a `suite`, a member product or a component, THEN the JSONL reader SHALL refuse the line with an invalid field error that names `product` and the top-level field.

#### Scenario: Lower-case kind of a product
- **WHEN** the JSONL reader reads a `product` line with `"v":"0.2.0"` that has the new form in each field except `kind`, which is `"kind":"product"`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `kind`

#### Scenario: Charter with a status field
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except `charter`, which is `{"status":"missing"}` or `{"status":"present","source":"inline","title":"t","body":"b"}`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `charter`

#### Scenario: Charter with a flat linked document
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except `charter`, which is `{"Present":{"source":"linked","bundle_label":"kb/x","document_path":"/c.md","title":"t","body":"b"}}`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `charter`

#### Scenario: Label of a versioning strategy or a lifecycle
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except one, which is `"versioning_strategy":"semver"`, `"versioning_strategy":"yearly"`, `"lifecycle":"active"` or `"lifecycle":"beta"`
- **THEN** the reader refuses the line with an invalid field error that names `product` and that field

#### Scenario: Lower-case target kind of a connection
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except one connection, which has `"target_kind":"unresolved"`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `connections`

#### Scenario: Label of the lifecycle of a component
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except one item of `components`, which has `"lifecycle":"active"`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `components`

#### Scenario: Blank custom text
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field except `versioning_strategy`, which is `{"Custom":" "}`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `versioning_strategy`

#### Scenario: Standalone component with a suite, a member product or a component
- **WHEN** the JSONL reader reads a `product` line with `"kind":"Component"` that has the new form in each field and has a `suite`, or one item in `member_products`, or one item in `components`
- **THEN** the reader refuses the line with an invalid field error that names `product` and `suite`, `member_products` or `components`

#### Scenario: Old product line on standard input
- **WHEN** a user gives `mission-control kb validate --stdin` a `product` line with `"v":"0.2.0"` that has the new form in each field except `charter`, which is `{"status":"missing"}`
- **THEN** the command prints a message that names line 1 and the field `charter`, and exits with 2

### Requirement: Optional unions of the product record
WHEN a `product` line at a version `0.2.x` has no field `versioning_strategy` or `lifecycle`, or has the field with the value `null`, at the top level or in an item of `components`, the JSONL reader SHALL read the line with no value for that field.

#### Scenario: Absent and null versioning strategy and lifecycle
- **WHEN** the JSONL reader reads a `product` line that has the new form in each field, has no field `versioning_strategy`, and has `"lifecycle":null`
- **THEN** the reader gives a `product` record with no versioning strategy and no lifecycle

### Requirement: Product capability and policy baseline record types
WHEN `mission-control product list --format jsonl` writes a declared capability or a workspace policy baseline (`--include-baseline`), the command SHALL write a `product.capability` record at version `0.2.0` matching `apps/cli/schemas/product.capability/0.2.json` or a `product.policy_baseline` record at version `0.2.0` matching `apps/cli/schemas/product.policy_baseline/0.2.json`, with every union in wrapper form.

#### Scenario: Capability record matches schema
- **WHEN** `mission-control product list --format jsonl` emits a `product.capability` record
- **THEN** the record has top-level keys `v` (`"0.2.0"`) and `product.capability`, includes title, bundle label, document path, availability, contributing components, declared source paths, and policy summary, and matches `apps/cli/schemas/product.capability/0.2.json`

#### Scenario: Policy baseline record matches schema
- **WHEN** `mission-control product list --include-baseline --format jsonl` emits a `product.policy_baseline` record
- **THEN** the record has top-level keys `v` (`"0.2.0"`) and `product.policy_baseline`, includes project ID, workspace ID, baseline policy summary, and unknown-classification status, and matches `apps/cli/schemas/product.policy_baseline/0.2.json`
