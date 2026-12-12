# OKF

`moonrockz/okf` reads, queries, validates and edits knowledge bases in the
[Open Knowledge Format](https://github.com/open-knowledge-format/open-knowledge-format)
(OKF v0.3, with v0.2 compatibility): directories of Markdown concepts with YAML
frontmatter. It is built on [`moonrockz/mdc`](../mdc/README.md).

OKF does not define how to store, index, search or extend a knowledge base, so
this module keeps those concerns behind provider traits and a profile API.

## Packages

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/okf` | Document model, frontmatter, links, link graph, indexes, logs, queries, search, validation, profiles | all |
| `moonrockz/okf/edit` | Text edits that keep every other byte, and edit plans | all |
| `moonrockz/okf/provider` | Async `DocumentStore`, `IndexProvider` and `SearchProvider` traits, loading and plan application | all (async: native, wasm, js) |
| `moonrockz/okf/memory` | In-memory store, index and search providers | all (async: native, wasm, js) |
| `moonrockz/okf/conformance` | Conformance checks for new providers | native, wasm, js |
| `moonrockz/okf/fs` | File system store | native, wasm |
| `moonrockz/okf/fs/node` | File system store over `node:fs/promises` (Node.js 20.16+, Bun, Deno) | js |
| `moonrockz/okf/fs/browser` | Store over the File System Access API | js |
| `moonrockz/okf/idb` | Store over IndexedDB, for pages and workers in every browser | js |
| `moonrockz/okf/openspec` | OpenSpec profile, structured view, import and export | all |

## Load and query

The core is pure and synchronous. It works on a `DocumentSet` in memory, so it
runs on every target, including wasm-gc.

```moonbit
let set = @okf.DocumentSet::of_texts([
  ("kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Sales KB\n---\n"),
  ("kb/tables/orders.md", "---\ntype: BigQuery Table\ntitle: Orders\n---\nSee [customers](customers.md).\n"),
])
let knowledge = @okf.discover(set)            // every directory whose index.md has okf_version
let bundle = knowledge.bundles()[0]
let orders = bundle.concept(@okf.ConceptId("tables/orders")).unwrap()
orders.concept_type()                          // Some(ConceptType "BigQuery Table")
orders.links()                                 // body links with their origin and kind
let graph = @okf.Graph::build(knowledge)       // body links, concept path-field edges, backlinks, orphans, broken links
knowledge.filter([Current, TypeIs(@okf.ConceptType("metric")), HasTag("finance")])
knowledge.facet(Type)                          // or Tags, Bundles, Field(@okf.FieldKey("owner"))
@okf.search_knowledge(knowledge, @okf.SearchRequest("revenue", limit=@okf.SearchLimit(10)))
```

### Related documents

`Graph::related(start, depth, direction)` gives the start documents and the
documents that the graph connects to them within `depth` link steps
(`RelatedDepth(n)` refuses a number below 1 with `DepthError`). The direction is
`Outgoing` (what a document relies on), `Incoming` (what relies on it) or
`Both`. The walk follows links into other loaded bundles and skips file, URI,
fragment and broken targets. It adds `index.md` and `log.md` documents but does
not follow their links, unless they are start documents, because they link to
most of a bundle. The result is sorted and has no duplicates.

```moonbit
let orders : @okf.DocKey = { bundle: bundle.label(), path: @okf.BundlePath("/tables/orders.md") }
graph.related([orders], @okf.RelatedDepth::one(), Both)
// A deleted or renamed document has no backlinks. Find the documents that
// still link to its path, or start the walk from them:
graph.broken_links_to(@okf.StorePath("kb/tables/returns.md"))
graph.related([], @okf.RelatedDepth(2), Incoming, missing=[@okf.StorePath("kb/tables/returns.md")])
```

### Domain types

Values with rules are types with smart constructors, so a value that breaks a
rule cannot exist. Parse raw text once, where it enters, and then pass the type.

| Type | Rule |
| --- | --- |
| `BundleLabel` | Segments joined with `/`; no segment is empty or has `:` or white space |
| `StoreDir`, `StorePath`, `BundlePath`, `EntryName` | No segment escapes the root; an entry name is one segment |
| `ConceptType` | Not blank; equal without letter case |
| `FieldKey` | A plain frontmatter key that edits can write |
| `RuleName` | Lower-case kebab case |
| `SearchLimit` | 1 to 1000 |
| `LogDate` | A real calendar date, `YYYY-MM-DD` |
| `RegisterName`, `StateName`, `RecordId`, `IdWidth` | Not blank; an ID width is 1 to 9 |

Each constructor raises a typed error (`ValueError` or `PathError`) that names
the input. Values that are valid by construction have constructors that cannot
fail, such as `StoreDir::root()`, `SearchLimit::default()` and
`LogDate::of_instant(instant)`. Fixed sets are enums: `OkfVersion`, `Facet`,
`ScanField`, `LinkOrigin`, `IndexHeading`, `LogHeading` and `FindingSubject`.
Free text, such as titles, descriptions and messages, stays a `String`.

Typed accessors cover every OKF v0.3 concept and bundle field: `sources` (with
parsed `Actor` authors), `usage_window`, `generated`, `verified` (a single
mapping reads as a list; both `by` and valid RFC 3339 `at` are required),
`status` (with `Status::is_current()`), `superseded_by` (with cycle-safe
`Bundle::replacement_of()`), `stale_after`, root `index.md` metadata
(`title()`, `description()`, `license()`), and the Attested Computation fields
(`Bundle::locate_computation()`, `Bundle::attestability()`). `trust_tier()`
derives the tier from current `verified` events (`at >= generated.at`), keeping
earlier events in `historical_verifications()`. `freshness(now)` returns
`NoExpiry`, `Fresh`, `Stale` or `Malformed`, and `is_stale(now)` never treats a
malformed `stale_after` as fresh. Non-concept Markdown files (no frontmatter or
no `type`) stay in `Bundle::non_concepts()`, and dot-paths are excluded by
default unless a profile opts them in via `treats_as_asset`. Unknown keys
(including `x-*` extension keys) keep their source order, and every scalar keeps
its source text, so dates and timestamps stay as written.

`Options::default()` follows OKF v0.3 (RFC 3339 date-time and date-only
timestamps, dot-path exclusion, file-directory link base). `Options::v02()`
selects OKF v0.2 behavior, and `Options::update` changes each known difference
between the specification and existing tools: the relative link base, the status
default, nested logs, date-only instants, dot-path exclusion, the v0.1 field
forms, and whether index links count as backlinks.

## Validate

```moonbit
let report = @okf.validate(
  knowledge,
  [@okf.okf_v03_conformance(), @okf.advisory()],
  @okf.FixedClock::at("2026-10-23T00:00:00Z"),
  config=@okf.ValidationConfig(
    overrides=[(@okf.RuleName("link-broken"), Error)],
    disabled=[@okf.RuleName("duplicate-title")],
  ),
)
report.findings()      // sorted by severity, subject, line and rule
report.fails(strict=true)
report.restrict([orders]) // the findings for these documents, and every finding that is not about a document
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

## Edit

Edits in `moonrockz/okf/edit` are pure: they take a text and return the new
text and whether it changed. They keep line endings, comments, key order and
quoting. Plans group edits until a caller applies them to a document set or a
store.

```moonbit
@edit.set_key(text, @okf.FieldKey("status"), "deprecated")
@edit.add_index_entry(index_text, @edit.SectionName("Metric"), @edit.IndexEntryLine("Revenue", "/metrics/revenue.md"))
@edit.add_log_entry(log_text, @okf.LogDate("2026-10-23"), "Added revenue.", label="Creation")
let plan = @edit.plan_add_concept(
  bundle, "/metrics/revenue.md", @okf.ConceptType("Metric"), "Revenue",
  "Net revenue per day", @okf.LogDate("2026-10-23"),
)
plan.render()          // a dry run
```

Raw YAML values are `RawYaml`, built with `RawYaml(text)`, `RawYaml::scalar`
or `RawYaml::list`. The planners raise one `PlanError` with a case for a
refused path, a failed edit and a refused transition.

## Stores, indexes and search

Storage, indexing and search are async traits in `moonrockz/okf/provider`.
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
`@okf.Profile`; every method has a default.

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

### Breaking changes (`moonrockz/okf/openspec` and `moonrockz/okf/packs`)

- **BREAKING (`moonrockz/okf/openspec`):** The legacy line-based OpenSpec spec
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
