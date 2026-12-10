# Spec Delta

## MODIFIED Requirements

### Requirement: Record types
The command SHALL write these record types: `finding` for a validation result, `summary` for the result of a run, `rule` for an active rule, `profile` for a profile, `test` for a test case of a rule pack, `setting` for a setting, `web.ready`, `desktop.started`, `server.status` and `server.stopped` for the launch commands, `desktop.installed` for an installation, `project` and `project.removed` for the `project` commands, the `dictionary.*` types, and `error` for a failure of the command.

#### Scenario: Summary is last
- **WHEN** `kb validate` completes in JSONL mode
- **THEN** the last line of standard output is a `summary` record

#### Scenario: Records of a dictionary command
- **WHEN** `dictionary audit docs --format jsonl` completes with one finding
- **THEN** standard output has one `dictionary.finding` record and then one `dictionary.audit` record, and no `finding` record and no `summary` record

### Requirement: Document fields
Each record that names a document of a knowledge bundle SHALL have the fields `bundle` and `path`, with the bundle label and the bundle path of the document. A record that names a file that is not a document of a knowledge bundle SHALL give the path of the file in the field `file`, and SHALL NOT have the fields `bundle` and `path`.

#### Scenario: Finding names its document
- **WHEN** the command writes a finding for `/decisions/0001.md` in the bundle `design`
- **THEN** the `finding` object has `"bundle":"design"` and `"path":"/decisions/0001.md"`

#### Scenario: Dictionary finding names its file
- **WHEN** `dictionary audit` writes a finding for line 41 of `docs/guides/web-ui.md`, which is in no knowledge bundle
- **THEN** the `dictionary.finding` object has `"file":"docs/guides/web-ui.md"` and has no field `bundle` and no field `path`

## ADDED Requirements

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
