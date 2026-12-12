# okf/documents Specification

## Purpose
Read OKF v0.3 bundles (with v0.2 compatibility) into immutable values: bundles, concepts, reserved files, typed frontmatter and derived trust and lifecycle facts, with every unknown key kept.

## Requirements

### Requirement: Bundle loading
WHEN a caller loads a bundle from a set of documents in memory or from a document store, the library SHALL return an immutable bundle that contains every Markdown file under the bundle root, each with its bundle-relative path and its document kind.

#### Scenario: Load a bundle
- **WHEN** a document set holds `index.md`, `log.md`, `tables/customers.md` and `metrics/revenue.md` under one root
- **THEN** the bundle contains four documents with the paths `/index.md`, `/log.md`, `/tables/customers.md` and `/metrics/revenue.md`

#### Scenario: Later changes do not reach the bundle
- **WHEN** a caller loads a bundle and then changes the document set
- **THEN** the loaded bundle and its documents stay unchanged

### Requirement: Document kinds
The library SHALL classify each file named `index.md` as an index, each file named `log.md` as a log, each other Markdown file with written or profile-derived metadata containing a non-empty `type` as a concept, and each other Markdown file without a non-empty `type` as a non-concept Markdown document. It SHALL separate the root index from the sub-indexes.

#### Scenario: Reserved files at any depth
- **WHEN** a bundle holds `/index.md`, `/tables/index.md` and `/tables/log.md`
- **THEN** `/index.md` is the root index, `/tables/index.md` is a sub-index, `/tables/log.md` is a log, and none of them is a concept

#### Scenario: Non-concept Markdown file
- **WHEN** a bundle holds `README.md` with no frontmatter and `notes.md` with frontmatter that has only `title: Notes`
- **THEN** the bundle keeps both files in its documents as non-concept Markdown documents, and neither appears in its concepts

#### Scenario: Non-Markdown files
- **WHEN** a bundle holds `/computations/revenue.py`
- **THEN** the bundle lists it as an asset, and it is not a concept

### Requirement: Concept IDs
The library SHALL give each concept a Concept ID equal to its bundle-relative path without the `.md` extension. A Concept ID SHALL compare equal only to the same path.

#### Scenario: Concept ID from path
- **WHEN** a bundle holds `/tables/customers.md`
- **THEN** the concept has the Concept ID `tables/customers`

### Requirement: Bundle discovery under a root
WHEN a caller discovers bundles under a directory, the library SHALL return each directory whose `index.md` frontmatter contains `okf_version` as one bundle. It SHALL not search inside a bundle that it found, and it SHALL report Markdown files that belong to no bundle as strays.

#### Scenario: Grouped bundles
- **WHEN** `bundles/morphir/ir/index.md` and `bundles/morphir/cli/index.md` each declare `okf_version: "0.2"`
- **THEN** discovery returns two bundles with the group `morphir` and the labels `morphir/ir` and `morphir/cli`

#### Scenario: Stray file
- **WHEN** `bundles/notes.md` is in no bundle
- **THEN** discovery reports `bundles/notes.md` as a stray

### Requirement: Frontmatter parse results
The library SHALL parse the frontmatter of each document and keep the result as data. WHEN the frontmatter is invalid, the library SHALL keep the document, record the error with its line and column, and continue with the other documents.

#### Scenario: Invalid YAML
- **WHEN** `/tables/orders.md` has frontmatter with invalid YAML at line 3
- **THEN** the bundle contains the document with a frontmatter error at line 3, and the other documents load normally

#### Scenario: Duplicate keys
- **WHEN** a frontmatter block contains the key `title` two times
- **THEN** the document has a frontmatter error that names the duplicate key

#### Scenario: No frontmatter block
- **WHEN** a concept file does not start with a frontmatter block
- **THEN** the document has no frontmatter and no frontmatter error

### Requirement: Typed OKF fields
The library SHALL give typed access to the OKF v0.3 fields `type`, `title`, `description`, `resource`, `tags`, `sources`, `usage_window`, `generated`, `verified`, `status`, `superseded_by`, `stale_after`, `runtime`, `parameters`, `computation`, `executor` and `attester`.

#### Scenario: Read sources
- **WHEN** a concept has `sources` with one entry that has `id: ga4-schema` and `resource: https://example.com/schema`
- **THEN** the typed sources contain one source with that id and resource

#### Scenario: Bare verified mapping
- **WHEN** a concept has `verified: {by: "human:jsmith", at: "2026-06-30T14:00:00Z"}`
- **THEN** the typed verified value is a list with one entry

#### Scenario: Superseded concept
- **WHEN** a concept has `status: deprecated` and `superseded_by: /metrics/gross-margin.md`
- **THEN** the typed `superseded_by` accessor returns `/metrics/gross-margin.md`

#### Scenario: Title fallback
- **WHEN** `/metrics/revenue.md` has no `title`
- **THEN** its display title is `revenue`

### Requirement: Unknown keys and scalar text
The library SHALL keep every frontmatter key in source order, including keys that OKF does not define. It SHALL keep the source text of each scalar value, so that timestamps and dates stay as written.

#### Scenario: Extension key
- **WHEN** a concept has the key `owner_team: data-platform`
- **THEN** the frontmatter exposes `owner_team` with the value `data-platform` in its source position

#### Scenario: Timestamp text
- **WHEN** a concept has `stale_after: 2026-09-01T00:00:00Z`
- **THEN** the raw value is the string `2026-09-01T00:00:00Z`

### Requirement: Lenient accessors
The library SHALL give lenient accessors that read a frontmatter value as text, as a list of text, as a Boolean, as an integer or as a list of mappings. It SHALL treat null, an empty string and an empty list as an absent value. WHEN a list accessor reads a non-empty scalar, it SHALL return a list with that one value without splitting at commas.

#### Scenario: Scalar read as a list
- **WHEN** a caller reads `tags: "sales, orders"` as a list
- **THEN** the result is the single-item list `["sales, orders"]`

#### Scenario: Empty string read as a list
- **WHEN** a caller reads `tags: ""` as a list
- **THEN** the result is the empty list `[]`

### Requirement: Trust tier
The library SHALL require both `by` and a valid RFC 3339 `at` timestamp on each `verified` event and SHALL ignore incomplete events. It SHALL derive the trust tier from current `verified` events only (events whose `at` is at or after `generated.at`, or all events when `generated.at` is absent): unverified, machine-confirmed, or human-reviewed for `human:`. It SHALL keep earlier events as history.

#### Scenario: Human verifier
- **WHEN** `generated.at` is `2026-06-20T14:00:00Z` and `verified` has `okf-agent/0.2` and `human:jsmith` at `2026-06-25T09:00:00Z`
- **THEN** the trust tier is human-reviewed

#### Scenario: No verifier
- **WHEN** a concept has no `verified` key
- **THEN** the trust tier is unverified

#### Scenario: Verification older than generation
- **WHEN** `generated.at` is `2026-06-25T09:00:00Z` and the only `verified` event is `human:jsmith` at `2026-06-20T14:00:00Z`
- **THEN** the trust tier is unverified and the event remains available in historical verifications

#### Scenario: Incomplete verified event
- **WHEN** `verified` has `{ by: "human:jsmith" }` without `at`
- **THEN** the library ignores the event and the trust tier is unverified

### Requirement: Lifecycle status and staleness
The library SHALL read `status` as `draft`, `stable`, `deprecated` or an unknown value, and SHALL treat `stable` and `draft` as current and `deprecated` and unknown values as not current. WHEN a caller supplies the current instant, the library SHALL report concept freshness as no expiry, fresh, stale or malformed, and SHALL never treat a malformed `stale_after` value as fresh.

#### Scenario: Stale concept
- **WHEN** a concept has `stale_after: "2026-09-01T00:00:00Z"` and the caller supplies `2026-09-02T00:00:00Z`
- **THEN** the freshness is stale and `is_stale` returns true

#### Scenario: Malformed stale_after is not fresh
- **WHEN** a concept has `stale_after: "next Tuesday"` and the caller supplies `2026-09-02T00:00:00Z`
- **THEN** the freshness is malformed with the raw value and `is_stale` returns true

#### Scenario: Unknown status
- **WHEN** a concept has `status: archived`
- **THEN** the status is unknown with the text `archived` and `is_current` returns false

### Requirement: Specification options
The library SHALL follow OKF v0.3 by default, accepting both RFC 3339 date-time and `YYYY-MM-DD` date-only timestamps, and SHALL expose an option preset for OKF v0.2 and options for each known difference between the specification and existing tools: the relative link base, the status default, nested `log.md` files, date-only timestamps, dot-path exclusion and the v0.1 field forms.

#### Scenario: Default status
- **WHEN** a concept has no `status` and the caller uses the default options
- **THEN** the effective status is `stable`

#### Scenario: Status default turned off
- **WHEN** a concept has no `status` and the options set no status default
- **THEN** the effective status is absent

#### Scenario: Date-only stale_after
- **WHEN** a concept has `stale_after: "2026-09-01"` and the caller uses the default options
- **THEN** the concept is stale from the start of `2026-09-01` in UTC

#### Scenario: Explicit v0.2 preset
- **WHEN** a caller selects the v0.2 options preset
- **THEN** date-only timestamps are rejected as in OKF v0.2

### Requirement: OKF version
The library SHALL read `okf_version` from the root index frontmatter. WHEN a bundle declares a version that the library does not know, the library SHALL load the bundle with best effort and SHALL report the version.

#### Scenario: Unknown version
- **WHEN** the root index has `okf_version: "0.4"`
- **THEN** the bundle loads and reports the OKF version `0.4`

### Requirement: Typed identifiers
The library SHALL represent bundle labels, store directories, concept types and frontmatter keys as types whose constructors check their rules once: a label has one or more non-empty segments without `/`, `:` or a line break; a directory has no empty, `.` or `..` segment; a concept type is not blank; a key is a plain key. A constructor SHALL raise a typed error that names the input and the broken rule.

#### Scenario: Invalid label
- **WHEN** a caller builds a bundle label from `morphir//ir`
- **THEN** the constructor raises an error that names `morphir//ir` and the empty segment

#### Scenario: Label from a directory name
- **WHEN** discovery finds the bundles `my notes/` and `a:b/`
- **THEN** their labels are `my notes` and `a-b`, and each label parses back to the same label

#### Scenario: Concept types compare without case
- **WHEN** a caller compares the concept types `Decision Record` and `decision record`
- **THEN** they are equal

### Requirement: OKF version values
The library SHALL give the OKF version of a bundle as a known version (`0.1`, `0.2` or `0.3`) or as an unknown version with its text, not as raw text.

#### Scenario: Known v0.3 version
- **WHEN** the root index has `okf_version: "0.3"`
- **THEN** the bundle reports the known OKF version `0.3`

#### Scenario: Unknown version
- **WHEN** the root index has `okf_version: "0.4"`
- **THEN** the bundle reports an unknown OKF version with the text `0.4`

### Requirement: No sentinel values
The library SHALL represent an absent value as an absent option or as an enum case, never as an empty string or a zero: a Concept ID is never empty, an unknown status is never empty and never a known status word, and an attribution without an actor has no actor.

#### Scenario: Empty Concept ID
- **WHEN** a caller builds a Concept ID from `/.md`
- **THEN** the constructor raises an empty path error

### Requirement: Immutable public values
Every public value of the library SHALL be immutable after construction: arrays and maps that it gives SHALL be read-only, and no public field SHALL let a caller change a value that other code holds.

#### Scenario: Validation config
- **WHEN** a caller builds a validation config and keeps the list of turned-off rules that it gave
- **THEN** a later change to that list does not change the config

### Requirement: Dot-path exclusion
WHEN a caller loads a bundle or discovers bundles under a directory, the library SHALL exclude files and directories whose names start with a dot, unless a profile explicitly opts a path in as an asset. The library SHALL apply this rule only to the names below the root of the bundle or below the directory of the discovery, and SHALL NOT exclude a file because a name of that root or directory, or of a directory above it, starts with a dot.

#### Scenario: Hidden directory in a bundle
- **WHEN** a bundle tree contains `.git/config` and `.github/notes.md` alongside `tables/orders.md`
- **THEN** the loaded bundle contains only `tables/orders.md`, and neither hidden file is a document, an asset or a stray

#### Scenario: Profile opts in a dot-file
- **WHEN** a bundle tree contains `changes/fix/.openspec.yaml` and a profile treats that path as an asset
- **THEN** the loaded bundle includes `changes/fix/.openspec.yaml` in its assets

#### Scenario: Discovery under a dot directory
- **WHEN** a caller discovers bundles under `home/ana/.t3/worktrees/repo`, and `home/ana/.t3/worktrees/repo/docs/index.md` declares `okf_version`
- **THEN** discovery returns the bundle `docs`

### Requirement: Actor convention
The library SHALL parse an actor as a producer (`<producer>/<version>`), a human (`human:<id>`), a team (`team:<id>`), a process (`process:<id>`), another `<scheme>:<id>` value or an unparsed non-blank text. It SHALL treat only `human:<id>` as human, and it SHALL expose `sources[].author` through the actor parser.

#### Scenario: Team actor in verified
- **WHEN** a concept has a current `verified` event with `by: "team:finance-fpa"`
- **THEN** the actor is a team actor, it is not human, and the trust tier is machine-confirmed

#### Scenario: Custom scheme actor
- **WHEN** a concept has `generated: { by: "service:catalog-sync", at: "2026-06-20T14:00:00Z" }`
- **THEN** the actor is parsed with the scheme `service` and the identifier `catalog-sync`, and it is not human

#### Scenario: Source author actor
- **WHEN** a source entry has `author: "team:ga4-docs"`
- **THEN** the source exposes the author as a team actor

### Requirement: Bundle metadata
The library SHALL give typed access to the OKF v0.3 root `index.md` bundle metadata keys `title`, `description` and `license`, alongside `okf_version` and extension keys.

#### Scenario: Root index metadata
- **WHEN** a bundle root `index.md` has `okf_version: "0.3"`, `title: Acme finance`, `description: Finance metrics.` and `license: CC-BY-4.0`
- **THEN** the bundle exposes that title, description and license

### Requirement: Attested computations
WHEN a concept has the type `Attested Computation`, the library SHALL locate its computation from the `computation` path field when present, or else from the first fenced code block in the body section with the heading `Computation` at any ATX heading level. It SHALL ignore `parameters` entries that lack `name` or `type`, and it SHALL report the concept as attestable only when `runtime`, `attester.resource` and a resolvable computation are all present.

#### Scenario: Inline fenced computation
- **WHEN** an `Attested Computation` concept has `runtime: bigquery`, `attester: { resource: /attesters/sql.py }` and a fenced `sql` block under `## Computation`
- **THEN** the library locates the inline fenced code block and reports the concept as attestable

#### Scenario: Missing attester
- **WHEN** an `Attested Computation` concept has `runtime: bigquery` and an inline computation but no `attester`
- **THEN** the library reports the concept as not attestable

#### Scenario: Indented code block is not inline computation
- **WHEN** an `Attested Computation` concept has no `computation` field and only an indented code block under `# Computation`
- **THEN** the library reports that the computation is missing and that the concept is not attestable

#### Scenario: Parameter without type
- **WHEN** `parameters` has `{ name: year }` without `type`
- **THEN** the library ignores that entry when returning typed parameters

### Requirement: Incremental bundle update
WHEN a caller updates an existing bundle from a new `DocumentSet` with the same root, label, options, and profiles, the library SHALL reuse each unchanged `Document` whose store path and content text match the prior bundle, SHALL parse only added or modified documents, and SHALL return an immutable bundle equal to the result of a full `load_bundle` call on the new `DocumentSet`.

#### Scenario: One modified document in a multi-document bundle
- **WHEN** a bundle has four Markdown documents, a caller modifies one document in a new `DocumentSet`, and updates the bundle incrementally
- **THEN** the library parses only the modified document, reuses the other three `Document` values, and returns a bundle equal to `load_bundle` on the new `DocumentSet`

#### Scenario: Added and removed documents
- **WHEN** a new `DocumentSet` adds one Markdown file, removes one Markdown file, and keeps two unchanged files
- **THEN** the updated bundle omits the removed file, parses the added file, reuses the two unchanged files, and matches `load_bundle` on the new `DocumentSet`
