# resource/comments Specification

## Purpose

Defines the three-package `moonrockz/resource` module, append-only comment event logs, RDF-valid actors, monotonic ULIDs, W3C Web Annotation payloads with text range selectors, blank-node-free RDF projection, pure thread folding, quote-based range anchoring, pluggable comment stores, and multi-store merging and write routing.

Example: Ana adds `CommentAdded` on a sentence range of `urn:mc:res:01jf2k00000000000000000001` asking "Is this floor too strict?". Ben adds a reply targeting Ana's comment and appends `ThreadStateSet` with state `"Resolved"`. Folding the log in any line order gives one resolved thread with Ana's range selectors, and `anchor` finds the sentence after a different part of the proposal changes.

## Requirements

### Requirement: Three-package module layout and dependency boundaries
The resource module SHALL expose three packages: `moonrockz/resource/text` (text normalization, fingerprints, ranges, selectors, `select`, `anchor`; core-only imports), `moonrockz/resource` (identifiers, `Actor`, events, bindings, resolution, fold, merge, store selection, RDF projection; imports `text` and `moonrockz/rdf`, not `moonrockz/okf`), and `moonrockz/resource/store` (`CommentStore`, `BindingLog`, in-memory stores; imports root, and `moonbitlang/async` only for tests).

#### Scenario: Consumers import only the package whose dependencies they need
- **WHEN** the web UI uses `anchor` and UTF-16/code-point range conversion and the contracts package defines wire DTOs
- **THEN** the web UI imports only `moonrockz/resource/text`, the contracts package does not depend on `moonrockz/resource`, and `moonrockz/resource/store` imports `moonbitlang/async` only in test imports

### Requirement: Union-encoded comment log lines
The comment log SHALL encode each line as one JSON object with one union constructor key (`CommentAdded` or `ThreadStateSet`) holding `event` (`urn:mc:event:<ulid>`), integer `v` (`1`), UTC RFC 3339 millisecond timestamp `at`, `Actor` `by`, and event fields, and SHALL encode payload-free union cases (`Open` and `Resolved`) as bare JSON strings.

#### Scenario: CommentAdded event line encoding
- **WHEN** the log encodes Ana's comment on `urn:mc:res:01jf2k00000000000000000001` at `2026-12-06T14:03:11.250Z` by `human:ana@example.org`
- **THEN** the JSON line has single outer key `CommentAdded` with `v` equal to `1`, `at` equal to `"2026-12-06T14:03:11.250Z"`, `by` equal to `"human:ana@example.org"`, and no `"kind"` or `"type"` discriminator on the event envelope

#### Scenario: ThreadStateSet event line encoding
- **WHEN** the log encodes Ben resolving thread `urn:mc:comment:01jf2m00000000000000000003` at `2026-12-06T15:10:02.004Z` by `human:ben@example.org`
- **THEN** the JSON line has single outer key `ThreadStateSet`, `thread` equal to `"urn:mc:comment:01jf2m00000000000000000003"`, and `state` equal to `"Resolved"`

### Requirement: RDF-valid Actor type
The resource module SHALL define an `Actor` type requiring both `<scheme>:<id>` form with a non-empty `<id>` and a text accepted as an IRI by `@rdf.Iri`, and SHALL depend on `moonrockz/rdf` without depending on `moonrockz/okf`.

#### Scenario: Actor accepts valid IRI form and rejects empty id or invalid IRI characters
- **WHEN** a caller parses `human:ana@example.org`, `human:`, `human:Ana <ana@example.org>`, and `human:bad^id` as `Actor`
- **THEN** `human:ana@example.org` succeeds and `human:`, `human:Ana <ana@example.org>`, and `human:bad^id` each fail with a typed actor error

### Requirement: ULID identifier bounds and clock validation
The resource module SHALL parse event, comment, and resource identifiers as lower-case 26-character ULID URNs whose first ULID character is `0` to `7` (at most `7zzzzzzzzzzzzzzzzzzzzzzzzz`) and SHALL refuse larger ULID text. The identifier source SHALL take a caller-supplied clock and random source. IF the clock returns a time less than 0 or larger than 48 bits, THEN the identifier source SHALL fail with a typed time-range error.

#### Scenario: Deterministic identifiers from fixed inputs
- **WHEN** a caller generates identifiers twice with the same fixed clock at `2026-12-06T14:03:11.250Z` and the same fixed identifier source
- **THEN** both calls return identical `urn:mc:event:`, `urn:mc:comment:`, and `urn:mc:res:` URNs

#### Scenario: ULID parser refuses values larger than 7zzzzzzzzzzzzzzzzzzzzzzzzz
- **WHEN** a caller parses `urn:mc:event:80000000000000000000000000` or `urn:mc:comment:80000000000000000000000000`
- **THEN** parsing fails with a typed identifier error

#### Scenario: Out-of-range clock time fails with a typed error
- **WHEN** the caller-supplied clock returns `-1` or `281474976710656` (more than 48 bits)
- **THEN** the identifier source fails with a typed time-range error

### Requirement: Monotonic identifier generation across commands and runs
WHEN the clock gives a millisecond equal to or earlier than the last identifier, the next-identifier function SHALL keep the timestamp and SHALL add one to the random part, or SHALL fail with a typed overflow error at the maximum. The server SHALL use one identifier source for all workspaces and SHALL seed it from its memory and the event, comment, and resource identifiers of both workspace logs.

#### Scenario: Same-millisecond commands keep the timestamp and increment the random part
- **WHEN** the next-identifier function generates two event identifiers at `2026-12-06T15:10:02.004Z` for `"Resolved"` and then `"Open"`
- **THEN** the second event identifier has the same timestamp as the first, its random part is the first random part plus one, and it sorts lexicographically after the first

#### Scenario: Clock moving backward keeps the last timestamp and increments the random part
- **WHEN** the last identifier has timestamp `2026-12-06T15:10:02.004Z` and the clock returns `2026-12-06T15:10:01.000Z`
- **THEN** the next-identifier function returns an identifier with timestamp `2026-12-06T15:10:02.004Z` and the random part of the last identifier plus one

#### Scenario: Clock moving backward across runs uses the largest identifier from workspace logs
- **WHEN** a thread receives `"Resolved"`, the server stops, the system clock moves back five seconds, the server starts again, and a command sets the thread to `"Open"`
- **THEN** the server seeds its last identifier from the largest identifier in memory and the workspace logs, the `"Open"` event gets a larger identifier than `"Resolved"`, and the thread becomes `"Open"`

#### Scenario: Shared server identifier source uses event, comment, and resource identifiers of both logs
- **WHEN** `.mission-control/resources.jsonl` holds resource identifier `urn:mc:res:01jf2p00000000000000000005` larger than every event and comment identifier in both logs, a command writes in workspace A, and another command writes in workspace B in the same millisecond
- **THEN** the server seeds its single identifier source from the event, comment, and resource identifiers of both logs so the new identifier in workspace A sorts after `01jf2p00000000000000000005` and the new identifier in workspace B sorts after the one in workspace A

#### Scenario: Maximum random part fails with a typed overflow error
- **WHEN** the last identifier has its 80-bit random part at its largest value (`zzzzzzzzzzzzzzzz`) and the clock returns the same or an earlier millisecond
- **THEN** the next-identifier function fails with a typed overflow error

### Requirement: Order-independent, CRLF-tolerant, deduplicated log reading
WHEN reading a JSONL log, the log reader SHALL accept `LF` or `CRLF` lines in any order and SHALL sort events by `event` identifier. WHEN two lines share an `event` identifier with equal typed events, the reader SHALL keep one event with no problem regardless of white space or key order. IF they differ, THEN the reader SHALL keep the event whose canonical encoding (the JSON line the writer makes) sorts first and SHALL record one problem for that `event` identifier.

#### Scenario: Union-merged branch lines with CRLF deduplicate and sort
- **WHEN** a log with `CRLF` endings contains Ben's `ThreadStateSet` before Ana's `CommentAdded`, followed by a duplicate of Ana's `CommentAdded`
- **THEN** the log reader returns two unique events sorted by `event` URN with Ana's `CommentAdded` before Ben's `ThreadStateSet` and no problems

#### Scenario: Equal typed events with different white space or key order produce no problem
- **WHEN** a log contains two lines with `event` `urn:mc:event:01jf2m00000000000000000001` that decode to equal `CommentAdded` values but differ in white space and JSON key order
- **THEN** the log reader keeps one event and records no problem

#### Scenario: Unequal events sharing an event identifier keep canonical-encoding-first event and record one problem
- **WHEN** a log contains two lines with `event` `urn:mc:event:01jf2m00000000000000000001` whose decoded typed events differ
- **THEN** the log reader keeps the event whose canonical encoding (the JSON line that the writer makes for it) sorts lexicographically first and records one problem for `urn:mc:event:01jf2m00000000000000000001`

### Requirement: Forward-compatible resilient log reading
WHEN a log line has an unknown event key, a version `v` higher than supported, invalid JSON, a domain rule violation, or no trailing line feed on the final line, the log reader SHALL skip that line, SHALL record a problem for it, and SHALL keep all valid events.

#### Scenario: Unknown future event type skipped with problem
- **WHEN** a log contains Ana's `CommentAdded` line and a line `{"CommentPinned":{"event":"urn:mc:event:01jf2q00000000000000000009","v":1,"at":"2026-12-06T16:00:00.000Z","by":"human:ana@example.org"}}`
- **THEN** the log reader keeps Ana's `CommentAdded` event and returns one problem for the unknown event line

#### Scenario: Higher record version skipped with problem
- **WHEN** a log contains a valid `v: 1` line and a `CommentAdded` line with `"v": 2`
- **THEN** the log reader keeps the `v: 1` event and returns a problem for the unsupported version

#### Scenario: Truncated final line without LF skipped with problem
- **WHEN** a log contains Ana's valid line terminated by `LF` followed by `{"ThreadStateSet":{"event":"urn:mc:event:01jf2n` without a trailing `LF`
- **THEN** the log reader returns Ana's `CommentAdded` event and one problem for the incomplete final line

### Requirement: Mapping of v0.9.0 note log lines
WHEN `convert_notes_line` maps a JSON object line with one key `NoteAdded` or `ThreadStateSet`, the resource module SHALL rename `NoteAdded` to `CommentAdded` and `note` to `comment`, and SHALL change the prefix `urn:mc:note:` to `urn:mc:comment:` in `comment.id`, a string `comment.target`, and `thread`, keeping each other field and value. WHEN it maps each other line, the resource module SHALL return the line unchanged.

#### Scenario: Mapping keeps each field and changes only the names
- **WHEN** `convert_notes_line` maps a v0.9.0 `NoteAdded` line whose range target has a `TextQuoteSelector` and an unknown `FragmentSelector`, and whose body text contains `urn:mc:note:01jf2m00000000000000000009`
- **THEN** the mapped JSON equals the old JSON with the key `CommentAdded`, the field `comment`, and `comment.id` `urn:mc:comment:<the same ULID>`, the `FragmentSelector` stays, and the body text does not change

#### Scenario: A line in the new format or a damaged line comes back unchanged
- **WHEN** `convert_notes_line` maps a `CommentAdded` line, a `ThreadStateSet` line whose `thread` starts with `urn:mc:comment:`, and the text `{"NoteAdded":{"event":`
- **THEN** it returns each of the three lines unchanged, and the mapping of a mapped line equals the mapped line

### Requirement: v0.9.0 lines in the comment log
WHEN the log reader reads a line of a comment log, the log reader SHALL decode the line that `convert_notes_line` returns for it.

#### Scenario: Reader accepts a v0.9.0 line in the comment log
- **WHEN** a comment log holds Ana's converted `CommentAdded` line and the same event as a raw v0.9.0 `NoteAdded` line
- **THEN** the log reader keeps one `CommentAdded` event for Ana's comment and records no problem

### Requirement: Append-only log writing
WHEN the log writer appends events to a log file, the log writer SHALL NOT rewrite prior lines in place and SHALL write each event together with its trailing `LF` in one write. WHEN the last byte of a non-empty log file is not `LF`, the log writer SHALL append `LF` first, SHALL NOT refuse the append, and SHALL NOT remove the last line.

#### Scenario: Appending preserves existing log bytes
- **WHEN** the log writer appends Ben's `ThreadStateSet` after Ana's `CommentAdded` line
- **THEN** the prior bytes of Ana's line do not change and the appended line ends with `LF`

#### Scenario: Non-empty log without trailing LF gets LF appended first
- **WHEN** a non-empty log file ends with an incomplete line `{"CommentAdded":{"event":"urn:mc:event:01jf2m` whose last byte is not `LF` and the log writer appends Ben's `ThreadStateSet`
- **THEN** the log writer appends `LF` first without refusing the append or removing the last line, and then writes Ben's `ThreadStateSet` with its trailing `LF`

### Requirement: W3C Web Annotation comment payload
The comment payload SHALL use the W3C Web Annotation vocabulary (a named exception to the union encoding rule) with `type` `"Annotation"`, `id` `urn:mc:comment:<ulid>`, `motivation` `"commenting"` (targeting a `ResourceId` or a range target) or `"replying"` (targeting a `CommentId`), `target`, and `body` (`type` `"TextualBody"`, `format` `"text/markdown"`, `value`), and SHALL NOT store author or timestamp inside `comment`.

#### Scenario: Comment annotation targets a full document
- **WHEN** Ana adds `"Is this floor too strict?"` on `urn:mc:res:01jf2k00000000000000000001`
- **THEN** the `comment` object has `type` `"Annotation"`, `motivation` `"commenting"`, `target` `"urn:mc:res:01jf2k00000000000000000001"`, `body` `{"type":"TextualBody","format":"text/markdown","value":"Is this floor too strict?"}`, and no `creator` or `created` field

#### Scenario: Reply annotation targets a comment
- **WHEN** Ben replies `"Let us lower it to 85."` to `urn:mc:comment:01jf2m00000000000000000003`
- **THEN** the `comment` object has `motivation` `"replying"` and `target` `"urn:mc:comment:01jf2m00000000000000000003"`

### Requirement: Comment body text rules
The resource module SHALL define a typed comment body text requiring at least one character that is not white space and at most 16384 bytes in UTF-8. WHEN the log reader decodes a line whose body breaks either rule, the log reader SHALL skip that line and SHALL record a problem.

#### Scenario: Valid body text up to 16384 UTF-8 bytes accepted
- **WHEN** a caller parses `"Is this floor too strict?"` and a non-whitespace body of 16384 bytes in UTF-8
- **THEN** both values parse as valid comment body text

#### Scenario: Body with only white space or more than 16384 UTF-8 bytes skipped with problem
- **WHEN** a log contains a valid `CommentAdded` line, a `CommentAdded` line with body `"   \t\n "`, and a `CommentAdded` line with a 16385-byte UTF-8 body
- **THEN** the log reader keeps the valid event and skips the two invalid lines with a problem for each

### Requirement: Text range target encoding
The comment writer SHALL encode a range target with `"type":"SpecificResource"`, `source`, and `selector` holding `TextQuoteSelector` before `TextPositionSelector`. The writer SHALL always write both `prefix` and `suffix` (each at most 32 code points), including when empty, with `exact` of 1 to 4096 code points and 0-based Unicode code-point positions converted to and from UTF-16.

#### Scenario: Range annotation writes SpecificResource with TextQuoteSelector before TextPositionSelector
- **WHEN** Ana adds `"Is this floor too strict?"` on code points `412` to `432` (`"SHALL be at least 80"`) of `urn:mc:res:01jf2k00000000000000000001`
- **THEN** `target` equals `{"type":"SpecificResource","source":"urn:mc:res:01jf2k00000000000000000001","selector":[{"type":"TextQuoteSelector","exact":"SHALL be at least 80","prefix":"The score of a proposal ","suffix":" before the gate passes."},{"type":"TextPositionSelector","start":412,"end":432}]}`

#### Scenario: Writer always writes empty prefix and suffix
- **WHEN** the writer encodes a range comment at the start of a document where `prefix` is empty
- **THEN** the written `TextQuoteSelector` JSON includes both `"prefix":""` and `"suffix"`

#### Scenario: Non-BMP characters count as single Unicode code points
- **WHEN** a document text begins with `"🚀 score SHALL be at least 80"` where `"🚀"` is one Unicode code point and two UTF-16 code units, and a caller constructs a range over `"score"`
- **THEN** `TextPositionSelector` has `start` equal to `2` and `end` equal to `7`, and converting back to UTF-16 offsets locates `"score"`

### Requirement: Text range target decoding
WHEN decoding a range target, the comment reader SHALL require `"type":"SpecificResource"` on any object target, SHALL require `TextQuoteSelector` within its code-point limits, SHALL treat an omitted `prefix` or `suffix` as empty text, SHALL accept a missing `TextPositionSelector`, and SHALL ignore unknown selector types.

#### Scenario: Reader treats omitted prefix and suffix as empty text
- **WHEN** the comment reader decodes a `TextQuoteSelector` JSON object that omits `prefix` and `suffix`
- **THEN** decoding succeeds with `prefix` equal to `""` and `suffix` equal to `""`

#### Scenario: Reader rejects object target without SpecificResource type
- **WHEN** the comment reader decodes a `CommentAdded` line whose `target` is a JSON object missing `"type"` or having `"type":"OtherTarget"`
- **THEN** decoding rejects the line as a domain rule violation

#### Scenario: Range reader accepts missing position selector and ignores unknown selectors
- **WHEN** the comment reader decodes a range target whose `selector` array contains a `TextQuoteSelector` and an unknown `FragmentSelector` without a `TextPositionSelector`
- **THEN** decoding succeeds with the `TextQuoteSelector`, no position selector, and the unknown selector ignored

#### Scenario: Range limits reject empty or oversized exact text and oversized affixes
- **WHEN** a caller decodes a `TextQuoteSelector` with empty `exact`, with `exact` of 4097 code points, or with `prefix` of 33 code points
- **THEN** decoding rejects the line as a domain rule violation

### Requirement: Typed read path and blank-node-free RDF projection
The comment reader SHALL decode log lines directly without a JSON-LD parser. WHEN `to_dataset` projects a comment event, the projection SHALL emit no blank nodes, SHALL use fragment IRIs `<comment>#body`, `#target` (with `SpecificResource` type), `#selector-1` (with `prefix` and `suffix` statements even when empty), and `#selector-2`, SHALL add `dcterms:creator` and `dcterms:created`, and SHALL match `@rdf.parse_jsonld_full` with the bundled Web Annotation context.

#### Scenario: RDF projection of a range comment uses named fragment IRIs, SpecificResource type, and envelope metadata
- **WHEN** a caller projects Ana's range `CommentAdded` event (`urn:mc:comment:01jf2m00000000000000000003`) with `to_dataset`
- **THEN** the dataset contains no blank nodes, uses `urn:mc:comment:01jf2m00000000000000000003#body`, `#target`, `#selector-1`, and `#selector-2`, includes `rdf:type oa:SpecificResource` on `#target`, includes `dcterms:creator` `<human:ana@example.org>` and `dcterms:created` `"2026-12-06T14:03:11.250Z"^^xsd:dateTime`, and matches `@rdf.parse_jsonld_full` on the `comment` value with the bundled Web Annotation context after replacing blank nodes with those IRIs

#### Scenario: RDF projection emits statements for empty prefix and suffix
- **WHEN** a caller projects a range `CommentAdded` event at the start of a document where `prefix` is `""`
- **THEN** the projected dataset includes both the `prefix` (`""`) and `suffix` statements on `<comment>#selector-1`, matching the JSON-LD form

#### Scenario: Merging datasets of two comments does not collide body nodes
- **WHEN** a caller projects two different `CommentAdded` events with `to_dataset` and unions their `@rdf.Dataset` values
- **THEN** each comment's body stays attached only to its own `<comment>#body` IRI

### Requirement: Pure deterministic thread folding
WHEN `fold_threads` folds events in any order, the comment fold SHALL first deduplicate `event` identifiers per the log rule, SHALL group each root comment with its replies (including nested replies) in comment-identifier order, SHALL take each thread's range from its root comment, SHALL set state from the largest `ThreadStateSet` event identifier (defaulting to `Open`), and SHALL return problems as a set.

#### Scenario: Permuted and duplicated events with nested replies fold identically
- **WHEN** events containing Ana's root comment on a range, Ben's reply to Ana, Ana's reply to Ben's reply, and Ben's `Resolved` state change are folded in two permutations and with a duplicated event
- **THEN** every fold produces the same `Resolved` thread carrying Ana's range selectors and all three comments in comment-identifier order

#### Scenario: Duplicate event identifiers deduplicate before folding and duplicate problems collapse to one
- **WHEN** `fold_threads` receives the same `CommentAdded` event identifier twice and also receives a damaged event that produces the same problem twice
- **THEN** the fold deduplicates the event identifier before applying comment-identifier rules and returns that problem once in the problem set

### Requirement: Damaged thread log handling
WHEN `fold_threads` encounters a reply with a missing parent or cycle, the comment fold SHALL terminate, SHALL omit that reply, and SHALL record a problem. WHEN a `ThreadStateSet` targets a non-root comment, the comment fold SHALL ignore it with a problem. WHEN two `CommentAdded` events with different `event` identifiers share a comment identifier, the comment fold SHALL keep the smallest `event` identifier and SHALL record a problem for each other.

#### Scenario: Missing parent or reply cycle terminates with problems
- **WHEN** a log contains a reply targeting missing comment `urn:mc:comment:01jf2m00000000000000000099` and two replies that target each other in a cycle
- **THEN** `fold_threads` terminates, omits all three replies from threads, and records a problem for each

#### Scenario: ThreadStateSet targeting a reply records a problem
- **WHEN** a log contains a `ThreadStateSet` whose `thread` is Ben's reply identifier instead of Ana's root comment identifier
- **THEN** the thread state does not change and `fold_threads` records one problem

#### Scenario: Duplicate CommentAdded with different event identifiers keeps smallest event identifier
- **WHEN** a damaged log contains two `CommentAdded` events both defining `urn:mc:comment:01jf2m00000000000000000003` with event identifiers `urn:mc:event:01jf2m00000000000000000001` and `urn:mc:event:01jf2m00000000000000000009`
- **THEN** `fold_threads` uses the comment from `urn:mc:event:01jf2m00000000000000000001` and records one problem for `urn:mc:event:01jf2m00000000000000000009`

### Requirement: Text range selector construction
WHEN `select` builds selectors for a range in `document_text`, the selector builder SHALL accept any range of 1 to 4096 code points within the text and SHALL return a typed error for an empty range, a range larger than 4096 code points, or an out-of-bounds range.

#### Scenario: Selectors round-trip for ranges of 1 to 4096 code points
- **WHEN** a caller calls `select` on a valid range of 1 to 4096 code points and passes the resulting selectors and text to `anchor`
- **THEN** `anchor` returns the exact original range

#### Scenario: select rejects empty, oversized, and out-of-bounds ranges
- **WHEN** a caller calls `select` on an empty range, a 4097-code-point range, or a range outside the text
- **THEN** `select` returns a typed error for each call

### Requirement: Quote-based range anchoring
WHEN `anchor` resolves selectors against `document_text`, the anchor function SHALL find all occurrences of `exact` including overlaps and SHALL return `Orphaned` when none exist. WHEN occurrences exist, the anchor function SHALL pool those with matching `prefix` and `suffix` (or all occurrences when none match both) and SHALL return the item nearest to `TextPositionSelector.start` (first on a tie or missing position), never anchoring by position alone.

#### Scenario: Edits before prefix shift the range and edits after suffix leave the range unchanged
- **WHEN** an insertion or removal occurs fully before `prefix` or fully after `suffix` in Ana's proposal and `prefix + exact + suffix` occurs once in the text after the change
- **THEN** `anchor` returns the range of that occurrence with text equal to `exact`, moved by the size of a change before `prefix` and unchanged after a change after `suffix`

#### Scenario: Position never anchors alone on repeated lines
- **WHEN** a document contains `# Tasks`, six lines `- TODO`, and `## Done`, Ana's comment targets the sixth `- TODO` (with `suffix` starting with `"\n## Done"`), and a new line `- TODO\n` is inserted at the start of the document so the old position still holds `- TODO`
- **THEN** `anchor` returns the seventh `- TODO` line rather than staying at the old position on the sixth line

#### Scenario: Overlapping places of exact are included
- **WHEN** `document_text` is `"baaab"` and the selectors have `exact` `"aa"`, `prefix` `"ba"`, and `suffix` `"b"`
- **THEN** `anchor` inspects both overlapping places (`1..3` and `2..4`) and returns `2..4`

#### Scenario: Identical quote, prefix, and suffix select the place nearest to start
- **WHEN** a document consists of repeated equal lines so two places share the same `exact`, `prefix`, and `suffix`
- **THEN** `anchor` returns the place nearest to `TextPositionSelector.start`, or the first of them on a tie or when no position selector is present

#### Scenario: Fallback to all places of exact uses nearest position or first place
- **WHEN** `"80"` appears at positions 10 and 50, neither occurrence matches both `prefix` and `suffix`, and `TextPositionSelector` has `start` 48
- **THEN** `anchor` uses both places as the pool and returns the occurrence at position 50

#### Scenario: Edited quote becomes orphaned
- **WHEN** `"SHALL be at least 80"` is edited to `"SHALL be at least 85"` so `exact` no longer appears in the document
- **THEN** `anchor` returns `Orphaned`

### Requirement: Pluggable comment store contract and synchronous in-memory store
Each `CommentStore` in `moonrockz/resource/store` SHALL expose a store identifier, a writable flag, an `async` read returning events and problems, and an `async` append, and SHALL satisfy the store laws: an appended event appears in the next read, and appending the same event twice reads as one event. The in-memory `CommentStore` in `moonrockz/resource/store` SHALL also provide synchronous (non-`async`) read and append functions so the store laws run on all four targets including `wasm-gc`.

#### Scenario: In-memory store satisfies store laws synchronously across targets
- **WHEN** a law test appends Ana's `CommentAdded` event twice to an in-memory store using its synchronous functions and then reads the store
- **THEN** the read returns Ana's `CommentAdded` event once with no problems

### Requirement: Store registry and commutative multi-store log merge
WHEN `merge_logs` combines logs from stores with unique identifiers, the merge SHALL be associative, commutative, and idempotent with the empty log as identity, SHALL tag each event with its store identifier, and SHALL keep the smallest store identifier for equal events across stores. IF a store read fails, THEN the merge SHALL record a problem and SHALL keep events from other stores.

#### Scenario: Multi-store merge is order-independent and breaks cross-store ties by smallest store identifier
- **WHEN** store `team` and store `workspace` both contain Ana's `CommentAdded` event `urn:mc:event:01jf2m00000000000000000001`, and `merge_logs` runs in order `[workspace, team]` and `[team, workspace]`
- **THEN** both merges return the same events and tag `urn:mc:event:01jf2m00000000000000000001` with `team` (the lexicographically smaller store identifier)

#### Scenario: One failing store does not hide comments from other stores
- **WHEN** store `workspace` succeeds with Ana's comment and store `extra` fails on read
- **THEN** the merged result contains Ana's comment and one problem naming store `extra`

### Requirement: Cross-store conflicting event resolution
IF two stores hold unequal events with the same `event` identifier, THEN the log merge SHALL keep the event whose canonical encoding (the JSON line that the writer makes for it) sorts lexicographically first, SHALL tag it with the smallest identifier among stores holding that kept event, and SHALL record one problem keyed by that `event` identifier in a set of problems.

#### Scenario: Unequal events across stores keep canonical-encoding-first event and set-keyed problem
- **WHEN** store `alpha` holds event `urn:mc:event:01jf2m00000000000000000001` with a later canonical encoding and stores `beta` and `gamma` both hold a different event with `urn:mc:event:01jf2m00000000000000000001` whose canonical encoding (the JSON line that the writer makes for it) sorts first
- **THEN** `merge_logs` in any store order keeps the canonical-encoding-first event tagged with store `beta` and records one problem keyed by `urn:mc:event:01jf2m00000000000000000001`

### Requirement: Target store selection for writes
WHEN `select_store` chooses a destination store for a new event, the store selector SHALL choose the store of the thread's first comment for a reply or thread state change when that store is writable, and SHALL choose the registry's default store in all other cases.

#### Scenario: Reply routes to the writable store of the first comment
- **WHEN** thread `urn:mc:comment:01jf2m00000000000000000003` has its first comment in writable store `team` and the default store is `workspace`
- **THEN** `select_store` selects `team` for a reply or state change on that thread

#### Scenario: Reply to a read-only store falls back to default store
- **WHEN** thread `urn:mc:comment:01jf2m00000000000000000003` has its first comment in read-only store `archive` and the default store is `workspace`
- **THEN** `select_store` selects `workspace` for a reply or state change on that thread

#### Scenario: New document comment routes to default store
- **WHEN** Ana adds a new comment on `openspec/changes/add-thing/proposal.md`
- **THEN** `select_store` selects the registry's default store `workspace`
