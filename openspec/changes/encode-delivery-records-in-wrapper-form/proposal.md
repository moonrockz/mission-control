# Proposal

## Why

The JSONL records `delivery.run` and `delivery.parked_run` of `mission-control run list --format jsonl` (#132) do not use the union encoding of `CODING_STANDARDS.md`. They write lower-case and snake-case names (`"kind":"campaign"`, `"health":"off_plan"`, `"reason":"merged"`) and a discriminator field (`"pull_request":{"state":"open",...}`). This disagrees with the requirement "Wrapper union encoding in JSONL records" of `cli/jsonl-output`. It also disagrees with the reply of `list_runs`, which gives the same values as `"Campaign"`, `"OffPlan"` and `{"Merged":96}`. A script that reads the reply and the records must know two names for each value.

No release has these records. The last release, v0.13.0, does not contain #132 (`git tag --contains a01047ab` gives no tag). The owner decided on 2026-12-09 in issue #106 that the records change in place now: the `0.1.0` encoding and the `0.1` JSON Schemas change, with no version bump. After a release, the same correction needs a new compatibility line.

Example, one run with an open pull request:

```text
before: "kind":"campaign","health":"off_plan",...,"pull_request":{"state":"open","number":121,...}
after:  "kind":"Campaign","health":"OffPlan",...,"pull_request":{"Open":{"number":121,...}}
```

## What Changes

- **BREAKING** (unreleased record types only): `delivery.run` gives `kind` and `health` as the constructor names of `RunKind` and `RunHealth`, such as `"Campaign"` and `"OffPlan"`.
- **BREAKING** (unreleased): `delivery.run` gives `pull_request` as one of three wrapper forms: `{"Unknown":"<reason>"}`, `"NotOpen"` or `{"Open":{...}}`. The object of `Open` has `number`, `title`, `draft` and `url`, as the old form has. The head branch of the pull request is the field `branch` of the record. The field `state` goes away.
- **BREAKING** (unreleased): `delivery.parked_run` gives `reason` as `{"Merged":96}` or `"Idle"`. The field `merged_pull_request` goes away.
- The JSONL reader reads only the new forms. It refuses each old form, an `Open` pull request with no `branch`, and the reason `Merged` with no `branch`, with an invalid field error that names the record type and the field.
- The schemas `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json` change in place. The version of both record types stays `0.1.0`.
- The requirement "Wrapper union encoding in JSONL records" states when a record type keeps its compatibility line: when no release wrote it.
- Out of scope:
  - The text output of `run list` (`Off plan`, `merged #96`, `idle`, `unknown`) does not change.
  - The contracts and the reply of `list_runs` do not change.
  - Other record types that still have lower-case or discriminator fields (`finding` `subject`, `workspace.source` `origin_kind`, `bundle_kind` and `status`, `doctor.check` `status`) do not change. Each needs a new compatibility line, because a release has them.
  - The parked subject (a branch or a change on the base) stays as the fields `name` and `branch`. The approved wave plan names only the kind, the health, the reason and the pull request.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli/jsonl-output`: the requirements "Wrapper union encoding in JSONL records", "Delivery run record type" and "Delivery parked run record type" change. A new requirement states that the reader refuses the old forms of the two delivery records.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave C, on the integration branch `campaign/extensions-wave-c`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module: `moonrockz/mission-control-cli` only (package `apps/cli/output`). `moonrockz/mission-control-contracts` does not change: the change reuses the `ToJson` and `FromJson` of `RunKind`, `RunHealth` and `ParkedReason`.
- Code: `apps/cli/output/encode.mbt`, `apps/cli/output/decode.mbt`, and a new record-local union of the pull request of a run in `apps/cli/output`.
- Schemas: `apps/cli/schemas/delivery.run/0.1.json`, `apps/cli/schemas/delivery.parked_run/0.1.json`.
- Tests: `apps/cli/output/output_test.mbt`, `tests/cli-laws/schema_wbtest.mbt` (the schema check reads an `if` with a sub-schema), `tests/cli-acceptance/features/run-list.feature` and `tests/cli-acceptance/features/jsonl-output.feature`.
- Documents: `docs/guides/web-ui.md` (the `run list` section).
- Consumers: a script that read the records of a build of `main` after #132 must read the new forms. No released program wrote the old forms.
