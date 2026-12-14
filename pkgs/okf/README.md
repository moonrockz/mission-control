# OKF

`moonrockz/okf` reads, queries and edits knowledge bases in the
[Open Knowledge Format](https://github.com/open-knowledge-format/open-knowledge-format)
(OKF v0.3, with v0.2 compatibility): directories of Markdown concepts with YAML
frontmatter. It is built on [`moonrockz/mdc`](../mdc/README.md).

Use `moonrockz/okf` for documents, bundles, queries and graphs. Add
`moonrockz/okf/edit` for text edits and edit plans. Both run in memory on
all four MoonBit targets.

## Migrating an existing application

This is a breaking import change. A format-only reader can keep its imports.
For validation, scoring, profiles or storage, follow the
[knowledge migration guide](../knowledge/README.md). The documents on disk
and the OKF versions are unchanged.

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
| `SearchLimit` | 1 to 1000 |
| `LogDate` | A real calendar date, `YYYY-MM-DD` |
| `RegisterName`, `StateName`, `RecordId`, `IdWidth` | Not blank; an ID width is 1 to 9 |

Each constructor raises a typed error (`ValueError` or `PathError`) that names
the input. Values that are valid by construction have constructors that cannot
fail, such as `StoreDir::root()`, `SearchLimit::default()` and
`LogDate::of_instant(instant)`. Fixed sets are enums: `OkfVersion`, `Facet`,
`ScanField`, `LinkOrigin`, `IndexHeading` and `LogHeading`.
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
default unless the caller selects them with `as_asset`. Unknown keys
(including `x-*` extension keys) keep their source order, and every scalar keeps
its source text, so dates and timestamps stay as written.

`Options::default()` follows OKF v0.3 (RFC 3339 date-time and date-only
timestamps, dot-path exclusion, file-directory link base). `Options::v02()`
selects OKF v0.2 behavior, and `Options::update` changes each known difference
between the specification and existing tools: the relative link base, the status
default, nested logs, date-only instants, dot-path exclusion, the v0.1 field
forms, and whether index links count as backlinks.

## Edit

To format one index entry, call `@okf.index_entry_markdown(title, index,
concept, bundle.options().link_base, description)`. Pass the `BundlePath` of
each file. For example, a link from `/metrics/index.md` to
`/metrics/sales (US).md` uses `sales%20%28US%29.md` with the default link base.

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
