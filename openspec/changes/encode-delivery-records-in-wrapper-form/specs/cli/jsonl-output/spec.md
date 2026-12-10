# Spec Delta

## MODIFIED Requirements

### Requirement: Wrapper union encoding in JSONL records
WHEN a JSONL record embeds a contract discriminated union, the command SHALL encode that union in wrapper form according to the union encoding rule in `CODING_STANDARDS.md`. WHEN a change of a record type breaks an encoding that a release wrote, the command SHALL advance the record compatibility line before `1.0.0`, and the repository SHALL retain each earlier compatibility-line JSON Schema file unchanged.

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
WHEN `mission-control product list` writes a declared product, product suite, or standalone component in JSONL format, the command SHALL write one `product` record at version `0.2.0` that matches the `product/0.2` JSON Schema, with the project ID, workspace ID, kind, title, version, versioning strategy, lifecycle, owner, suite and member products, custom attributes, charter, requirements, connections, declared components, and problem count, and with each union in wrapper form.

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

## ADDED Requirements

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
