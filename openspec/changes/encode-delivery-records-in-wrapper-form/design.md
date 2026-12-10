# Design

## Context

See [proposal.md](proposal.md) for the reason of the change. This section gives only the facts that the decisions use.

- `run list --format jsonl` writes one `delivery.run` record for each run and then one `delivery.parked_run` record for each parked run. `Record::payload` in `apps/cli/output/encode.mbt` makes the object of each record. It does not use the JSON of the contracts for the unions:
  - `run_kind_name` gives `spike`, `campaign`, `change` or `branch`.
  - `run_health_name` gives `off_plan`, `stuck`, `drifting`, `on_plan` or `idle`.
  - `run_pull_request_json` gives an object with the field `state`: `unknown` with `reason`, `none`, or `open` with `number`, `title`, `draft` and `url`.
  - The case `DeliveryParkedRun` gives `"reason":"merged"` with `merged_pull_request`, or `"reason":"idle"`.
- `apps/cli/output/decode.mbt` reads the same forms back (`Fields::run_kind`, `Fields::run_health`, `Fields::run_pull_request`, `Fields::delivery_parked_run`). The law "a written line reads back as the same line" in `tests/cli-laws/laws_wbtest.mbt` and the law "every written record matches the schema of its type" in `tests/cli-laws/schema_wbtest.mbt` cover both record types with generated runs and parked runs.
- The contracts in `pkgs/contracts/app/runs.mbt` already encode each union in the wrapper form: `RunKind` and `RunHealth` as the constructor name in a string, `ParkedReason` as `{"Merged":96}` or `"Idle"`, and `PullRequestState` as `{"Known":"GhCli"}` or `{"Unknown":"<reason>"}`. `PullRequest` is a struct with `number`, `title`, `draft`, `url` and `head_branch`.
- `DeliveryRunRecord` keeps the run and the pull request state of the project. It does not keep one value for the pull request field of the record. The encoder makes that field from two values: the state of the project, and the optional pull request of the run. Its doc comment (`apps/cli/output/record.mbt:309-310`) says that with `Unknown` the run has no pull request, but the type does not stop it. The reply cannot have it: the constructor `RunsReport` refuses a run with a pull request when the state is `Unknown` (`pkgs/contracts/app/runs.mbt:1100-1106`).
- The record already differs from the reply of `list_runs` in fields that are not unions: `tasks` in place of `changes`, and `last_commit_at` in RFC 3339 in place of milliseconds.
- Release v0.14.0 (tag `v0.14.0`, commit `1a17db68`, published on 2026-12-10) has the two record types in the old form at `"v":"0.1.0"`. `git tag --contains a01047ab` (the commit of #132) gives `v0.14.0`. The encoder of the release gives the old names (`git show v0.14.0:apps/cli/output/encode.mbt`, lines 79 and 89), `RecordType::version` of the release gives `0.1.0` for both types, and the release has the old `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json`.
- The schema check of `tests/cli-laws/schema_wbtest.mbt` reads a subset of draft-07. In `allOf`, its `condition_holds` reads only a `const` of a property of `if`.

The facts of the `product` record (#138), which the owner folded into this change on 2026-12-10:

- `product list --format jsonl` writes one `product` record for each declared product or suite, and then one for each standalone component. The case `Product(p)` of `Record::payload` (`apps/cli/output/encode.mbt:407`) does not use the JSON of the contracts for the unions:
  - `kind` comes from `ProductRecordKind::wire_name`: `product`, `suite` or `component` (`apps/cli/output/record.mbt:373`).
  - `charter_status_record_json` (`encode.mbt:75`) gives `{"status":"missing"}`, or `{"status":"present","source":"inline",...}`, or `{"status":"present","source":"linked","bundle_label":...,"document_path":...,...}`. The fields of the charter and the fields of the linked document are in one flat object.
  - `connection_record_json` (`encode.mbt:113`) gives `target_kind` from `connection_kind_record_name` (`encode.mbt:104`): `product`, `component` or `unresolved`.
  - `versioning_strategy` and `lifecycle` are text, at the top level and in each item of `components` (`component_summary_json`, `encode.mbt:127`). The command makes the text with `VersioningStrategy::label` and `ProductLifecycle::label` (`apps/cli/command/product.mbt:36-39`, `64-67`, `97-100`): `semver`, `calver`, `date`, `experimental`, `active`, `deprecated`, or the custom text. So the fields of `ProductRecord` and `ProductComponentSummary` are `String?`.
- `apps/cli/output/decode.mbt` reads the same forms back: `Fields::product_charter` (`decode.mbt:564`), `Fields::product_connection` (`decode.mbt:598`), `Fields::product_component_summary` (`decode.mbt:628`) and `Fields::product_record` (`decode.mbt:651`). It reads `versioning_strategy` and `lifecycle` as text with no rule.
- The contracts in `pkgs/contracts/app/products.mbt` already encode each of these unions in the wrapper form: `ProductKind` (lines 27-34), `VersioningStrategy` (79-115), `ProductLifecycle` (155-191), `ConnectionTargetKind` (295-307), `CharterSource` (401-436) and `CharterStatus` (490-515). `ResourceConnection` (360-388) and `CharterSummary` (451-479) are structs that use them. Each decoder refuses a lower-case name and an object that does not have exactly one key (`single_case`, `pkgs/contracts/app/rules.mbt:17-26`). The decoders of `VersioningStrategy::Custom` and `ProductLifecycle::Custom` trim the text and refuse a blank text (`products.mbt:100-105`, `176-181`).
- `ProductRecordKind` has three cases (`Product`, `Suite`, `Component`). It is record-local: `ProductKind` of the contracts has only `Product` and `Suite`, and a standalone component is a `DeclaredComponent`.
- These fields of the record are free text, not unions. Each value comes from the frontmatter with no closed set:
  - `version` of a product, a component and a requirements document: `DeclaredProduct.version : String?` (`products.mbt:1048`). The contracts sort a version as SemVer or as other text (`version_order_class`, `products.mbt:816-825`), so any text is valid.
  - `owner`: `String?` (`products.mbt:1051`).
  - `kind` of a component: `clean_meta_opt(doc, "kind")` (`pkgs/server/core/products.mbt:527`), such as `ui` or `service`.
  - `status` and `date` of a requirements document: `clean_opt` (`pkgs/server/core/products.mbt:177-178`). An invalid date is valid data; the contracts sort it after the valid dates (`products.mbt:768-804`).
  - `relation`, `protocol` and `description` of a connection: any text of the frontmatter, with the default `connects_to` or `depends_on` (`pkgs/okf/product/profile.mbt:75`, `91-94`).
  - `value` of an attribute: text, or compact JSON for a value that is not a scalar (`products.mbt:236-244`).
- Release v0.14.0 has the `product` record in the old form at `"v":"0.1.0"`. `git tag --contains f492b11c` (the commit of #138) gives `v0.14.0`, and the encoder of the release gives `"product"` for the kind (`git show v0.14.0:apps/cli/output/encode.mbt`, line 151). The archive of the change of #138 (`39432c4a`) put the requirements "Product record type" in `openspec/specs/cli/jsonl-output/spec.md` and "Product list in JSONL" in `openspec/specs/cli/product/spec.md`. Both name the old kinds `product`, `suite` and `component`.

The facts of the compatibility line, which shape REC-10:

- The first plan of this change kept the line `0.1`, because no release had the records. The owner decided this on 2026-12-09 in issue #106. The task 7.1 had to stop the change if a release had them. Release v0.14.0 came first, so the premise is false.
- The requirement "Wrapper union encoding in JSONL records" (`openspec/specs/cli/jsonl-output/spec.md:140`) states that a record with a contract union in wrapper form SHALL advance the compatibility line before `1.0.0`, and that the repository SHALL keep each earlier schema file unchanged.
- The precedent is the change `migrate-union-wire-encoding` (`openspec/changes/archive/2026-12-09-migrate-union-wire-encoding/design.md:227-240`). It moved `project` and `workspace` to `0.2.0` and `workspace.source` and `workspace.source.problem` to `0.3.0`. `RecordType::version` gives the version of each type (`apps/cli/output/record.mbt:574-606`), with one comment for each group that names the reason. Each new schema file is a copy of the earlier file with a new `$id`, `title` and `description` (`v 0.2.x`) and the new forms. Each field keeps the `x-since` of the version that added it: the changed field `folder` keeps `"x-since": "0.1.0"` in `apps/cli/schemas/project/0.2.json:47-54`.
- The reader reads one compatibility line for each record type. `Line::parse` (`apps/cli/output/decode.mbt:46-48`) compares the version of the line with `RecordType::version` through `RecordVersion::reads` (`apps/cli/output/version.mbt:58-67`), and raises `UnsupportedVersion(<record type>, <version>)` for another line, before it reads a field. The test at `apps/cli/output/output_test.mbt:420-436` fixes this for a `project` line and a `workspace` line with `"v":"0.1.0"`, and the scenario "Older compatibility-line record refused on input" (`openspec/specs/cli/jsonl-output/spec.md:150-152`) states it. `kb validate --stdin` gives the error as `standard input line <n>: ...` and stops with the exit code 2 (`apps/cli/command/validate.mbt:78-80`).
- The laws read the schema of the line of each type: `schema_of` (`tests/cli-laws/schema_wbtest.mbt:3-4`) reads `apps/cli/schemas/<type>/<line>.json` with `RecordType::version().line_name()`. When the version changes, the laws and the tests "the delivery schemas enforce wrapper unions" and "the product schema enforces wrapper unions" read the `0.2.json` files with no other change.
- The code of the wrapper forms (groups 2 to 6 of `tasks.md`) is already on the integration branch: commits `597d62bd`, `0c8d75db` and `d1724b25` for the delivery records, and `33d1d8bf` and `ad288861` for the `product` record. It writes the new forms at `"v":"0.1.0"` and changed the three `0.1.json` files in place. No tag contains these commits.

## Goals / Non-Goals

**Goals:**

- Each union in the two delivery records and in the `product` record has the wrapper form of `CODING_STANDARDS.md`, with the constructor names as they are in the code.
- A union that a record takes from the contracts has the same JSON as in the reply of `list_runs` or `list_products`.
- The three record types move to the compatibility line `0.2`, because release v0.14.0 wrote the old forms on the line `0.1` (REC-10).
- The reader reads only the new forms on the line `0.2`. It refuses each old form with an error that names the field, and it refuses a line on the line `0.1` with an unsupported version error.
- The three new `0.2` schemas describe the new forms exactly, and the schema law checks them. The three `0.1` schemas are the same as in v0.14.0.

**Non-Goals:**

- A reader of the line `0.1` of the three record types, or a reader that accepts the old forms (REC-10).
- A change of the other fields of the two delivery records (`project`, `name`, `branch`, `tasks`, `size`, `last_commit_at`).
- A change of the free text fields of the `product` record, or of its shape (REC-9).
- A change of the text output of `run list` or `product list`, or of the contracts.

## Decisions

The decisions follow one run and one parked run through the encoder, the schema and the reader. The worked example is the campaign run `extensions-wave-a` on the branch `campaign/extensions-wave-a`, with the health `OffPlan` and the open draft pull request #121, and the parked branch `feat/old` of the merged pull request #96. REC-7 to REC-9 follow the `product` record of one suite in the same way. Its data flow is the same, with the reply of `list_products` and `ProductRecord`. REC-10 gives the compatibility line of the three record types, which each line of the examples carries.

#### Data flow of a delivery record

```mermaid
flowchart LR
  reply["list_runs reply<br/>(contracts JSON)"] --> record["DeliveryRunRecord<br/>DeliveryParkedRunRecord"]
  record --> encoder["Record::payload<br/>(contract to_json)"]
  encoder --> line["JSONL line, v 0.2.0"]
  line --> reader["Line::parse<br/>(version check, then contract from_json)"]
  reader --> record2["the same record value"]
  line -. "law" .-> schema["schema 0.2"]
  old["v0.14.0 line, v 0.1.0"] --> reader
  reader -. "UnsupportedVersion" .-> refused["refused"]
  old -. "unchanged" .-> schema01["schema 0.1"]
```

The command reads the reply of the server, makes one record value for each run and each parked run, and writes it as a line at `"v":"0.2.0"`. The reader turns the line back into the same record value, except for the one value that REC-2 names. It refuses a line that release v0.14.0 wrote at `"v":"0.1.0"` before it reads a field (REC-10). The `0.1` schema stays the description of that old line. See [Data flow of a delivery record](#data-flow-of-a-delivery-record).

### REC-1. Kind, health and reason use the JSON of the contracts

The encoder gives `kind`, `health` and `reason` with the `ToJson` of `RunKind`, `RunHealth` and `ParkedReason`. The reader reads them with the `FromJson` of the same types. The helpers `run_kind_name` and `run_health_name` go away.

For the example:

```json
{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"Campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}}}
{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":96}}}
{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"add-docx-format-adapter","last_commit_at":"2026-11-25T10:00:00.000Z","reason":"Idle"}}
```

Why: one codec for each union means that the record and the reply cannot disagree. A script that reads both sees `"OffPlan"` in both. The `merged_pull_request` field goes away, because `{"Merged":96}` holds the number.

Alternative: keep record-local name functions with the new names. Rejected: two functions for one name can drift apart, which is how the old forms came in.

The contract decoders raise a `@json` error. The reader turns each into `InvalidField` with the record type and the field, as `Fields::decoded` does now for `tasks` and `size`. The reader keeps its rule that a parked change on the base cannot have the reason `Merged` (the constructor `ParkedRun` raises `MergedWithoutBranch`), and reports it on the field `reason`.

### REC-2. The pull request of a run is a record-local union

The field `pull_request` of `delivery.run` combines two values: whether the server knows the pull requests of the project (`PullRequestState`), and the open pull request of the run (`PullRequest?`). The record gives one of three cases. A new package-private enum in `apps/cli/output` holds them, so that the JSON names are constructor names of the code:

```moonbit
///|
/// The pull request of a run in a `delivery.run` record.
priv enum RunPullRequest {
  /// The server does not know the pull requests. The text is the reason.
  Unknown(String)
  /// The server knows the pull requests, and the run has no open pull request.
  NotOpen
  /// The open pull request of the branch of the run.
  Open(@app.PullRequest)
}
```

| Facts | Case | JSON |
| --- | --- | --- |
| `Unknown("gh is not installed")`, any run | `Unknown` | `{"Unknown":"gh is not installed"}` |
| `Known(GhCli)`, no pull request | `NotOpen` | `"NotOpen"` |
| `Known(GhCli)`, pull request #121 | `Open` | `{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}` |
| `Unknown("gh is not installed")`, and the run has a pull request | `Unknown` | `{"Unknown":"gh is not installed"}` |

The last row is a record value that the reply cannot give (see [Context](#context)), but a caller can make it, because `DeliveryRunRecord` is `pub(all)`. The writer gives `Unknown` precedence: it writes the reason and does not write the pull request, as `run_pull_request_json` does now (`apps/cli/output/encode.mbt:102`). The reader then gives the run with no pull request, so this one value does not read back as the same value. The generators of the laws do not make it (`tests/cli-laws/laws_wbtest.mbt:468-469`). A unit test of task 2.1 fixes the precedence.

Why these names:

- `Unknown` is the name of the case of `PullRequestState`, and its JSON is the same as the JSON of that case in the reply: `{"Unknown":"gh is not installed"}`.
- `NotOpen` and not `None`. In MoonBit, `None` is the constructor of `Option`. An enum case `None` hides it in the package, so each `None` in `apps/cli/output` needs a type to read it. A script author can also read `"None"` as `null`. `NotOpen` states the fact: the server knows the pull requests, and the branch has no open pull request. It can have a closed or a merged one. A change on the base with no branch also has `NotOpen`.
- `Open` and not `Known`. The case gives the pull request, not the state of the project.

The record has no case for `Known` with an adapter. `GitHubAdapter` has one case, `GhCli`, so the reader gives `Known(GhCli)` for `NotOpen` and `Open`, as it does now. A second adapter needs a new case or a new field, and so a new compatibility line.

Alternative: a field `pull_requests` with the JSON of `PullRequestState`, and an optional field `pull_request` with the JSON of `PullRequest`. Rejected: the pair allows `{"Unknown":...}` with a pull request, which the facts never have, and the reader must refuse it. One union gives only the three cases that can occur.

Alternative: keep the field `DeliveryRunRecord.pull_requests` and change the record to hold `RunPullRequest`. Rejected for this change: the public record type is in `pkg.generated.mbti`, and tests and the command make it from the reply. The enum stays private, and two total functions connect it with the record: one makes the case from the record, and one gives the state and the pull request of the run from the case.

### REC-3. The object of `Open` has no `head_branch`

The object of `Open` has the four fields of the old form: `number`, `title`, `draft` and `url`. It has no `head_branch`. The encoder writes the four fields of the `PullRequest` of the run. The reader reads them, and takes the head branch from the field `branch` of the record, as `Fields::run_pull_request` does now (`apps/cli/output/decode.mbt:491-506`).

Why: the head branch of the open pull request of a run is always the branch of the run (the constructor `Run` refuses another head, `pkgs/contracts/app/runs.mbt:828-831`). A field `head_branch` in the record repeats `branch`, and in a line from another program the two can disagree. `CODING_STANDARDS.md` (section "Boundary DTOs vs. core business models") forbids a redundant field that can contradict its source.

The reader keeps its rule that an `Open` case needs a `branch`. It refuses an `Open` case in a run with no `branch` with `InvalidField(DeliveryRunType, "pull_request", ...)`, before it calls the constructor `Run`, as it does now (`decode.mbt:492-494`).

Alternative: the JSON of the contract, with `PullRequest::to_json`, so that the object of `Open` is the same as the `pull_request` of the run in the reply of `list_runs`. Rejected: it adds the redundant field `head_branch`, and the reader then needs a rule for a head that differs from `branch`. Equality with the reply is not a reason here, because the record already differs from the reply in other fields (`tasks` in place of `changes`, and RFC 3339 times in place of milliseconds). REC-1 reuses the codecs of the contracts for the unions only.

### REC-4. New schemas of the line `0.2`, and the schema check reads a sub-schema in `if`

Each record type gets a new schema of the line `0.2` (REC-10). The `0.1` schema of each type stays as in v0.14.0. Each new file starts from the `0.1` file and has the `$id` of the new file, the `title` `<type> record, version 0.2`, and a `description` that names `v 0.2.x`. Each field keeps the `x-since` of the version that added it, as the precedent `project/0.2.json` does: the fields of the line `0.1` keep `"x-since": "0.1.0"`, also a field whose form changes, such as `kind` and `pull_request`. The line `0.2` adds no field.

`delivery.run/0.2.json`:

- `kind`: `"enum": ["Spike", "Campaign", "Change", "Branch"]`.
- `health`: `"enum": ["OffPlan", "Stuck", "Drifting", "OnPlan", "Idle"]`. The description says that the records come in the order of health, `OffPlan` first.
- `pull_request`: `oneOf` with three branches, in the form of `position` in `workspace/0.2.json`: `{"const": "NotOpen"}`; an object with the one key `Unknown` and a string; an object with the one key `Open` and an object with the required keys `number` (an integer, at least 1), `title`, `draft` and `url`, and `"additionalProperties": false`. The old `allOf` on `state` goes away.

`delivery.parked_run/0.2.json`:

- `reason`: `oneOf` with `{"const": "Idle"}` and an object with the one key `Merged` and an integer, at least 1.
- The property `merged_pull_request` goes away.
- The `allOf` rule keeps the fact that the reason `Merged` needs a branch:

```json
{
  "if": {
    "required": ["reason"],
    "properties": {
      "reason": { "type": "object", "required": ["Merged"] }
    }
  },
  "then": { "required": ["branch"] }
}
```

The `type` in `if` is necessary. Without it, the string `"Idle"` matches `required` (draft-07 applies `required` only to objects), and an idle change on the base fails.

The schema check of the laws reads only a `const` in `if`. `condition_holds` changes: a property of `if` holds when the field is present and `schema_problems` of the sub-schema of the property finds no problem for the value. A `const` is a sub-schema, so the existing rules give the same result. A missing field does not hold, as now.

Alternative: remove the `allOf` rule from the parked run schema and keep the rule only in the reader. Rejected: a reader that uses only the schema then accepts a merged change with no branch.

### REC-5. The record type requirement names the exact forms, and a new requirement names the refusals

"Wrapper union encoding in JSONL records" says that a record with a contract union advances its compatibility line. The first plan of this change added a condition that kept the line for a record type that no release wrote. Release v0.14.0 wrote the three record types, so this change does not use that condition, and the requirement does not get it (REC-10). The text of the requirement stays the text of the main spec: the line advances, and each earlier schema file stays unchanged. This change follows that rule. The requirement gets scenarios for the three record types on the line `0.2`, with the unchanged `0.1` files, and a scenario for the refusal of a `0.1.0` line of these types. Its text still names only contract unions. It does not cover the lower-case fields of `finding`, `workspace.source` and `doctor.check`. Those record types are released, and each needs its own change with a new compatibility line.

The two record type requirements name the exact JSON of each case. The new requirement "Reader of the delivery records" makes the refusal of the old forms a contract, with one scenario for each old form. It also covers the two combinations of fields that the record types do not allow: an `Open` pull request with no `branch`, and the reason `Merged` with no `branch`. The reader stops at the first wrong field, so each refusal scenario gives a line with the new form in each field except the one that it tests. Each refusal scenario gives a line at `"v":"0.2.0"`: the reader refuses a line at `"v":"0.1.0"` with `UnsupportedVersion` before it reads a field, so a `0.1.0` line cannot test a field (REC-10).

### REC-6. The parked subject keeps the fields `name` and `branch`

`ParkedSubject` is a union in the contracts (`Branch(LineName)` or `BaseChange(ChangeName)`). The record gives it as `name` and an optional `branch`, in the same form as `delivery.run`, and the reply of `list_runs` gives it as `branch` or `change`. Neither form has a lower-case name or a discriminator field. The approved wave plan in issue #106 names the kind, the health, the reason and the pull request, and not the subject. This change does not touch it.

### REC-7. The unions of the `product` record use the JSON of the contracts

The record has six union fields. The encoder gives each with a `ToJson`, and the reader reads each with the `FromJson` of the same type:

| Field | Type | Old form | New form |
| --- | --- | --- | --- |
| `kind` | `ProductRecordKind` (record-local) | `"product"`, `"suite"`, `"component"` | `"Product"`, `"Suite"`, `"Component"` |
| `charter` | `CharterStatus` | `{"status":"missing"}`, `{"status":"present","source":"inline",...}` | `"Missing"`, `{"Present":{"source":"InlineSection","title":...,"body":...}}` |
| `source` in `charter` | `CharterSource` | `"source":"linked","bundle_label":"kb/x","document_path":"/c.md"` beside the charter fields | `"source":{"LinkedDocument":{"bundle_label":"kb/x","document_path":"/c.md"}}` |
| `versioning_strategy`, at the top level and in each item of `components` | `VersioningStrategy` | `"semver"`, `"calver"`, `"date"`, `"yearly"` | `"SemVer"`, `"CalVer"`, `"DateBased"`, `{"Custom":"yearly"}` |
| `lifecycle`, at the top level and in each item of `components` | `ProductLifecycle` | `"experimental"`, `"active"`, `"deprecated"`, `"beta"` | `"Experimental"`, `"Active"`, `"Deprecated"`, `{"Custom":"beta"}` |
| `target_kind` in each item of `connections` | `ConnectionTargetKind` | `"product"`, `"component"`, `"unresolved"` | `"Product"`, `"Component"`, `"Unresolved"` |

The worked example is the suite `Office` of the test "product record key is not reserved and round-trips through JSONL" in `apps/cli/output/output_test.mbt`, with a custom versioning strategy `yearly`:

```json
{"v":"0.2.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Suite","title":"Office","description":"Suite","bundle_label":"kb/office","document_path":"/suite.md","version":"365","versioning_strategy":{"Custom":"yearly"},"lifecycle":"Active","owner":"it","member_products":[{"title":"Word","bundle_label":"kb/office","document_path":"/word.md"}],"attributes":[{"key":"x-tier","value":"enterprise"}],"charter":{"Present":{"source":"InlineSection","title":"Office","body":"Charter body.","why_it_exists":"Reason"}},"requirements":[{"title":"v1","bundle_label":"kb/office","document_path":"/reqs/v1.md","version":"1.0.0","date":"2026-12-09","status":"stable"}],"connections":[{"target_title":"Auth","target_bundle":"kb/auth","target_path":"/product.md","target_kind":"Product","relation":"calls","protocol":"HTTPS"}],"components":[{"title":"Editor","description":"UI","bundle_label":"kb/office","document_path":"/editor.md","problem_count":0,"kind":"ui","lifecycle":"Active"}],"problem_count":1}}
```

The changes in the code:

- The encoder gives `charter` with `CharterStatus::to_json` and each connection with `ResourceConnection::to_json`. The helpers `charter_status_record_json`, `connection_kind_record_name` and `connection_record_json` go away. `component_summary_json` keeps the order of its fields, and gives `versioning_strategy` and `lifecycle` with the `ToJson` of the contracts.
- The fields `versioning_strategy` and `lifecycle` of `ProductRecord` and `ProductComponentSummary` change from `String?` to `@app.VersioningStrategy?` and `@app.ProductLifecycle?`. The command (`apps/cli/command/product.mbt`) copies the values of the reply, and does not call `label`. The text output keeps `label`.
- `ProductRecordKind` gets `ToJson` and `@json.FromJson` with the constructor names, and `ProductRecordKind::wire_name` goes away. Its only caller is the encoder; the text column `KIND` has its own lower-case names in `apps/cli/command/product.mbt`.
- The reader reads `kind`, `charter`, `versioning_strategy` and `lifecycle` with `Fields::union` or `Fields::decoded`, and each connection with `ResourceConnection::from_json`. It reads `versioning_strategy` and `lifecycle` of a component with the `FromJson` of the contracts. Each error is `InvalidField(ProductType, <field>, ...)`, where `<field>` is the top-level field: `kind`, `charter`, `versioning_strategy`, `lifecycle`, `connections` or `components`. `Fields::product_charter` and `Fields::product_connection` go away.

Why: one codec for each union means that the record and the reply of `list_products` cannot disagree, as in REC-1. The record keeps the domain types, so the encoder does not parse a label again, and the type does not permit a text that is not a case. A label is a second name for a case (`active` for `Active`), and a custom text in a plain string cannot be told apart from a case by its type: only the rules of `of_text` keep them apart.

Why `kind` stays a field: the record is one object for three kinds, and `kind` is a value in it, as `"kind":"Campaign"` in `delivery.run` (REC-1) and `"kind":"Product"` in `DeclaredProduct` of the reply (`products.mbt:1085`). The archived change `migrate-union-wire-encoding` keeps such `kind` data fields (its task 1.4). REC-9 gives the reason not to make the record a union.

Alternative: keep `String?` in the record, and give the wrapper form with `VersioningStrategy::of_text` in the encoder. Rejected: the encoder parses a value that the command made from a parsed value, and a caller can put any text in the field.

Alternative: use `ProductKind` of the contracts for `kind`. Rejected: it has no case for a standalone component.

A value that the server does not give does not read back as the same value: `Custom` with a blank text, or with spaces at its start or end. The decoders of the contracts refuse a blank text and trim the text (see [Context](#context)). `of_text` trims the text and gives `None` for a blank text, so the reply never has these values. The generators of the laws make only trimmed text that is not blank. The reader refuses `{"Custom":" "}` on the field of the union (a unit test of task 6.1 fixes it).

The reader reads an absent `versioning_strategy` or `lifecycle`, and the value `null`, as no value, at the top level and in each item of `components`. This is the rule of each other optional field of the record and of `delivery.run`: `Fields::text_opt` (`decode.mbt:77-83`) and the reads of `suite` (`decode.mbt:665-668`) and of `size` (`decode.mbt:533-536`) give `None` for an absent field and for `null`. The writer never writes `null`, and the schema does not permit it.

### REC-8. The product schema of the line `0.2`

The new file `apps/cli/schemas/product/0.2.json` describes the new forms, and `apps/cli/schemas/product/0.1.json` stays as in v0.14.0 (REC-10). The new file has the `$id`, `title` and `description` of the line `0.2`, as REC-4 states. Each property keeps `"x-since": "0.1.0"`, because each property is a field of the line `0.1`. The schema check of the laws does not read `$ref`, so each sub-schema is written in full where it is used:

- `kind`: `"enum": ["Product", "Suite", "Component"]`.
- `versioning_strategy`, at the top level and in the items of `components`: `oneOf` with `{"enum": ["SemVer", "CalVer", "DateBased"]}` and an object with the one key `Custom` and a string.
- `lifecycle`, at the top level and in the items of `components`: `oneOf` with `{"enum": ["Experimental", "Active", "Deprecated"]}` and an object with the one key `Custom` and a string.
- `charter`: `oneOf` with `{"const": "Missing"}` and an object with the one key `Present`. The object of `Present` has the required keys `source`, `title` and `body`, the optional keys `why_it_exists`, `who_it_serves` and `what_it_does_not_do`, and `"additionalProperties": false`. Its `source` is `oneOf` with `{"const": "InlineSection"}` and an object with the one key `LinkedDocument`, whose object has the required keys `bundle_label` and `document_path` and `"additionalProperties": false`.
- `target_kind` in the items of `connections`: `"enum": ["Product", "Component", "Unresolved"]`.

Each object with one key has `"minProperties": 1`, `"maxProperties": 1` and `"additionalProperties": false`, in the form of `pull_request` in `delivery.run/0.2.json` (REC-4). The schema does not refuse a blank `Custom` text such as `" "`: the subset of draft-07 that the schema check reads has no `pattern`, and `minLength` does not refuse spaces. The reader refuses it (REC-7).

The schema also has the rule of a standalone component of REC-9, as one more item of `allOf`:

```json
{
  "if": {
    "required": ["kind"],
    "properties": { "kind": { "const": "Component" } }
  },
  "then": {
    "not": { "required": ["suite"] },
    "properties": {
      "member_products": { "maxItems": 0 },
      "components": { "maxItems": 0 }
    }
  }
}
```

The schema check of the laws reads only `required` in `then`, and it has no `maxItems`. It changes in two ways:

- `schema_problems` reads `maxItems` of an array.
- When the condition of a rule of `allOf` holds, the check reads three parts of `then`: each key of `required` must be present; for `not` with `required`, the keys of that list must not all be present; and each property of `properties` that is present in the value must have no problem against its sub-schema. The check does not apply its rule "a field that the schema does not declare" to `then`, because the properties of `then` add rules to the properties of the schema and do not replace them.

A test of the check (task 6.3) fixes each of these parts with a small schema, so that a change of the product schema cannot hide a fault of the check.

### REC-9. The free text fields and the shape of the `product` record stay, and the reader checks the fields of a standalone component

The fields that [Context](#context) names as free text stay strings. A union has a closed set of cases. These fields have none: the server copies the text of the frontmatter. A type with rules for one of them is a change of the contracts and of the reply, not of the record.

The record stays one object with the field `kind`. The alternative is a union with one case for each kind, such as `{"Product":{...}}`, where a component has no `suite`, `member_products` or `components`. Rejected for this change: the record type key `product` already names the object, the reply of `list_products` has the same flat form for `DeclaredProduct` with the field `kind`, and the approved decision of the owner names the encoding of the unions, not the shape.

The flat form can contradict itself: a line with `"kind":"Component"` and a `suite`, a member product or a component is not a record that the command writes. The command makes a standalone component with no `suite` and empty `member_products` and `components` (`product_record_of_standalone`, `apps/cli/command/product.mbt:102-108`). The adversarial review found that the reader and the schema accept such a line (finding F1). So the reader, the schema (REC-8) and the generator of the laws get the rule:

- The reader refuses a line with `"kind":"Component"` and a `suite` (field `suite`), a `member_products` that is not empty (field `member_products`), or a `components` that is not empty (field `components`).
- The generator `RecordCase::product_record` makes a component with no `suite`, no member products and no components.

The writer does not check the rule. `ProductRecord` is `pub(all)`, as each other record of `apps/cli/output`, so a caller of the package can make a `Component` with a `suite` and write a line that the reader and the schema refuse. The command is the only writer in the repository, and it cannot make that value (`product_record_of_standalone`). A type that makes the value impossible is a union shape of the record or a smart constructor of `ProductRecord`. Both change the public API again, and the shape is out of scope (see above). They are a follow-up for a later compatibility line of the record, after `0.2`.

The rule is only for `Component`. The server gives no rule that keeps a `Product` and a `Suite` apart: each of them can have a `suite`, member products and components. An explicit `suite` can name a `Product` (`pkgs/server/core/products.mbt:433-444`), the list `products` adds members to each product document (`products.mbt:457-472`), and the components of each product document are grouped under it (`products.mbt:543-548`, `578`).

### REC-10. The three record types move to the compatibility line `0.2`

Decision of the campaign driver, 2026-12-10, after release v0.14.0 (see [Context](#context)). The owner can overrule it in issue #106.

- `RecordType::version` gives `0.2.0` for `DeliveryRunType`, `DeliveryParkedRunType` and `ProductType`, in one new group with a comment that names the reason, as the groups of `ProjectType | WorkspaceType` and `WorkspaceSourceType | WorkspaceSourceProblemType` do (`apps/cli/output/record.mbt:595-605`). The command writes the three types at `"v":"0.2.0"`.
- The new files `apps/cli/schemas/delivery.run/0.2.json`, `apps/cli/schemas/delivery.parked_run/0.2.json` and `apps/cli/schemas/product/0.2.json` describe the new forms (REC-4, REC-8).
- The three `0.1.json` files go back to the bytes of v0.14.0 (`git show v0.14.0:apps/cli/schemas/<type>/0.1.json`), and they stay unchanged after that. The integration branch changed them in place (see [Context](#context)), so this is a restore, not a no-op. `git diff --exit-code v0.14.0 -- apps/cli/schemas/delivery.run/0.1.json apps/cli/schemas/delivery.parked_run/0.1.json apps/cli/schemas/product/0.1.json` checks it.
- `apps/cli/schemas/README.md` names the three types among the types that write a version `0.2.x`.

The reader follows the precedent of `project` and `workspace`: it reads only the line `0.2` of the three types. A line with `"v":"0.1.x"` of one of these types gets `UnsupportedVersion(<record type>, <version>)` from the version check of `Line::parse` (`apps/cli/output/decode.mbt:46-48`), before the reader reads a field. This is true for a line in the form of v0.14.0, and also for a line in the new form at `"v":"0.1.0"` that a build of the integration branch wrote before this revision. The version check needs no new code: it follows from `RecordType::version`. A unit test fixes it for each of the three types, as the test at `apps/cli/output/output_test.mbt:420-436` does for `project` and `workspace`, and a scenario of the requirement "Wrapper union encoding in JSONL records" states it.

For the worked example, release v0.14.0 writes the run as:

```json
{"v":"0.1.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"campaign","health":"off_plan","branch":"campaign/extensions-wave-a",...,"pull_request":{"state":"open","number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}}
```

The new command writes the line of REC-1 at `"v":"0.2.0"`. When it reads the v0.14.0 line, for example in `kb validate --stdin`, it stops with `standard input line 1: ` and the unsupported version error, and exits with 2.

Why:

- The requirement "Wrapper union encoding in JSONL records" requires the new line and the unchanged earlier schema file. The first plan used a condition for a record type that no release wrote. That condition is now false for the three types.
- A reader that checks the line, such as the reader of the command, then refuses an old line with an error that names the version. With the line `0.1` kept, the same reader reads a v0.14.0 line and a new line as the same version, and refuses the one that it does not know with an invalid field error. That error names a field and not the cause.
- A script that reads the `0.1` schema of v0.14.0 still has the description of the lines that v0.14.0 writes.

Alternative: keep the line `0.1` and change the `0.1` schemas in place, as the first plan did. Rejected: it breaks the requirement, and the `0.1` schema of v0.14.0 then describes two forms that cannot both be true.

Alternative: a reader that reads the line `0.1` and the line `0.2` of the three types. Rejected: the precedent reads one line for each record type, no consumer in the repository reads the old line, and the reader of the old forms is code that must stay until `1.0.0`. The server record format 1 has such a reader (`migrate-union-wire-encoding`, SRV-1), because a running server writes that file. No running program needs a JSONL line of v0.14.0.

Alternative: put the version change in a new change of its own. Rejected: the code of the wrapper forms is already on the integration branch, and the requirements of this change name the version of each record. Two changes would each name a different version for the same records.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A release is cut from `main` before wave C lands, and it has the old forms. Then the in-place change breaks released output. | This risk occurred: release v0.14.0 (2026-12-10) has #132 and #138. The check of the first plan (task 7.1) was to stop and ask the owner. The mitigation became REC-10: the three record types move to the line `0.2`, and the `0.1` schemas keep the bytes of v0.14.0. The campaign driver records the release fact and the question to the owner in issue #106 (task 7.1). |
| A script that reads the records of v0.14.0 reads a line of the new command. | The line has `"v":"0.2.0"`, so a reader that checks the compatibility line refuses it with a clear error, and the `0.2` schema describes it. The `BREAKING CHANGE:` footer of task 7.4 puts the break in the changelog of the next release. |
| The reader of the new command gets a line that v0.14.0 wrote. | It refuses the line with `UnsupportedVersion` and the record type and the version, before it reads a field (REC-10). A unit test of task 8.1 fixes it for each of the three types. |
| A `0.1.json` file differs from v0.14.0 after the change, for example from a merge of the integration branch. | Task 8.3 restores the files from the tag and adds a test of `tests/cli-laws` that compares the SHA-256 of each file with v0.14.0, so `mise run test` fails on any change of a byte. `.gitattributes` gives the files LF line ends on each system. Tasks 7.3 and 8.3 also run `git diff --exit-code v0.14.0`. |
| The documents, the acceptance scenarios or the expected lines of the tests still name `"v":"0.1.0"` for the three types. | Task 8.1 changes the expected version first, so that each such test fails before the version changes. Task 8.4 changes the documents and checks them with a search. |
| The public types `ProductRecord`, `ProductComponentSummary` and `ProductRecordKind`, and the version of three record types, change in the published package `apps/cli/output` that v0.14.0 has. | The change is a breaking change in Conventional Commits (`!` and a `BREAKING CHANGE:` footer), so the changelog names it (task 7.4). The command and the tests are the only users in the repository (task 6.2). |
| A `Custom` value with a blank text, or with spaces at its start or end, does not read back as the same value. | The server does not give such a value (REC-7), and the generators of the laws do not make it. |
| The law "every written record matches the schema of its type" fails between the change of the `product` encoder and the change of its schema. | Task 6.2 does not run the whole package `tests/cli-laws`, task 6.3 expects this one failure, and task 6.4 runs the whole package after the schema changes. |
| A record value with `Unknown` and a pull request loses the pull request in the line. | The reply cannot give that value (`RunsReport` refuses it). The writer gives `Unknown` precedence (REC-2), and a unit test of task 2.1 fixes it. |
| A line has more than one wrong field, and the error names only the first field that the reader reads. | The reader stops at the first wrong field. Each refusal scenario gives a line with the new form in each other field, so the field in the error is certain. |
| The law "every written record matches the schema of its type" fails between the change of the encoder and the change of the schemas. | No task between them runs the whole package `tests/cli-laws`. Task 3.2 runs it after the schemas change. |
| The schema check change could change the result of an existing `allOf` rule. | A `const` is a sub-schema, so the result is the same. The law "every written record matches the schema of its type" runs on all record types, and the test "the schema check enforces wrapper unions" keeps its expected problems. |
| A second GitHub adapter cannot be shown in the record. | The record type requirement names three cases. A new adapter needs a new compatibility line (REC-2). |

## Migration Plan

The change lands with wave C in the integration pull request of `campaign/extensions-wave-c`, in the release after v0.14.0. The title of that pull request marks a breaking change (`!`), and its squash-merge message has a `BREAKING CHANGE:` footer that names the move to the line `0.2` and the refusal of a `0.1.x` line. `scripts/release.mbtx` (lines 756-790 and 1210) and `cliff.toml` (lines 32-36) read that footer for the changelog (task 7.4). No data on disk changes.

To roll back before a release has the line `0.2`, revert all commits of the change: the old forms come back at `0.1.0`, as in v0.14.0, and the `0.1` schemas are already the same as in v0.14.0. Do not revert only the commit of the version (task 8.2): the new forms then come back at `0.1.0`, and the `0.1` schemas do not describe them. After a release has the line `0.2`, a roll back is a new change with a new compatibility line. The delivery records and the `product` record are in different commits of groups 2 to 6, so each can be reverted alone, with its part of group 8.

## Open Questions

- The owner can overrule REC-10 in issue #106. The other choice is the first plan (keep the line `0.1` and change its schemas in place), which breaks the requirement "Wrapper union encoding in JSONL records" for a released record type. Until the owner answers, the change follows REC-10.
