# Spec Delta

## MODIFIED Requirements

### Requirement: Wrapper union encoding in JSONL records
WHEN a JSONL record embeds a contract discriminated union, the command SHALL encode that union in wrapper form according to the union encoding rule in `CODING_STANDARDS.md`. WHEN a release already wrote the record type with another encoding, the command SHALL advance the record compatibility line before `1.0.0`, and the repository SHALL retain each earlier compatibility-line JSON Schema file unchanged. WHEN no release wrote the record type, the command SHALL keep its compatibility line.

#### Scenario: Workspace record uses wrapper position on line 0.2
- **WHEN** `mission-control workspace list --format jsonl` emits a `workspace` record
- **THEN** the line has `"v":"0.2.0"`, encodes `position` in wrapper form (`"Unversioned"` or `{"OnLine":{"line":...,"revision":...}}`), matches the `workspace/0.2` JSON Schema, and `apps/cli/schemas/workspace/0.1.json` remains unchanged

#### Scenario: Project record uses constructor-name folder state on line 0.2
- **WHEN** `mission-control project list --format jsonl` emits a `project` record
- **THEN** the line has `"v":"0.2.0"`, encodes `folder` as `"Present"` or `"Missing"`, matches the `project/0.2` JSON Schema, and `apps/cli/schemas/project/0.1.json` remains unchanged

#### Scenario: Older compatibility-line record refused on input
- **WHEN** the JSONL reader reads a `workspace` line with `"v":"0.1.0"` or a `workspace.source.problem` line with `"v":"0.2.0"`
- **THEN** the reader refuses the line with an unsupported version error naming the record type and version

#### Scenario: Unreleased record type changes on its line
- **WHEN** `mission-control run list --format jsonl` emits a `delivery.run` record and a `delivery.parked_run` record
- **THEN** each line has `"v":"0.1.0"`, encodes its unions in wrapper form, and matches the `0.1` JSON Schema of its type, and the repository has no `0.2.json` file for `delivery.run` or `delivery.parked_run`

### Requirement: Delivery run record type
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.run`, version `0.1.0`, for each run. The record SHALL give `kind` and `health` as the constructor name in a string, such as `"Campaign"` and `"OffPlan"`. The record SHALL give `pull_request` as `{"Unknown":<reason>}` when the server does not know the pull requests, as `"NotOpen"` when the run has no open pull request, or as `{"Open":<pull request>}`.

#### Scenario: Run record
- **WHEN** `run list` completes in JSONL mode for a project with three runs
- **THEN** standard output has three lines, each an object with the keys `v` and `delivery.run` only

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
WHEN the `run list` command writes JSONL, the command SHALL write one record of the type `delivery.parked_run`, version `0.1.0`, for each parked run, with the project ID, the name, the branch when the parked run has one, the time of the last commit, and the reason. The record SHALL give the reason as `{"Merged":<number>}`, with the number of the merged pull request, or as `"Idle"`.

#### Scenario: Parked run record
- **WHEN** `run list` completes in JSONL mode for a project with two parked runs
- **THEN** standard output has two `delivery.parked_run` lines, each an object with the keys `v` and `delivery.parked_run` only

#### Scenario: Parked branch of a merged pull request
- **WHEN** `run list` completes in JSONL mode and the branch `feat/old` is parked with the reason `Merged` and #96
- **THEN** the `delivery.parked_run` object has `"name":"feat/old","branch":"feat/old"`, the time of the last commit, and `"reason":{"Merged":96}`, and it has no field `merged_pull_request`

#### Scenario: Idle change on the base
- **WHEN** `run list` completes in JSONL mode and the change `add-docx-format-adapter` on the base is parked with the reason `Idle`
- **THEN** the `delivery.parked_run` object has `"name":"add-docx-format-adapter"`, no field `branch`, the time of the last commit, and `"reason":"Idle"`

## ADDED Requirements

### Requirement: Reader of the delivery records
IF a `delivery.run` line or a `delivery.parked_run` line gives `kind`, `health`, `pull_request` or `reason` in a form that its record type requirement does not name, or gives an `Open` pull request or the reason `Merged` with no `branch`, THEN the JSONL reader SHALL refuse the line with an invalid field error that names the record type and that union field.

#### Scenario: Lower-case kind
- **WHEN** the JSONL reader reads a `delivery.run` line with `"v":"0.1.0"` that has the new form in each field except `kind`, which is `"kind":"campaign"`
- **THEN** the reader refuses the line with an invalid field error that names `delivery.run` and `kind`

#### Scenario: Snake-case health
- **WHEN** the JSONL reader reads a `delivery.run` line with `"v":"0.1.0"` that has the new form in each field except `health`, which is `"health":"off_plan"`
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
- **WHEN** a user gives `mission-control kb validate --stdin` a `delivery.run` line that has the new form in each field except `kind`, which is `"kind":"campaign"`
- **THEN** the command prints a message that names line 1 and the field `kind`, and exits with 2
