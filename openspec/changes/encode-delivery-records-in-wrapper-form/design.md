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
- No release has the two record types. `git tag --contains a01047ab` (the commit of #132) gives no tag. The last release is v0.13.0.
- The schema check of `tests/cli-laws/schema_wbtest.mbt` reads a subset of draft-07. In `allOf`, its `condition_holds` reads only a `const` of a property of `if`.

## Goals / Non-Goals

**Goals:**

- Each union in the two delivery records has the wrapper form of `CODING_STANDARDS.md`, with the constructor names as they are in the code.
- A union that the record takes from the contracts has the same JSON as in the reply of `list_runs`.
- The reader reads only the new forms, and it refuses each old form with an error that names the field.
- The two `0.1` schemas describe the new forms exactly, and the schema law checks them.

**Non-Goals:**

- A new compatibility line, or a reader that accepts the old forms. No release wrote them.
- A change of the other fields of the two records (`project`, `name`, `branch`, `tasks`, `size`, `last_commit_at`).
- A change of the text output of `run list`, or of the contracts.

## Decisions

The decisions follow one run and one parked run through the encoder, the schema and the reader. The worked example is the campaign run `extensions-wave-a` on the branch `campaign/extensions-wave-a`, with the health `OffPlan` and the open draft pull request #121, and the parked branch `feat/old` of the merged pull request #96.

#### Data flow of a delivery record

```mermaid
flowchart LR
  reply["list_runs reply<br/>(contracts JSON)"] --> record["DeliveryRunRecord<br/>DeliveryParkedRunRecord"]
  record --> encoder["Record::payload<br/>(contract to_json)"]
  encoder --> line["JSONL line, v 0.1.0"]
  line --> reader["Line::parse<br/>(contract from_json)"]
  reader --> record2["the same record value"]
  line -. "law" .-> schema["schema 0.1"]
```

The command reads the reply of the server, makes one record value for each run and each parked run, and writes it as a line. The reader turns the line back into the same record value, except for the one value that REC-2 names. See [Data flow of a delivery record](#data-flow-of-a-delivery-record).

### REC-1. Kind, health and reason use the JSON of the contracts

The encoder gives `kind`, `health` and `reason` with the `ToJson` of `RunKind`, `RunHealth` and `ParkedReason`. The reader reads them with the `FromJson` of the same types. The helpers `run_kind_name` and `run_health_name` go away.

For the example:

```json
{"v":"0.1.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"Campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}}}
{"v":"0.1.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":96}}}
{"v":"0.1.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"add-docx-format-adapter","last_commit_at":"2026-11-25T10:00:00.000Z","reason":"Idle"}}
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

### REC-4. The schemas change in place, and the schema check reads a sub-schema in `if`

The `0.1` schema of each record type changes. Each field keeps `"x-since": "0.1.0"`, because no other version of the record exists.

`delivery.run/0.1.json`:

- `kind`: `"enum": ["Spike", "Campaign", "Change", "Branch"]`.
- `health`: `"enum": ["OffPlan", "Stuck", "Drifting", "OnPlan", "Idle"]`. The description says that the records come in the order of health, `OffPlan` first.
- `pull_request`: `oneOf` with three branches, in the form of `position` in `workspace/0.2.json`: `{"const": "NotOpen"}`; an object with the one key `Unknown` and a string; an object with the one key `Open` and an object with the required keys `number` (an integer, at least 1), `title`, `draft` and `url`, and `"additionalProperties": false`. The old `allOf` on `state` goes away.

`delivery.parked_run/0.1.json`:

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

"Wrapper union encoding in JSONL records" says that a record with a contract union advances its compatibility line. The decision of the owner keeps the line for a record type that no release wrote, so the requirement gets that condition. Its text still names only contract unions. It does not cover the lower-case fields of `finding`, `workspace.source` and `doctor.check`. Those record types are released, and each needs its own change with a new compatibility line.

The two record type requirements name the exact JSON of each case. The new requirement "Reader of the delivery records" makes the refusal of the old forms a contract, with one scenario for each old form. It also covers the two combinations of fields that the record types do not allow: an `Open` pull request with no `branch`, and the reason `Merged` with no `branch`. The reader stops at the first wrong field, so each refusal scenario gives a line with the new form in each field except the one that it tests.

### REC-6. The parked subject keeps the fields `name` and `branch`

`ParkedSubject` is a union in the contracts (`Branch(LineName)` or `BaseChange(ChangeName)`). The record gives it as `name` and an optional `branch`, in the same form as `delivery.run`, and the reply of `list_runs` gives it as `branch` or `change`. Neither form has a lower-case name or a discriminator field. The approved wave plan in issue #106 names the kind, the health, the reason and the pull request, and not the subject. This change does not touch it.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A release is cut from `main` before wave C lands, and it has the old forms. Then the in-place change breaks released output. | Task 6.1 runs `git tag --contains a01047ab` before the integration pull request merges. If a tag contains it, stop and ask the owner for a new compatibility line. |
| A script that reads output of a build of `main` after #132 stops with an invalid field error. | No released program wrote the old forms. The error names the record type and the field, and the proposal names the consumers. |
| A record value with `Unknown` and a pull request loses the pull request in the line. | The reply cannot give that value (`RunsReport` refuses it). The writer gives `Unknown` precedence (REC-2), and a unit test of task 2.1 fixes it. |
| A line has more than one wrong field, and the error names only the first field that the reader reads. | The reader stops at the first wrong field. Each refusal scenario gives a line with the new form in each other field, so the field in the error is certain. |
| The law "every written record matches the schema of its type" fails between the change of the encoder and the change of the schemas. | No task between them runs the whole package `tests/cli-laws`. Task 3.2 runs it after the schemas change. |
| The schema check change could change the result of an existing `allOf` rule. | A `const` is a sub-schema, so the result is the same. The law "every written record matches the schema of its type" runs on all record types, and the test "the schema check enforces wrapper unions" keeps its expected problems. |
| A second GitHub adapter cannot be shown in the record. | The record type requirement names three cases. A new adapter needs a new compatibility line (REC-2). |

## Migration Plan

The change lands with wave C in the integration pull request of `campaign/extensions-wave-c`, before the next release. No data on disk changes. To roll back, revert the commit: the old forms come back on the same version `0.1.0`, which is safe only while no release has the new forms.
