# Mission Control knowledge

Use `moonrockz/mission-control-knowledge` to add conventions, validation,
scoring, workflows and storage to [OKF documents](../okf/README.md).
A profile can supply metadata for a Markdown file without changing the file.

## Migrate from the combined OKF module

Add `moonrockz/mission-control-knowledge` at the same version as
`moonrockz/okf`. Keep the format import for documents, bundles, graphs,
registers and clocks. Use the following aliases in your package manifest.

```text
import {
  "moonrockz/okf",
  "moonrockz/mission-control-knowledge" @knowledge,
}
```

| Previous use | Replacement |
| --- | --- |
| `@okf.Profile`, `@okf.validate`, rules, reports and points | Use `@knowledge` for these names |
| `@okf.load_bundle` or `@okf.discover` with profiles | `@knowledge.load_bundle` or `@knowledge.discover` |
| `bundle.update(set, profiles~)` | `@knowledge.update_bundle(bundle, set, profiles~)` |
| `@okf.Graph::build(kb, profiles~)` | `@knowledge.build_graph(kb, profiles~)` |
| `@okf.typed_references` with profiles | `@knowledge.typed_references` |
| `@okf.document_view`, metadata facts and EARS classifiers | Use `@knowledge` for these names |
| `moonrockz/okf/<package>` except `edit` | Replace the prefix with `moonrockz/mission-control-knowledge/` |

Rule names use lower-case kebab case. Catch `RuleDefinitionError` when
constructing them or implementing profile rules and severities. A
caller-supplied link has the origin `Supplied`, formerly `FromProfile`.

Keep the same profiles for an incremental update. Reload the bundle when
their definitions change. Existing files and stores need no conversion.

## Packages

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/okf` | Document model, frontmatter, links, link graph, indexes, logs, queries and search | all |
| `moonrockz/mission-control-knowledge` | Profiles, resource views, validation and rules | all |
| `moonrockz/mission-control-knowledge/scoring` | Scores, grades and scorecards | all |
| `moonrockz/mission-control-knowledge/packs` | YAML and Rego rule packs | all |
| `moonrockz/mission-control-knowledge/workflows` | Delivery workflow packs | all |
| `moonrockz/mission-control-knowledge/product` | Product profiles and policy | all |
| `moonrockz/mission-control-knowledge/types` | The types that a workspace declares in RDF, and their built-in ancestors | all |
| `moonrockz/mission-control-knowledge/reviews` | Review conventions | all |
| `moonrockz/mission-control-knowledge/markdown` | Markdown views | all |
| `moonrockz/okf/edit` | Text edits that keep every other byte, and edit plans | all |
| `moonrockz/mission-control-knowledge/provider` | Async `DocumentStore`, `IndexProvider` and `SearchProvider` traits, loading and plan application | all (async: native, wasm, js) |
| `moonrockz/mission-control-knowledge/memory` | In-memory store, index and search providers | all (async: native, wasm, js) |
| `moonrockz/mission-control-knowledge/conformance` | Conformance checks for new providers | native, wasm, js |
| `moonrockz/mission-control-knowledge/fs` | File system store | native, wasm |
| `moonrockz/mission-control-knowledge/fs/node` | File system store over `node:fs/promises` (Node.js 20.16+, Bun, Deno) | js |
| `moonrockz/mission-control-knowledge/fs/browser` | Store over the File System Access API | js |
| `moonrockz/mission-control-knowledge/idb` | Store over IndexedDB, for pages and workers in every browser | js |
| `moonrockz/mission-control-knowledge/openspec` | OpenSpec profile, structured view, import and export | all |

## Validate

```moonbit
let knowledge = @okf.discover(set)
let report = @knowledge.validate(
  knowledge,
  [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
  @okf.FixedClock::at("2026-10-23T00:00:00Z"),
  config=@knowledge.ValidationConfig(
    overrides=[(@knowledge.RuleName("link-broken"), Error)],
    disabled=[@knowledge.RuleName("duplicate-title")],
  ),
)
report.findings()      // sorted by severity, subject, line and rule
report.fails(strict=true)
report.restrict([document_key]) // the findings for these documents, and every finding that is not about a document
```

`Report::restrict` keeps the findings about the given documents and every
finding whose subject is the config, a rule pack, a profile or a stray file.
Its counts and `fails` use the kept findings only. A rule reports an issue about
a rule pack with `Issue::pack(path, message, line?)`; its subject is
`PackSubject(path)`, which sorts after the config and before profiles.

A config that names a rule that no active rule set defines gives a
`validation-config-unknown-rule` warning, and a profile whose definitions break
a rule gives a `profile-invalid` error.

`okf_v03_conformance()` holds the OKF v0.3 section 11.1 rules (valid YAML
frontmatter in every Markdown file, no frontmatter on sub-indexes or `log.md`,
and `YYYY-MM-DD` log headings). `okf_v02_conformance()` remains available for
OKF v0.2 bundles. `advisory()` holds rules that OKF tolerates, such as
non-concept Markdown files, missing titles, broken links, stale or malformed
`stale_after`, invalid timestamps or actors, incomplete verification/source/
computation contracts, index coverage and description drift. The caller chooses
their severities.

## Stores, indexes and search

Storage, indexing and search are async traits in `moonrockz/mission-control-knowledge/provider`.
`load(store)` reads documents into memory and then runs the core; `apply(plan,
store)` writes the changed documents.

| Runtime | Store |
| --- | --- |
| Tests, wasm-gc, any target | `@memory.MemoryStore` (its `snapshot()` is synchronous) |
| Native and wasm | `@fs.FsStore(@provider.StoreRoot(root))` |
| Node.js, Bun, Deno | `@node.NodeStore(@provider.StoreRoot(root))` |
| Browser, origin private file system | `@browser.BrowserStore::origin_private(path=@okf.StoreDir("kb"))` |
| Browser, a directory that the user selects | `@browser.BrowserStore(@browser.pick_directory())` |
| Browser or worker, IndexedDB | `@idb.IdbStore::open(database=@idb.DatabaseName("kb"))` |

MoonBit has one js target, so choose the Node.js or the browser store by the
package you import. A `StoreError` names a location relative to the store root
(`FileAt(StorePath)` or `DirectoryAt(StoreDir)`), never a host path, so every
store gives the same error for the same failure.

The browser store writes with one of three methods (`writes=`):

- `Writable` uses `FileSystemFileHandle.createWritable()` on the page.
- `SyncAccessWorker` sends each write to a dedicated worker that writes with
  `createSyncAccessHandle()`. The worker writes one file at a time, replaces
  the whole file in one session (truncate, write, flush, close), and closes the
  handle before it answers. When a step fails, it closes the handle and
  removes a file that it created. A failure after the truncate, such as a
  quota error during the write, can leave an existing file empty or partly
  written; `createWritable()` does not have this limit. The worker code is part
  of the package, so a page serves no extra file. One worker serves every store
  of the page. A worker that fails or does not answer within two minutes is
  stopped, and the next write starts a new one.
- The worker opens the origin private file system by itself, so worker writes
  need a store in that file system: a store from `origin_private`, or a store
  over `origin_private_root()` or a directory below it. A store over a
  directory that the user selected refuses worker writes with `InvalidPath`.
- `Auto`, the default, uses `createWritable()` when the browser has it, and the
  worker otherwise. The store chooses once, at its first write.

A browser can have a `createWritable()` that does not work: the stream closes
with no error, and the file is empty. The WebKit build that Playwright installs
on Windows does this. So the store does not trust the presence of the method.
After each `createWritable()` write, it compares the size of the file with the
size of the content. When they are different, the write raises `Failed` for the
file, and the message says how many bytes the file kept. So that another write
of the same file does not change the size before the check, a store does its
writes and deletes of one file one at a time, in the order that the caller
started them. Writes to other files run at the same time.

Safari 15.2 to 18 has no `createWritable()`, so `Auto` writes through the worker
there. Safari 26 has `createWritable()`; one report says that Safari 26.5 keeps a
temporary copy of each file that it writes, so `SyncAccessWorker` is a choice
there too. A page with a Content Security Policy needs `worker-src blob:` for the
worker; without it, a worker write fails with a store error that names
`worker-src blob:`. Reads, listings and deletes always run on the page.

`@idb.IdbStore` keeps each file in one record of an IndexedDB object store,
under its store path. A directory exists while a file is under it, and a file
cannot have the path of a directory or be under another file. Each write and
delete is one transaction, so a failed write, for example over the storage
quota, keeps the earlier content. When another connection upgrades or deletes
the database, the store opens its connection again at the next call. A browser can evict IndexedDB and origin
private data under storage pressure; for data that must stay, the application
can call `navigator.storage.persist()`. The library does not call it, because
the browser can show a prompt. `IdbStore::in_memory()` runs the same logic over
a map, for tests outside a browser.

`mise run test:browser` runs the store checks in Chromium, WebKit and Firefox.
WebKit in Playwright is close to Safari, but it is not the same browser.

`@memory.MemoryIndex` implements `IndexProvider` and
`SearchProvider` (BM25 over title, description, tags and body). A new provider,
for example over SQLite or RocksDB, proves its contract with
`@conformance.check_store`, `check_index` and `check_search`.

## Profiles

A profile adds conventions to OKF without changes to this module. Implement
`@knowledge.Profile`; every method has a default.

| Method | Adds |
| --- | --- |
| `vocabulary`, `bundle_keys` | Known frontmatter keys |
| `derive_metadata` | Metadata for a document without frontmatter |
| `registers` | Typed views of one concept type: record IDs, states, transitions with obligations, supersession |
| `reference_fields` | Fields whose values name documents or records |
| `templates` | Bodies for new concepts |
| `rule_sets`, `severities` | Validation rules and their preferred severities |
| `relations` | Links that a document implies |
| `options` | Preferred options |

`profile_conflicts` reports two profiles that define one key or register
differently. The tests hold a morphir reference profile, written with this API
only, that reproduces `morphir kb check` and `morphir kb decision list` on a copy
of the finos/morphir knowledge base.

## OpenSpec

`@openspec.OpenSpecProfile` reads an `openspec/` tree as a bundle. It derives
the types `Requirements Specification`, `Change` (the change's `proposal.md`),
`Design` and `Tasks`. A main specification and a spec delta have the same type,
`Requirements Specification`, and the derived field `baseline` tells them
apart: `current` for a main specification and `proposed` for a spec delta
(`@openspec.Baseline`). The built-in classifier `openspec-requirement-change`
gives each requirement in an `ADDED`, `MODIFIED` or `REMOVED` section of a spec
delta the fact `requirement-change` with the value `added`, `modified` or
`removed`. A requirement of a main specification has no such fact.

The profile links changes to their capabilities, and adds checks:
the three that `openspec validate --strict` runs (a requirement without a
scenario, without `SHALL` or `MUST`, or with a wrong scenario heading) and two
that OpenSpec runs only at archive time (a `MODIFIED` or `REMOVED` requirement
that matches nothing, and a delta for a capability that does not exist). Two
more checks report content that the view leaves out: a rename with only a
`FROM:` or a `TO:` line, and a capability, change or requirement value that is
not a valid name, a requirement heading without a name, or a `state` that is
not `active` or `archived`. Export refuses a name that is not valid.
`@openspec.view(bundle)` gives requirements, scenarios,
deltas and tasks with typed names (`CapabilityPath`, `ChangeName`,
`RequirementName`, `TaskNumber`), types (`OpenSpecType`) and states
(`ChangeState`). Native bundles can also use `Requirement` and `Scenario`
concepts.

Breaking change: earlier versions gave the types `Specification` and
`Spec Delta`, and found the kind of a document from its type text with
`OpenSpecType::of_concept_type`. That function is removed, because the type
text no longer tells the two files apart. Use `OpenSpecType::of_document` for
a document, `OpenSpecType::of_view` for a resource view, or
`OpenSpecType::of_type_and_baseline` for the two texts. A native concept needs
`type: Requirements Specification` with `baseline: current` or
`baseline: proposed`, and a concept with an old type gets an
`openspec-invalid-name` finding. `export_openspec` raises
`NoSpecificationKind` for a concept with an old type and for a
`Requirements Specification` concept without a valid `baseline`; its
`SpecificationKindProblem` names the key, the value and the correction. A rule pack selector changes in the same way:
`type: Spec Delta` becomes `type: Requirements Specification` with
`baseline: proposed`, and `type: Specification` becomes
`type: Requirements Specification` with `baseline: current`.
[OKF and OpenSpec](../../docs/guides/okf-and-openspec.md) has the full table.

The profile parses each requirement text as EARS with `moonrockz/ears`: the
OpenSpec dialect (`SHALL` and `MUST`, the usual determiners, `it` and `they`,
the lead-in `otherwise`), the project lexicon file, and a lexicon in code. The
view gives each requirement its `sentences` and `sentence_diagnostics`, and a
pronoun refers to the system of an earlier sentence of the requirement.
`OpenSpecProfile::of_tree(set, root)` reads the project lexicon from
`ears.yaml` at the root of the tree; `OpenSpecProfile(lexicon=...)` takes one in
code. Pass the profile to `view(bundle, profile~)`; without one, the view
parses with the OpenSpec dialect alone. List markers and `**` emphasis marks
are removed before parsing, and a finding names the file line of its sentence.

```yaml
# openspec/ears.yaml
name: my-project
systems: [Mission Control, Text comparison]
lead_ins: [for each]
```

Two more checks cover EARS: `openspec-requirement-not-ears` (a warning) reports
a requirement sentence that does not parse, with its line and the reason, and
`openspec-lexicon-invalid` reports a lexicon file that does not parse; the
profile then parses with the other dialects. Archived changes are history, so
the EARS check skips them.

`import_openspec` plans a native OKF bundle from a tree. Use
`export_openspec` to restore the tree. For example, Review can show
`design.html` as the Design document. OKF keeps that file as an asset with
its original name and bytes, even if the change also has a `design.md` concept.

### Breaking changes (`moonrockz/mission-control-knowledge/openspec` and `moonrockz/mission-control-knowledge/packs`)

- **BREAKING (`moonrockz/mission-control-knowledge/openspec`):** The legacy line-based OpenSpec spec
  and task parsers have been removed. Build a `ResourceView` with
  `OpenSpecProfile` / `openspec_classifiers` and call `SpecModel::of_view`,
  `task_groups_of_view`, `native_requirement_of_view`,
  `native_scenario_of_view`, or `@openspec.view`.
- **BREAKING (`FMT-1`, standalone `.rego` policies and `rego-classifier-failed`):**
  The rule-scope `# METADATA` key `custom.okf.classifier` is now reserved for
  Rego classifiers. A rule cannot combine `custom.okf.classifier` with
  `custom.okf.rule`, `severity`, `overridable`, or `replaces`; standalone
  `.rego` policies exporting only classifiers are now accepted. The rule name
  `rego-classifier-failed` is reserved by the rule-plan merge; a user check with
  that name is refused with `rule-override-refused`.
- **BREAKING (`ADMIT-1`, rule-plan admission limits):** The plan loader enforces
  fixed admission caps before reading or compiling sources in rule-plan order:
  at most `256` rule packs or standalone `.rego` policies per plan, at most
  `262,144` bytes (256 KiB) per source, and at most `128` Rego classifiers per
  plan. A source larger than `262,144` bytes or after the `256`th source is
  refused with `rule-pack-invalid` even when it contains only validation checks
  and no Rego classifiers.
