# Proposal

## Why

The JSONL records `delivery.run` and `delivery.parked_run` of `mission-control run list --format jsonl` (#132) do not use the union encoding of `CODING_STANDARDS.md`. They write lower-case and snake-case names (`"kind":"campaign"`, `"health":"off_plan"`, `"reason":"merged"`) and a discriminator field (`"pull_request":{"state":"open",...}`). This disagrees with the requirement "Wrapper union encoding in JSONL records" of `cli/jsonl-output`. It also disagrees with the reply of `list_runs`, which gives the same values as `"Campaign"`, `"OffPlan"` and `{"Merged":96}`. A script that reads the reply and the records must know two names for each value.

No release has these records. The last release, v0.13.0, does not contain #132 (`git tag --contains a01047ab` gives no tag). The owner decided on 2026-12-09 in issue #106 that the records change in place now: the `0.1.0` encoding and the `0.1` JSON Schemas change, with no version bump. After a release, the same correction needs a new compatibility line.

Example, one run with an open pull request:

```text
before: "kind":"campaign","health":"off_plan",...,"pull_request":{"state":"open","number":121,...}
after:  "kind":"Campaign","health":"OffPlan",...,"pull_request":{"Open":{"number":121,...}}
```

The `product` record of `mission-control product list --format jsonl` (#138) has the same fault. It writes `"kind":"product"`, a charter with the discriminator field `status` and the lower-case field `source` (`"charter":{"status":"present","source":"linked",...}`), `"target_kind":"unresolved"` in each connection, and the labels of `VersioningStrategy` and `ProductLifecycle` (`"semver"`, `"active"`, or the custom text) in place of their constructor names. The reply of `list_products` gives the same values as `"Product"`, `{"Present":{"source":{"LinkedDocument":{...}},...}}`, `"Unresolved"`, `"SemVer"` and `"Active"`. No release has this record either: `git tag --contains f492b11c` (the commit of #138) gives no tag. The owner decided on 2026-12-10 in issue #106 to fold the `product` record into this change, with the same rules: the `0.1.0` encoding and the `0.1` JSON Schema change in place.

```text
before: "kind":"suite",...,"versioning_strategy":"yearly","lifecycle":"active",...,"charter":{"status":"present","source":"inline","title":"Office",...}
after:  "kind":"Suite",...,"versioning_strategy":{"Custom":"yearly"},"lifecycle":"Active",...,"charter":{"Present":{"source":"InlineSection","title":"Office",...}}
```

## What Changes

- **BREAKING** (unreleased record types only): `delivery.run` gives `kind` and `health` as the constructor names of `RunKind` and `RunHealth`, such as `"Campaign"` and `"OffPlan"`.
- **BREAKING** (unreleased): `delivery.run` gives `pull_request` as one of three wrapper forms: `{"Unknown":"<reason>"}`, `"NotOpen"` or `{"Open":{...}}`. The object of `Open` has `number`, `title`, `draft` and `url`, as the old form has. The head branch of the pull request is the field `branch` of the record. The field `state` goes away.
- **BREAKING** (unreleased): `delivery.parked_run` gives `reason` as `{"Merged":96}` or `"Idle"`. The field `merged_pull_request` goes away.
- The JSONL reader reads only the new forms. It refuses each old form, an `Open` pull request with no `branch`, and the reason `Merged` with no `branch`, with an invalid field error that names the record type and the field.
- The schemas `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json` change in place. The version of both record types stays `0.1.0`.
- **BREAKING** (unreleased): `product` gives `kind` as `"Product"`, `"Suite"` or `"Component"`.
- **BREAKING** (unreleased): `product` gives `charter` in the JSON of `CharterStatus`: `"Missing"`, or `{"Present":{...}}` with `source` as `"InlineSection"` or `{"LinkedDocument":{"bundle_label":...,"document_path":...}}`. The fields `status` and the flat `bundle_label` and `document_path` of the charter go away.
- **BREAKING** (unreleased): `product` gives `versioning_strategy` and `lifecycle`, at the top level and in each item of `components`, in the JSON of `VersioningStrategy` and `ProductLifecycle`, such as `"SemVer"`, `"Active"` or `{"Custom":"yearly"}`. Each connection gives `target_kind` as `"Product"`, `"Component"` or `"Unresolved"`.
- The JSONL reader reads only the new forms of the `product` record. It refuses each old form, a blank `Custom` text, and a standalone component with a `suite`, a member product or a component, with an invalid field error that names `product` and the top-level field. It reads an absent or `null` versioning strategy or lifecycle as no value. The schema has the same rule for a standalone component.
- The schema `apps/cli/schemas/product/0.1.json` changes in place. The version of the record type stays `0.1.0`.
- The requirement "Wrapper union encoding in JSONL records" states when a record type keeps its compatibility line: when no release wrote it.
- Out of scope:
  - The text output of `run list` (`Off plan`, `merged #96`, `idle`, `unknown`) does not change.
  - The text output of `product list` (`product`, `component`, `active`, `ok`, `missing`) does not change.
  - The contracts and the replies of `list_runs` and `list_products` do not change.
  - The fields of the `product` record that are free text stay strings: `version`, `owner`, the `kind` of a component, the `relation`, `protocol` and `description` of a connection, the `version`, `date` and `status` of a requirements document, and the `value` of an attribute.
  - The shape of the `product` record stays one object with the field `kind` for the three kinds. The change does not make the record a union such as `{"Product":{...}}`.
  - Other record types that still have lower-case or discriminator fields (`finding` `subject`, `workspace.source` `origin_kind`, `bundle_kind` and `status`, `doctor.check` `status`) do not change. Each needs a new compatibility line, because a release has them.
  - The parked subject (a branch or a change on the base) stays as the fields `name` and `branch`. The approved wave plan names only the kind, the health, the reason and the pull request.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli/jsonl-output`: the requirements "Wrapper union encoding in JSONL records", "Delivery run record type", "Delivery parked run record type" and "Product record type" change. A new requirement states that the reader refuses the old forms of the two delivery records, a second new requirement states the same for the `product` record, and a third states how the reader reads an absent or `null` optional union of the `product` record.
- `cli/product`: the requirement "Product list in JSONL" changes. It names the kinds `"Product"`, `"Suite"` and `"Component"`.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave C, on the integration branch `campaign/extensions-wave-c`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module: `moonrockz/mission-control-cli` only (packages `apps/cli/output` and `apps/cli/command`). `moonrockz/mission-control-contracts` does not change: the change reuses the `ToJson` and `FromJson` of `RunKind`, `RunHealth`, `ParkedReason`, `CharterStatus`, `ResourceConnection`, `VersioningStrategy` and `ProductLifecycle`.
- Public API of `apps/cli/output` (unreleased): the fields `versioning_strategy` and `lifecycle` of `ProductRecord` and `ProductComponentSummary` change from `String?` to `@app.VersioningStrategy?` and `@app.ProductLifecycle?`. `ProductRecordKind::wire_name` goes away, and `ProductRecordKind` gets `ToJson` and `FromJson`.
- Code: `apps/cli/output/encode.mbt`, `apps/cli/output/decode.mbt`, `apps/cli/output/record.mbt`, `apps/cli/command/product.mbt`, and a new record-local union of the pull request of a run in `apps/cli/output`.
- Schemas: `apps/cli/schemas/delivery.run/0.1.json`, `apps/cli/schemas/delivery.parked_run/0.1.json`, `apps/cli/schemas/product/0.1.json`.
- Tests: `apps/cli/output/output_test.mbt`, `tests/cli-laws/schema_wbtest.mbt` (the schema check reads an `if` with a sub-schema, `maxItems`, and `not` and `properties` in `then`), `tests/cli-laws/laws_wbtest.mbt` (the generator of the `product` record), `tests/cli-acceptance/features/run-list.feature`, `tests/cli-acceptance/features/product-list.feature` and `tests/cli-acceptance/features/jsonl-output.feature`.
- Documents: `docs/guides/web-ui.md` (the `run list` section and the section "List the products of a project").
- Consumers: a script that read the records of a build of `main` after #132 or #138 must read the new forms. No released program wrote the old forms.
