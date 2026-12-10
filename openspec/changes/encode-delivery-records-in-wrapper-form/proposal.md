# Proposal

## Why

The JSONL records `delivery.run` and `delivery.parked_run` of `mission-control run list --format jsonl` (#132) do not use the union encoding of `CODING_STANDARDS.md`. They write lower-case and snake-case names (`"kind":"campaign"`, `"health":"off_plan"`, `"reason":"merged"`) and a discriminator field (`"pull_request":{"state":"open",...}`). This disagrees with the requirement "Wrapper union encoding in JSONL records" of `cli/jsonl-output`. It also disagrees with the reply of `list_runs`, which gives the same values as `"Campaign"`, `"OffPlan"` and `{"Merged":96}`. A script that reads the reply and the records must know two names for each value.

A release has these records. Release v0.14.0 (tag `v0.14.0`, commit `1a17db68`, published on 2026-12-10) contains #132: `git tag --contains a01047ab` gives `v0.14.0`. That release writes `delivery.run` and `delivery.parked_run` at `"v":"0.1.0"` in the old form (`git show v0.14.0:apps/cli/output/encode.mbt`, lines 79 and 89), and it has the old schemas `apps/cli/schemas/delivery.run/0.1.json` and `apps/cli/schemas/delivery.parked_run/0.1.json`.

The owner decided on 2026-12-09 in issue #106 that the records change in place, with no version bump, because at that time no release had them. That premise is now false. The requirement "Wrapper union encoding in JSONL records" (`openspec/specs/cli/jsonl-output/spec.md:140`) states that such a change SHALL advance the record compatibility line before `1.0.0`, and that the repository SHALL keep each earlier schema file unchanged. So the campaign driver decided on 2026-12-10 that the record types move to the new compatibility line `0.2`, as `project` and `workspace` did in the change `migrate-union-wire-encoding`. The owner can overrule this decision in issue #106.

Example, one run with an open pull request:

```text
before (v0.14.0): {"v":"0.1.0","delivery.run":{...,"kind":"campaign","health":"off_plan",...,"pull_request":{"state":"open","number":121,...}}}
after:            {"v":"0.2.0","delivery.run":{...,"kind":"Campaign","health":"OffPlan",...,"pull_request":{"Open":{"number":121,...}}}}
```

The `product` record of `mission-control product list --format jsonl` (#138) has the same fault. It writes `"kind":"product"`, a charter with the discriminator field `status` and the lower-case field `source` (`"charter":{"status":"present","source":"linked",...}`), `"target_kind":"unresolved"` in each connection, and the labels of `VersioningStrategy` and `ProductLifecycle` (`"semver"`, `"active"`, or the custom text) in place of their constructor names. The reply of `list_products` gives the same values as `"Product"`, `{"Present":{"source":{"LinkedDocument":{...}},...}}`, `"Unresolved"`, `"SemVer"` and `"Active"`. Release v0.14.0 has this record too: `git tag --contains f492b11c` (the commit of #138) gives `v0.14.0`, and the release writes the record at `"v":"0.1.0"` in the old form (`git show v0.14.0:apps/cli/output/encode.mbt`, line 151). The owner decided on 2026-12-10 in issue #106 to fold the `product` record into this change. It moves to the compatibility line `0.2` with the two delivery records.

```text
before (v0.14.0): {"v":"0.1.0","product":{...,"kind":"suite",...,"versioning_strategy":"yearly","lifecycle":"active",...,"charter":{"status":"present","source":"inline","title":"Office",...}}}
after:            {"v":"0.2.0","product":{...,"kind":"Suite",...,"versioning_strategy":{"Custom":"yearly"},"lifecycle":"Active",...,"charter":{"Present":{"source":"InlineSection","title":"Office",...}}}}
```

## What Changes

- **BREAKING**: the record types `delivery.run`, `delivery.parked_run` and `product` move to the compatibility line `0.2`. The command writes them at `"v":"0.2.0"`. Release v0.14.0 writes them at `"v":"0.1.0"`.
- **BREAKING**: `delivery.run` gives `kind` and `health` as the constructor names of `RunKind` and `RunHealth`, such as `"Campaign"` and `"OffPlan"`.
- **BREAKING**: `delivery.run` gives `pull_request` as one of three wrapper forms: `{"Unknown":"<reason>"}`, `"NotOpen"` or `{"Open":{...}}`. The object of `Open` has `number`, `title`, `draft` and `url`, as the old form has. The head branch of the pull request is the field `branch` of the record. The field `state` goes away.
- **BREAKING**: `delivery.parked_run` gives `reason` as `{"Merged":96}` or `"Idle"`. The field `merged_pull_request` goes away.
- On the line `0.2`, the JSONL reader reads only the new forms. It refuses each old form, an `Open` pull request with no `branch`, and the reason `Merged` with no `branch`, with an invalid field error that names the record type and the field.
- **BREAKING**: `product` gives `kind` as `"Product"`, `"Suite"` or `"Component"`.
- **BREAKING**: `product` gives `charter` in the JSON of `CharterStatus`: `"Missing"`, or `{"Present":{...}}` with `source` as `"InlineSection"` or `{"LinkedDocument":{"bundle_label":...,"document_path":...}}`. The fields `status` and the flat `bundle_label` and `document_path` of the charter go away.
- **BREAKING**: `product` gives `versioning_strategy` and `lifecycle`, at the top level and in each item of `components`, in the JSON of `VersioningStrategy` and `ProductLifecycle`, such as `"SemVer"`, `"Active"` or `{"Custom":"yearly"}`. Each connection gives `target_kind` as `"Product"`, `"Component"` or `"Unresolved"`.
- On the line `0.2`, the JSONL reader reads only the new forms of the `product` record. It refuses each old form, a blank `Custom` text, and a standalone component with a `suite`, a member product or a component, with an invalid field error that names `product` and the top-level field. It reads an absent or `null` versioning strategy or lifecycle as no value. The schema has the same rule for a standalone component.
- New schemas `apps/cli/schemas/delivery.run/0.2.json`, `apps/cli/schemas/delivery.parked_run/0.2.json` and `apps/cli/schemas/product/0.2.json` describe the new forms.
- The files `0.1.json` of the three record types keep the bytes of release v0.14.0, for the readers of the line `0.1`. The integration branch changed them in place before this revision, so the change puts the v0.14.0 bytes back. A test of `tests/cli-laws` compares the SHA-256 of each file with the SHA-256 of the file of v0.14.0, and `.gitattributes` gives the files LF line ends on each system. The manual `git diff --exit-code v0.14.0` of tasks 7.3 and 8.3 checks the same.
- **BREAKING**: the JSONL reader of the command refuses a line of the three record types with `"v":"0.1.x"`, such as a line that v0.14.0 writes, with an unsupported version error that names the record type and the version. This is the rule of the reader for each record type on an earlier line, such as a `project` or `workspace` line with `"v":"0.1.0"`.
- The text of the requirement "Wrapper union encoding in JSONL records" stays as in the main spec: the command advances the compatibility line, and the repository keeps each earlier schema file unchanged. The requirement gets scenarios for the three record types on the line `0.2`.
- Out of scope:
  - A reader for the line `0.1` of the three record types. The reader of the command reads one line for each record type.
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

- `cli/jsonl-output`: the requirements "Wrapper union encoding in JSONL records", "Delivery run record type", "Delivery parked run record type" and "Product record type" change. They name the version `0.2.0`, the `0.2` schemas, the unchanged `0.1` schemas and the refusal of a line on the line `0.1`. A new requirement states that the reader refuses the old forms of the two delivery records, a second new requirement states the same for the `product` record, and a third states how the reader reads an absent or `null` optional union of the `product` record.
- `cli/product`: the requirement "Product list in JSONL" changes. It names the kinds `"Product"`, `"Suite"` and `"Component"`.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave C, on the integration branch `campaign/extensions-wave-c`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module: `moonrockz/mission-control-cli` only (packages `apps/cli/output` and `apps/cli/command`). `moonrockz/mission-control-contracts` does not change: the change reuses the `ToJson` and `FromJson` of `RunKind`, `RunHealth`, `ParkedReason`, `CharterStatus`, `ResourceConnection`, `VersioningStrategy` and `ProductLifecycle`.
- Public API of `apps/cli/output` (released in v0.14.0): the fields `versioning_strategy` and `lifecycle` of `ProductRecord` and `ProductComponentSummary` change from `String?` to `@app.VersioningStrategy?` and `@app.ProductLifecycle?`. `ProductRecordKind::wire_name` goes away, and `ProductRecordKind` gets `ToJson` and `FromJson`. `RecordType::version` gives `0.2.0` for `DeliveryRunType`, `DeliveryParkedRunType` and `ProductType`. These are breaking changes of a published package.
- Repository settings: `.gitattributes` gives the three `0.1.json` files LF line ends.
- Code: `apps/cli/output/encode.mbt`, `apps/cli/output/decode.mbt`, `apps/cli/output/record.mbt` (the version of the three record types), `apps/cli/command/product.mbt`, and a new record-local union of the pull request of a run in `apps/cli/output`.
- Schemas: new `apps/cli/schemas/delivery.run/0.2.json`, `apps/cli/schemas/delivery.parked_run/0.2.json` and `apps/cli/schemas/product/0.2.json`. The three `0.1.json` files are the same as in v0.14.0. `apps/cli/schemas/README.md` names the three types on the line `0.2`.
- Tests: `apps/cli/output/output_test.mbt` (the version `0.2.0` in the expected lines, and the refusal of a `0.1.0` line), `tests/cli-laws/schema_wbtest.mbt` (the schema check reads an `if` with a sub-schema, `maxItems`, and `not` and `properties` in `then`; the laws read the `0.2` schemas; a test pins the bytes of the three `0.1.json` files), `tests/cli-laws/docs_wbtest.mbt` (the example lines of `docs/guides/web-ui.md` read back as the same text), `tests/cli-laws/laws_wbtest.mbt` (the generator of the `product` record), `tests/cli-acceptance/features/run-list.feature`, `tests/cli-acceptance/features/product-list.feature` and `tests/cli-acceptance/features/jsonl-output.feature`.
- Documents: `docs/guides/web-ui.md` (the `run list` section and the section "List the products of a project": the example lines at `"v":"0.2.0"` and the links to the `0.2` schemas).
- Consumers: a script that reads the records of v0.14.0 must read the new forms and the version `0.2.0`. A reader that checks the compatibility line, as the reader of the command does, refuses a line of the other line with a clear error, and does not read a field in the wrong form. The changelog of the next release names the break, because the squash-merge message has `!` and a `BREAKING CHANGE:` footer (task 7.4).
