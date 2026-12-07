# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope.

Observed in the code at the time of this design:

- A document has no identifier that survives a move. `@okf.DocKey` is a bundle label and a path. `@intent.IntentId` comes from the workspace, the adapter and the path.
- The server reads an `openspec/` tree in place. OpenSpec files in this repository have no frontmatter. The OpenSpec CLI 2.3.0 accepts frontmatter, but `@okf` drops the derived fields of a file that has a frontmatter block, and the OpenSpec adapter of the server reads the block as content. This slice does not write frontmatter.
- The server moves no documents. The usual move is the archive of an OpenSpec change, which moves the folder `openspec/changes/<name>/` to `openspec/changes/archive/<date>-<name>/`.
- A workspace already keeps data that a person wrote in `.mission-control/`: `workflow.toml` and `dictionary/local.ttl`.
- `Inquiry` and `Machine` in `pkgs/server` read files and run the tools in the allowed list. They write no file. The server writes files in `pkgs/server/operations.mbt`.
- `@rdf` reads JSON-LD 1.1 with the context documents that the caller gives. It downloads nothing.
- The server has no accounts. One person uses one server on one machine (`app/access`).
- No package makes ULIDs. The server has a source of random bytes (`@env.rand` in `pkgs/server/login.mbt`). `@okf.Clock` gives the time to pure code.
- No perspective of the web UI opens an archived OpenSpec change: the OpenSpec adapter skips `openspec/changes/archive/`, and the Knowledge Base shows only the documents of knowledge bundles. The legacy discovery of bundles skips `openspec/` in a workspace, and the two other strategies find a bundle there only when a person declares one or puts an OKF `index.md` there. The lines of a document that the server sends to the UI are not the text of the file: `kb_split_lines` drops the empty line after the last line feed, both line functions remove a `CR` at the end of the file, and a byte order mark stays on the first line. The OpenSpec adapter reads at most 1 MiB of a file.
- Review has three reading modes: Structured, Preview and Source. The Knowledge Base reader has two: Preview and Source. The Source view gives its text and a tokenizer of its own (`CmLineTokenizer` in `apps/web/ui/code_viewer.mbt`) to `@ed_html.numbered_source` of the editor package. The Markdown renderer of the web UI (`apps/web/ui/markdown_view.mbt`) keeps no positions of the source text. The web UI has no code that reads a selection of text.

The worked example in this design: Ana selects a sentence in `openspec/changes/add-thing/proposal.md` and comments on it. Ben replies and resolves the thread. A different part of the proposal is edited. The change is archived. Ana's thread is still on the proposal, and `anchor` finds the sentence in the text of the archived file (TEST-1). Because no perspective opens the archived proposal, the UI shows the thread in the `Notes` surface of Review (UI-1), below the path of the archive, with the quote that the note keeps. The UI runs `anchor` only for a document that is open, so it does not say there if the sentence changed after the archive.

## Goals / Non-Goals

**Goals:**

- A note stays on its document after the document moves, with no change to the note.
- A note on a range of text stays on that text after a different part of the document changes, with no change to the note.
- Two branches that add notes merge with no conflict.
- The formats on disk can get new cases, and a reader of an older version can open a file from a newer version.
- The decisions are in pure code that tests can run without I/O.

**Non-Goals:**

- The proposal lists the scope. This design adds two limits: it makes no index of notes, and it does not keep a copy of the text of a document.

## Decisions

### ID-1. A resource identifier is made one time and never comes from a path

A `ResourceId` is the URN `urn:mc:res:<ulid>`, where `<ulid>` is a ULID in lower case. The server makes the identifier when a document gets its first note. A document without notes has no identifier, so the binding log stays small.

Notes refer only to the `ResourceId`. A move thus changes one binding and no note.

Alternative: an identifier that comes from the path. A move changes the identifier, and the repair must write each note again.

### ID-2. The binding log records where a resource is

`.mission-control/resources.jsonl` holds one event type in this slice:

```json
{"ResourceBound":{"event":"urn:mc:event:01jf2k…","v":1,"at":"2026-12-06T14:03:11.250Z","by":"human:ana@example.org","resource":"urn:mc:res:01jf2k…","location":{"InWorkspace":{"path":"openspec/changes/add-thing/proposal.md"}},"fingerprint":"fnv1a64:9f3c0a17b2d44e01"}}
```

- The first `ResourceBound` of a resource makes the resource. The event with the largest event identifier gives the current binding.
- `location` is a union. This slice has one case, `InWorkspace`, with a path relative to the workspace root. A later change can add a case for a mount.
- `location.path` has the spelling that the file system gives. The server takes each segment from the listing of its folder, and refuses a request whose spelling has no equal entry. `Proposal.md` is thus refused when the file is `proposal.md`, on each system.
- `excluded` is an optional list of paths. Only `attach_resource` writes it: the candidate files that the person did not select. The repair never gives an excluded path of a resource as a candidate for that resource. The excluded paths of a resource come from its binding events in the order of their identifiers: each event adds its `excluded` paths and removes its own `location.path`. A person can thus attach a resource to a path that was excluded before, and the path is then no longer excluded.
- A document that gets a binding is a file of at most 2 MiB. Its text is decoded as UTF-8, and each byte sequence that is not valid becomes the replacement character, as `Machine::read_file` does.
- The text of a document, in this design, is the text of its file without a byte order mark at the start and with each `CRLF` changed to `LF`. One function, `document_text`, gives it. The fingerprint and the ranges of text (NOTE-4) both use it.
- `fingerprint` is `<algorithm>:<hex>`. This slice uses 64-bit FNV-1a of the text of the document, so a checkout with a different line ending gives the same value. The algorithm name lets a later change use a stronger hash. FNV-1a needs no new dependency and builds on four targets. It does not protect against an attacker; a person who can write files in the workspace can already change the logs.

A workspace has one binding log. It is not in the registry of note stores (STORE-2), because a binding is about the workspace tree and not about one store. `moonrockz/resource` has a `BindingLog` trait with a read and an append, and an in-memory implementation for tests. The server has the file implementation.

Alternative: a sidecar file next to each document, or an identifier in frontmatter. Both write into a tree that a different tool owns. The log is necessary in each case for a tree that the server cannot write, so the log comes first.

### ID-3. The repair finds a document again in a fixed order

`resolve_bindings` is a pure function. Its inputs are the bindings, the state of the file at each bound path, the files that the relocators give, and the result of the search for moved files. The state of a file at a path is one of three: present with a fingerprint, too large (more than 2 MiB), or missing. A file is at a path only when the listing of its folder has the same spelling (ID-2). After a change of only the case of a name, such as `Guide.md` to `guide.md`, the file at the old path is thus missing on each system, and the search finds it at the new spelling. Each file that a relocator or the search gives is without the excluded paths of the resource (ID-2), in each step. For each resource with the last location `L` and the last fingerprint `F`:

#### Binding resolution

```mermaid
flowchart TD
  A[Resource with location L and fingerprint F] --> B{File at L?}
  B -- too large --> Large[Bound at L, with a problem]
  B -- present --> C{Fingerprint F?}
  C -- yes --> Bound[Bound at L]
  C -- no --> D{A relocator gives a file that exists, is at most 2 MiB and is not excluded?}
  D -- no --> Edited[Bound at L, new fingerprint pending]
  D -- yes --> Amb[Detached, with L and those files as candidates]
  B -- missing --> E{Exactly one candidate file?}
  E -- yes --> Moved[Bound at that file, repair pending]
  E -- no --> Det[Detached, with the candidates]
```

The candidate files of a resource whose file at `L` is missing are the files with the fingerprint `F` that the search finds, and the files that the relocators give, without the excluded paths of the resource (ID-2). One file that both give is one candidate.

The order has these reasons:

- A file at the old path is the same document, also after an edit. A copy of the document at a different path does not take the notes. Example: a person copies a proposal with notes to start a new change, and then edits the first proposal. The notes stay on the first proposal.
- A file at the old path with different content can also be a new file, when the format moved the old one. A relocator knows such a move. When a relocator finds the old document, the function does not select one. It gives the files, and the person selects. Example: `add-thing` is archived and a new change gets the name `add-thing`.
- A missing file with exactly one candidate is a document that moved. More than one candidate, or none, gives a detached resource and never a guess.
- A `Relocator` is an open trait: for a path and the time of its last binding, it gives the paths where the format moves such a file at or after that time. This slice has one, for the archive of an OpenSpec change. It makes the worked example pass after the proposal was edited, when the fingerprint in the log is old.

The OpenSpec relocator has these rules, observed with the OpenSpec CLI 2.3.0:

- The CLI moves `openspec/changes/<name>/` to `openspec/changes/archive/<date>-<name>/`, where `<date>` is the day in the local time of the machine. A change whose name already starts with a date and a hyphen (`YYYY-MM-DD-`, the pattern `^\d{4}-\d{2}-\d{2}-` of the CLI) keeps its name in the archive: `openspec/changes/archive/<name>/`. The date of such a name is a part of the name and not the day of the archive, so the relocator gives that folder with no check of the date. A change with the name `2025-11-01`, with no hyphen after the date, gets a date like each other change.
- For each other change, the relocator ignores an archive folder whose date is more than one day before the day, in UTC, of the last binding. The local day can be one day before the UTC day, so a limit without the one day loses a real archive. A change that was archived a year ago, with the same name as a new change, is not a candidate.
- Cost: a new change that takes the name of a change that was archived on the same day or the day before becomes detached at its first edit. The person selects the file one time, and `excluded` keeps the archive away from it after that.

#### Search for moved files

The server runs the search only when the file at `L` of some resource is missing.

- The search reads the files in the workspace tree that have the extension of `L`. Extensions compare in ASCII lower case, so a change from `Guide.MD` to `Guide.md` is a move. It skips the folders that the discovery of knowledge bundles skips, and each folder whose name starts with `.`.
- It does not follow a link. An entry of a folder that is a link is not in the search, so a loop of links cannot occur and one file is not found two times.
- It has limits: 32 levels of folders, 8192 folders, 4096 files, and 2 MiB for each file. A file over the limit is not a candidate.
- When a limit stops the search, the result is not complete. A resource that needs the search is then detached, and the reply has a problem. A search that is not complete never gives the one candidate of a move. The candidates of the resource are the files that the search found before it stopped and the files that the relocators give.
- A file larger than 2 MiB that a relocator gives is not a candidate, as in the search, because no command can bind it.
- A file at `L` that is now larger than 2 MiB has no fingerprint. The resource stays bound at `L`, the function does not ask the relocators, the fingerprint in the log stays, and the reply has a problem.

More than one resource can have the same file. This occurs when two branches each add the first note to one document and then merge. The notes of the document are the notes of all its resources. A new note uses the resource with the smallest identifier.

Alternative: only the fingerprint. A document that was edited after its last binding and then moved has no match, and that is the usual life of a proposal. Alternative: the fingerprint before the path. A copy of a document then takes the notes when the first document is edited, and no command gives them back.

### ID-4. A read does not write

`list_workspace_notes` computes the bindings in memory and writes nothing. A user who only opens a workspace does not get a changed working tree.

Each command that writes also appends a `ResourceBound` for each resource of the workspace whose resolved location or fingerprint is different from the log. Thus the log gets the repairs and the new fingerprints together with the next note.

Cost: a document that moves two times with an edit between the moves, with no note written between them, can become detached. The person attaches it again (SRV-1).

### LOG-1. A log line is one event in the union encoding

Each line is one JSON object with one key, the name of the event constructor, as the union encoding rule in `CODING_STANDARDS.md` requires. The common fields are in the value:

| Field | Type | Meaning |
| --- | --- | --- |
| `event` | `urn:mc:event:<ulid>` | Identifies the event. The merge removes events with the same identifier. |
| `v` | integer | The version of this record. This slice writes `1`. |
| `at` | RFC 3339 time in UTC with milliseconds | When the event occurred. |
| `by` | OKF actor, such as `human:ana@example.org` | Who caused the event. |

An actor has the text form `<scheme>:<id>` that OKF uses. `moonrockz/resource` has its own `Actor` type, with one more rule: the text is an IRI that `@rdf.Iri` accepts. OKF accepts characters such as `<`, `^` and `\` in the `<id>`, and `@rdf.Iri` refuses them, so the projection (NOTE-2) needs the stricter type. The module depends on `moonrockz/rdf` and not on `moonrockz/okf`.

`.mission-control/notes.jsonl` has two event types in this slice:

```json
{"NoteAdded":{"event":"urn:mc:event:01jf2m…","v":1,"at":"2026-12-06T14:03:11.250Z","by":"human:ana@example.org","note":{"type":"Annotation","id":"urn:mc:note:01jf2m…","motivation":"commenting","target":"urn:mc:res:01jf2k…","body":{"type":"TextualBody","format":"text/markdown","value":"Is this floor too strict?"}}}}
{"ThreadStateSet":{"event":"urn:mc:event:01jf2n…","v":1,"at":"2026-12-06T15:10:02.004Z","by":"human:ben@example.org","thread":"urn:mc:note:01jf2m…","state":"Resolved"}}
```

`state` is a union without payloads: `"Resolved"` or `"Open"`.

Alternative: an object with a `type` field. The payload is a W3C annotation that has its own `type` fields, and the repository rule is the wrapper form.

### LOG-2. Identifiers are ULIDs, and the time and the random bits come from the caller

Event, note and resource identifiers are ULIDs in lower case in a URN. A valid ULID has 26 characters, and its first character is `0` to `7`, because its time has 48 bits and the largest ULID is `7zzzzzzzzzzzzzzzzzzzzzzzzz`. The parser refuses a larger text. The identifier source gives a typed error for a time from the clock that is less than 0 or more than 48 bits. A ULID sorts by its time, so the order of a log comes from the identifiers and a log file needs no line numbers.

The pure code gets an identifier source and a clock as parameters, in the same way as `@okf.Clock` gives the time to `@okf`. `moonrockz/resource` defines its own types for both. The server gives the real ones. Tests give fixed ones.

The identifier source of the server gives identifiers that always increase. The ULID specification describes this for one millisecond: the next identifier has the same time and the random part plus one, and the source fails when the random part is at its largest value. This design does the same, and it also does so when the clock gives an earlier millisecond than the last identifier, which the specification does not cover. The failure is a typed error, and the command that needed the identifier is refused. The law: the next identifier is larger than the last one, or the result is the error.

The last identifier is not only in the memory of the server. Before a command makes identifiers, the server takes as the last identifier the largest one of its memory and of the logs of the workspace, which the command reads in each case. The identifiers of the logs are the event, note and resource identifiers of the two logs. The server has one identifier source for all its workspaces. A clock that goes back between two runs of the server thus cannot give an event a smaller identifier than an event in the log. Example: `Resolved`, a stop of the server, a clock that goes back five seconds, a start, and `Open`. Without this rule the thread stays resolved. Two commands in the same millisecond, such as `Resolved` and then `Open`, thus keep their order. The pure function that makes the next identifier gets the last one as a parameter. The random bits come from the source of random bytes of the server.

Clocks on two machines can disagree. A reply names its parent note, so the shape of a thread does not depend on a clock. Only the order of replies in one thread can be wrong by the difference of the clocks.

### LOG-3. One log file for each store, with a union merge rule

`.mission-control/.gitattributes` has the line `*.jsonl text eol=lf merge=union`. The server adds the line when the file does not have it, and keeps each other line of the file. Git then keeps the lines of both sides when two branches append to the same log.

Observed with git 2.56.0 on Windows: two branches that each append to `notes.jsonl` merge and rebase with no conflict when `merge=union` is present, and they conflict when it is absent. With `core.autocrlf=true` and no `eol=lf`, the checkout gives the log `CRLF` line endings. The test with the real `git` command (TEST-1) must show that the full line keeps `LF` and still merges.

The reader does not depend on the order of the lines, and it accepts `CRLF`. It removes events with the same identifier and sorts by identifier. Two lines with the same event identifier are equal when their typed events are equal, so white space and the order of keys make no difference. Two events with the same identifier that are not equal are a damaged log: the reader keeps the event whose canonical encoding sorts first, and the reply has one problem for that event identifier. The canonical encoding of an event is the line that the writer makes for it.

Alternative: one file for each writer. A person with many worktrees is many writers, so the files multiply. Alternative: one file for each note. The owner of the repository judged that too heavy.

### LOG-4. The reader accepts what it does not know

- A line with an unknown event name is skipped, and the reply has a problem for it. A file from a newer version thus opens in an older version.
- A line that is not valid JSON, or that breaks a rule of a type, is skipped with a problem. The other lines stay.
- A record with `v` larger than the reader knows is skipped with a problem.
- One UTF-8 byte order mark at the start of the file is not part of the first line. An editor can add it when it saves the log.
- The file is never written again in place. A later version changes an old record when it reads the record.
- The writer makes sure the file ends with a line feed before it appends: when the last byte of a file that is not empty is not a line feed, the writer appends a line feed first. It does not refuse the append and does not remove the last line. It writes each event with its line feed in one write. A last line without a line feed is a write that did not complete; the reader skips it with a problem.

### NOTE-1. A note is a W3C Web Annotation

The `note` value uses the Web Annotation vocabulary: `type`, `id`, `motivation`, `target` and a `TextualBody` with `format` `text/markdown`. This format requires `type`, so it is an exception to the union encoding rule, and the doc comment of the codec names it.

- A note about a full document has the motivation `commenting` and the `ResourceId` as its target.
- A note about a range of text has the motivation `commenting` and a target with a `source` and two selectors (below).
- A reply has the motivation `replying` and the identifier of a note as its target. Its thread is the thread of that note.
- The note does not hold its author or its time. The envelope has them, and a second copy can disagree with the first.
- The text of a body is a type of `moonrockz/resource` with two rules: it has a character that is not white space, and it has at most 16384 bytes in UTF-8 (16 KiB). The reader uses the same type, so a line with a body that breaks a rule is skipped with a problem (LOG-4).

The target of a note about a range of text:

```json
"target":{"type":"SpecificResource","source":"urn:mc:res:01jf2k…","selector":[{"type":"TextQuoteSelector","exact":"SHALL be at least 80","prefix":"The score of a proposal ","suffix":" before the gate passes."},{"type":"TextPositionSelector","start":412,"end":432}]}
```

- The selectors are about the text of the document (ID-2), which is the source text of the file and not the text that a renderer shows. A command line tool or an agent can thus make and read the same range.
- `exact` is the selected text. It is not empty and has at most 4096 code points. `prefix` and `suffix` are the text immediately before and after it, each at most 32 code points, and shorter at the start or the end of the document. The writer always writes the two, also when one is empty. The reader accepts a selector without one of them as a selector with the empty text. The projection (NOTE-2) has a statement for each, also for the empty text, as the JSON-LD form has.
- `start` and `end` count Unicode code points from 0. The character at `start` is in the range, and the character at `end` is not. The Web Annotation model requires code points (sections 4.2.4 and 4.2.5). A MoonBit `String` and `@mdc.SourceRange` count UTF-16 code units, so the type of a range in `moonrockz/resource` does the change between the two, and a law covers text with characters outside the Basic Multilingual Plane.
- The model lets a target have more than one selector for the same range, and a reader must select one when they disagree (section 4.2). The writer always writes the `type` `SpecificResource`, which the model recommends for such a target, and the two selectors in this order. The reader requires the `type` `SpecificResource` on a target that is an object, so that each valid note has the same statements in the projection (NOTE-2). The reader requires the `TextQuoteSelector`, accepts a target without a `TextPositionSelector`, and ignores a selector of a type that it does not know.

Alternative: only positions. Each edit before the range moves the note to wrong text, with no sign. Alternative: a line number. It has the same fault and cannot select a part of a line.

### NOTE-2. The typed value is the read path, and RDF is a projection

The server decodes each line into a typed event and refuses a value that breaks a rule. `to_dataset` projects a note into an `@rdf.Dataset`. From the envelope it adds two statements about the note, with the terms that the Web Annotation vocabulary uses:

| Envelope field | Predicate | Object |
| --- | --- | --- |
| `by` | `dcterms:creator` | The actor as an IRI, such as `<human:ana@example.org>` |
| `at` | `dcterms:created` | A literal with the datatype `xsd:dateTime` |

The JSON-LD form of a note has nodes without an identifier: the body, the target of a range, and each selector. `@rdf.parse_jsonld_full` gives each a blank node label such as `b0`, and `@rdf.Dataset` compares labels as text, so the datasets of two notes that both use `b0` join their bodies in a merge. The projection thus uses no blank node. It names each such node with an IRI that comes from the note: `<note>#body`, `<note>#target`, `<note>#selector-1` and `<note>#selector-2`.

Law: for each valid note, the statements that `@rdf.parse_jsonld_full` gives for the `note` value, with each blank node changed to the IRI of its node, are the statements of the projection without the two in the table. The call gets the Web Annotation context that the module ships, as the expand context, because the `note` value has no `@context` of its own. The read path never runs the JSON-LD parser.

Law: the projection of each valid event has the actor as an IRI. The `Actor` type (LOG-1) makes this true by construction.

### NOTE-3. Threads are a pure fold of the events

`fold_threads` takes events in any order and gives the threads:

- A thread is a note about a resource and its replies, in the order of their identifiers.
- The state of a thread is the `ThreadStateSet` with the largest event identifier, or `Open`.
- A reply can have a reply as its target. The fold follows the targets to the first note of the thread.
- A reply whose chain of targets does not end at a note about a resource is not in a thread. This includes a parent that is not in the events, and a cycle in a log that is damaged. The result has a problem for each such reply. The fold stops in each case.
- A `ThreadStateSet` whose `thread` is not the first note of a thread has no effect. The result has a problem for it.
- The fold first removes events with the same event identifier (LOG-3). After that, two `NoteAdded` events with different event identifiers and the same note identifier are a damaged log. The event with the smallest event identifier gives the note, and the result has a problem for each other one.
- The problems of a result are a set. The same problem two times is one problem.
- The range of a thread is the range of its first note. A reply has no range of its own.

Laws: the fold of a log is the same for each order of its lines, and the same when a line is present two times.

### NOTE-4. A range finds its text again by the quote

`anchor` is a pure function. It takes the text of a document and the selectors of a note, and it gives the range of the text at this time, or `Orphaned`.

#### Anchor a range

```mermaid
flowchart TD
  A[Text and selectors] --> B{Places of exact in the text?}
  B -- none --> Orph[Orphaned]
  B -- one or more --> C{Places with the prefix before and the suffix after?}
  C -- one or more --> P1[The pool is those places]
  C -- none --> P2[The pool is all the places of exact]
  P1 --> N[Anchored at the place of the pool nearest to the position]
  P2 --> N
```

- The places of `exact` include places that overlap. In `baaab`, the quote `aa` has two places.
- A place has the prefix before it when the text immediately before the place ends with `prefix`, and the suffix after it when the text immediately after the place starts with `suffix`. An empty `prefix` or `suffix` is always there.
- The nearest place is the one whose start is nearest to `start` of the position. When two are equally near, or when the target has no position, it is the first of them in the text.
- The position never anchors alone. A check of only the text at the position gives a wrong place when a line is present many times and a line is added before them. Example: a heading `# Tasks`, six lines `- TODO` and a heading `## Done`, with a note on the sixth line, and then a new line `- TODO` at the start of the document. The suffix of the note has the start of `## Done`, so only the last line has the prefix and the suffix, and the note stays on it.
- Limit: when two places have the same quote, the same prefix and the same suffix, nothing in the note tells them apart. The nearest place can then be the wrong one after an edit. Example: a document that has only equal lines.
- The quote decides. The position only selects between places that are equal in their text.
- The model says that a quote that matches more than one place selects all of them. This design selects one, because a thread is about one place.
- A change inside the selected text makes the note orphaned. This slice has no search for similar text. An orphaned note stays on its document: the UI shows it with its quote and says that the text changed.
- A log line is never written again, so the selectors of a note keep the text of the day of the note. A later change can add an event that gives a thread a new range.
- The UI runs `anchor` for the document that is open. The server does not read each document with notes for a list.

Laws:

- For each text and each range in it of 1 to 4096 code points, `anchor` of the selectors that `select` makes for the range gives the same range. For a range that is empty or larger, `select` gives an error.
- For an insertion or a removal that is fully before the prefix or fully after the suffix: when the prefix, the quote and the suffix together are one time in the text after the change, the result is the range of that place. It has the same text. After a change before the prefix, the range is moved by the size of the change. After a change after the suffix, the range is the same.
- When the quote is not in the text, the result is `Orphaned`.

### STORE-1. A store appends and reads, and knows no other store

```moonbit
pub(open) trait NoteStore {
  fn id(Self) -> StoreId
  fn writable(Self) -> Bool
  async fn read(Self) -> StoreRead raise StoreError
  async fn append(Self, ReadOnlyArray[NoteEvent]) -> Unit raise StoreError
}
```

`moonrockz/resource` has the trait and an in-memory store, which is the reference for the laws. The server has the file store, because it does I/O. One suite of laws runs against each store: an event that was appended is in the next read, and an append of the same event two times reads as one.

The module has three packages, so that a user of one part does not get the dependencies of the others:

| Package | Holds | Imports |
| --- | --- | --- |
| `moonrockz/resource/text` | `document_text`, the fingerprint, ranges, selectors, `select`, `anchor` | Nothing outside the core library |
| `moonrockz/resource` | Identifiers, `Actor`, events, bindings, `resolve_bindings`, `fold_threads`, `merge_logs`, `select_store`, `to_dataset` | `text`, `moonrockz/rdf` |
| `moonrockz/resource/store` | `NoteStore`, `BindingLog`, the in-memory implementations | The root package. `moonbitlang/async` only for its tests |

The web UI imports only `moonrockz/resource/text`, for `anchor` and the change between UTF-16 positions and code points. The contracts keep their own wire types and do not depend on this module.

The trait has `async` functions, as the traits of `pkgs/okf/provider` have. `async fn` is a part of the language, so the `store` package imports `moonbitlang/async` only for its `async` tests, as `pkgs/okf/memory` does. An import that the package does not use fails `moon check --deny-warn`. An `async` test does not run on the `wasm-gc` target (observed in `pkgs/okf/memory`: 6 tests on three targets, 1 on `wasm-gc`). The in-memory store thus also has functions that are not `async`, as `pkgs/okf/memory` has, and the laws use them so that they run on four targets.

### STORE-2. A registry, a pure merge and a pure selection of the store

A workspace has a registry of stores with unique identifiers, as `SourceAdapters` and `MountProviders` have. This slice registers one store, `workspace`.

- `merge_logs` joins the events of all stores. It is associative and commutative, a log merged with itself is that log, and the empty log changes nothing.
- Each event that comes from the merge keeps the identifier of its store. An event that is in more than one store keeps the smallest store identifier, so the result does not depend on the order of the stores. Two stores that have the same event identifier with events that are not equal get the rule of LOG-3: the event whose canonical encoding sorts first stays, with the smallest identifier of the stores that have that event, and the result has one problem for that event identifier. The problems are a set with the event identifier as the key, not the two events or the two stores, so the laws hold for the problems also.
- `select_store` gives the store for a new event: for a reply or a state change, the store of the first note of the thread when that store is writable; in each other case, the default store of the registry.
- A store that fails adds a problem. The notes of the other stores stay.

The pure functions handle more than one store from the start, and the laws test that with in-memory stores. A second store is then a registration, not a new design.

Alternative: a store that is made of stores. It hides which store has a note, and the selection rule and the report of a failure both need that fact.

### SRV-1. Five commands, and each write gives the new state

| Command | Request | Effect |
| --- | --- | --- |
| `list_workspace_notes` | workspace | Reads the logs and resolves the bindings. Writes nothing. |
| `read_document_text` | workspace, path | Gives the text of the document (ID-2) and its fingerprint. Writes nothing. |
| `add_note` | workspace, target, Markdown text | Appends a `NoteAdded`. The target is a union of three cases (below). A first note on a document also appends its first `ResourceBound`. |
| `set_thread_state` | workspace, thread, state | Appends a `ThreadStateSet`. |
| `attach_resource` | workspace, resource, path | Appends a `ResourceBound` for a detached resource, with the other candidate files as `excluded`. |

The target of `add_note`:

```json
{"Document":{"path":"openspec/changes/add-thing/proposal.md"}}
{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}
{"Reply":{"note":"urn:mc:note:01jf2m…"}}
```

For a `Range`, the server reads the file and makes the selectors from the text of the document. The request gives `exact` only as a check: when the text at `start` to `end` is not equal to `exact`, the document changed after the UI read it, and the server refuses the command. The UI never gives a `prefix` or a `suffix`.

The reply of `read_document_text` is a `DocumentText`: `{"text":"…","fingerprint":"fnv1a64:9f3c0a17b2d44e01"}`.

`read_document_text` exists because the UI must have the same text as the server for a range. The lines that the server sends for a document today are not that text (Context), and they come from two functions that have other users. The command gives the result of `document_text`, the one function that the server also uses for `add_note`, so the two sides cannot disagree. Alternative: a change to the two line functions so that the lines join to the text. Each later change to one of them can then break the ranges, with no failing test near the change.

Each other command gives a `WorkspaceNotes`: the documents that have notes, with their threads; the detached resources, with their last path when the log has one, the candidate files and their threads; and the problems. A thread on a range has its selectors. A resource without a thread is not in the reply. The new wire unions use the union encoding rule.

The notes of a workspace are in two files, and one write cannot change both. The server appends to `resources.jsonl` first and to `notes.jsonl` second. A stop between the two leaves a binding without a note, which the reply does not show. The opposite state, a thread whose resource has no binding, can come from a damaged or a partly committed log. Such a thread is in the reply as a detached resource without a last path, with a problem, and `attach_resource` accepts it. No thread is absent from the reply because of its binding.

#### Add a note

```mermaid
sequenceDiagram
  participant UI
  participant Server
  participant Core as moonrockz/resource
  participant Files as .mission-control
  UI->>Server: add_note(workspace, Document path, text)
  Server->>Files: read notes.jsonl and resources.jsonl
  Server->>Core: resolve_bindings, then plan the events
  Core-->>Server: ResourceBound (first note or repair), NoteAdded
  Server->>Files: append to resources.jsonl, then to notes.jsonl
  Server->>Core: merge_logs, fold_threads
  Server-->>UI: WorkspaceNotes
```

The server refuses a command with a message, and writes nothing, in these cases:

| Command | Refused when |
| --- | --- |
| `add_note` | The path is not a file in the workspace tree, or its spelling is not that of the file system (ID-2). The text breaks a rule of the body (NOTE-1): it has only white space, or it is larger than 16 KiB. The reply names a note that is not in a thread. For a range: the file is larger than 2 MiB, the range is empty, outside the text or larger than 4096 code points, or the text at the range is not equal to `exact`. |
| `read_document_text` | The path is not a file in the workspace tree, or its spelling is not that of the file system (ID-2). The file is larger than 2 MiB. |
| `set_thread_state` | The identifier is not the first note of a thread. |
| `attach_resource` | The logs do not have the resource. The resource is not detached. The path is not a file in the workspace tree, or its spelling is not that of the file system (ID-2). The file is larger than 2 MiB. |

`add_note` with a `Document` target also refuses a file larger than 2 MiB, because each document with a binding has a fingerprint.

### SRV-2. The author comes from the Git identity

The server has no accounts. The actor of an event is `human:<email>`, from `git config user.email` in the workspace, without the white space around the value. When the workspace is not a Git repository, the value is absent, or `human:<email>` is not a valid `Actor` (LOG-1), the actor is `human:local`. Git accepts each text as `user.email`, such as `Ana <ana@example.org>`, so a value that is not valid does not stop a note.

The notes go into the repository with commits that already carry this address, so the log shows no new personal data in a Git workspace.

Alternative: a new setting for the name of the user. It adds a step before the first note, and the value can disagree with the commits.

### SRV-3. The logs stay in the workspace and have limits

- The server resolves the real path of `.mission-control/`, of each log, of `.mission-control/.gitattributes`, and of each document that a command names, and refuses a path that leaves the workspace root. The model is the write of `dictionary/local.ttl` (`pkgs/server/operations.mbt`), which checks the folder and the file. The write of `workflow.toml` checks only the folder and is not the model.
- A document that a command names can be a link, or be below a folder that is a link, when its real path is in the workspace root. The binding has the path that the command names, with the spelling of the listing, and not the path of the target. The server only reads a document, so a link to a file in the workspace does no harm.
- The server reads the kind of each of these paths without a link, before it reads, makes or appends: `.mission-control/` must be a folder or missing, and each log and `.mission-control/.gitattributes` must be a regular file or missing. Each other kind is refused: a symbolic link to a file that exists or does not exist, a junction on Windows, a pipe, a socket, and a folder where a file must be. Observed on Windows with `moonbitlang/async` 0.22.10: `@fs.kind` with `follow_symlink=false` gives `SymLink` for each of the links and junctions. The code for Linux and macOS was read and not run.
- Not protected: a hard link from a log to a file outside the workspace. It has the kind of a regular file, its real path is in the workspace, and the file API gives no count of links. Git cannot commit a hard link, so a clone cannot bring one. A person or a tool with write access to the machine must make it, and that is outside the protection of this boundary.
- Not protected: a change of a path between the check of its kind and the open. `@fs.open` of `moonbitlang/async` 0.22.10 has no option that refuses a link at the open, so a process that replaces `.mission-control/` or a log with a link during a command can move the read or the append outside the workspace. Like the hard link, this needs a process that runs on the machine with the rights of the user; Git cannot bring it. When the file API can open without following a link, the server opens each path that way.
- The check of the kind is necessary, because a check of the real path is not sufficient for a file that the server appends to: a link to a file that does not exist has no real path, the check gives "missing", and the append then makes the file at the end of the link, outside the workspace. The write of `local.ttl` does not have this fault, because it moves a new file over the name. A log is never written by a move (LOG-4), so it needs the check of the kind.
- The read limit of a log is 16 MiB, the same as the limit of a dictionary file. A log larger than the read limit is not read. The reply has a problem, and the commands that write are refused, so a write cannot hide the notes that were not read. Before a write, the server adds the bytes of the new lines to the size of each log, and refuses the write when a log would become larger than the read limit, so a write that the server accepts never makes a log that it cannot read.
- The server appends to the logs of one workspace one command at a time.
- Assumption: one server process writes the logs of a workspace at a time. Two servers on one machine, such as a `stable` and a `nightly` build, can append to the same log at the same time, and the two lines can mix. The reader then skips the damaged line with a problem, and that note is lost. This slice has no lock file.

### UI-1. A Notes section for the document, and a Notes surface in Review

The Knowledge Base reader and Review each show the notes of the document that is open. In this slice the notes are a `Notes` section at the end of the inspector panel that each of the two already has (`Links` in the Knowledge Base reader, `Metadata` in Review). Review makes two `Metadata` panels in `apps/web/review/live.mbt`, one for a change and one for the main specifications, and the two get the section. One view function makes the section for all three.

The dock gives a panel to a role (`NavigationRole`, `InspectorRole`, `ProjectRole`), a perspective gives one panel for each role, and the tabs of a shared slot are for roles (`apps/web/chrome/secondary_sidebar.mbt`). A second panel for the inspector role is thus not possible without a change to the dock.

Alternative: a fourth role, `NotesRole`, with its own tab and its own slot setting. It lets a user put the notes in the secondary sidebar, next to the links. It needs a new key in `[ui.panels]` of the UI configuration (`PanelDockConfig` in the contracts, the server, the settings page and the configuration editor). That is a change to a format on disk, and it is not necessary to try notes. It can be a later change that moves the same section into its own panel.

The section shows the threads of the document with their state, a field for a new note, a reply field for each thread, and a control to resolve a thread or to open it again. A thread on a range shows its quote.

- For a document from a mount outside the workspace tree, the section says that notes are not available for the document.
- The section has a link to the `Notes` surface of Review, with the number of threads of the workspace.
- When the workspace has detached resources, the section shows their number and a control to attach one of them to the document that is open. A resource with no candidate file can thus get a document.
- The section shows the problems of the reply. It does not hide a log that the server did not read.

Review gets a `Notes` surface for the notes of the workspace. It needs no open document. Review already changes between surfaces, such as its landing page and a change, with one message (`ReviewSurfaceChosen`).

- The landing page of Review has an entry for the surface, with the number of threads, of open threads and of detached resources.
- The entry and the surface need only the notes of the workspace. They are there also when the workspace has no OpenSpec change and no specification, and when the load of the changes fails. The landing page of today shows only a message in those cases (`apps/web/review/landing.mbt`), and that must change. The worked example needs it: after the archive of the only change, the workspace has no change.
- The surface shows each document of the workspace that has notes, with its path and its threads, and each detached resource, with its last path, its candidate files and its threads. A detached resource without a last path shows the words that its path is not known.
- The person reads the threads there, and can reply to a thread and resolve or open it, because those commands need only the identifier of a note. A new thread needs an open document.
- The path of a document that Review can open is a link that opens it in Review. The path of a document that only the Knowledge Base reader can open is a link that opens it there. That link needs a message that changes the perspective and selects the document, because the message of today for a document of the Knowledge Base (`LiveKbDocSelected`) does not change the perspective. The surface starts no load of documents: a path is a link when the state of the UI has the document as one that a perspective opens, and text when it does not. The UI loads the documents of the Knowledge Base together with the changes. The path of a document that no perspective opens, such as an archived OpenSpec proposal, is text. The surface is the only place for the threads of such a document, and it is necessary for the worked example.
- For a detached resource, the person selects a candidate file, and the UI calls `attach_resource`.
- The surface shows the problems of the reply.

Alternative: the list of all notes in the `Notes` section of the inspector. A landing page has no inspector panel, so the list is not in view until a document is open. The owner of the repository selected a place in Review.

### UI-2. A person selects text in Source mode

A range is about the source text (NOTE-1). Source mode shows the source text, so a selection there is a range. In the modes that render the Markdown, the page has text without the Markdown signs (`**floor**` shows as "floor"), and the renderer keeps no positions, so a selection there has no range in the source. Review has the modes Structured, Preview and Source. The Knowledge Base reader has Preview and Source.

- For a document in the workspace tree, the Source view shows the text that `read_document_text` gives (SRV-1), and it reads a selection and puts a mark on that text. It does not use the lines of the document that the server sends with the document, because they are not the text of the file (Context).
- When the server refuses `read_document_text`, for example for a file larger than 2 MiB or a file that was removed, the Source view shows the lines that came with the document, as it does today, with no control for a selection and no mark, and it says that notes on a range are not available for the document.
- In Source mode, a person selects text and gets a control to add a note on it. The UI calls `add_note` with a `Range` target.
- Each line of the Source view has its line number as an attribute. A new function in `apps/web/browser` reads the selection of the browser and gives the line and the column of its start and of its end. A line can have more than one text node, because of the colors of the syntax and the marks, and the browser gives a position in one text node. The function thus counts the UTF-16 code units from the start of the line, through each text node before the position. Pure code changes the lines and the columns to code points of the text of the document.
- The Source view of a document makes its lines in `apps/web/ui`. The view of today gives the text to `@ed_html.numbered_source`, which has no place for an attribute on a line or for a mark in a line. The new view keeps the colors of the syntax, because the tokenizer (`CmLineTokenizer`) is already in `apps/web/ui/code_viewer.mbt`.
- Review does not open an OpenSpec file larger than 1 MiB. Such a file can have notes by a command, up to 2 MiB, and its threads are then only in the `Notes` surface.
- Source mode shows a mark on the text of each anchored thread of the document. A click on a mark shows the thread in the `Notes` section, and a click on the quote of a thread moves the Source view to its mark.
- In the other modes, a thread on a range is in the `Notes` section with its quote, and the text has no mark.
- A thread whose range is orphaned (NOTE-4) shows its quote with the words that the text changed.

Alternative: selection in Preview. It needs source positions on each block and each inline node of the renderer, which is a new renderer or the move of the renderer to `@mdc`. The format of a note is the same for both, so a later change can add it and change no log.

### TEST-1. The worked example is the acceptance test

- Acceptance: add a note on a sentence of `openspec/changes/add-thing/proposal.md`, change a different part of the proposal, move the folder to `openspec/changes/archive/2026-12-06-add-thing/`, and list the notes. The thread is on the archived proposal, and `anchor` gives the sentence.
- Acceptance: the same, with a last binding at 04:36 UTC on 2026-12-07 and the archive folder `2026-12-06-add-thing`. This is the archive of a machine at UTC-6.
- Acceptance: a new change takes the old path after the archive. The notes are not on the new file.
- Acceptance: a copy of a document with notes, then an edit of the first document. The notes stay on the first document.
- Acceptance: `git config user.email` is `Ana <ana@example.org>`. The note has the actor `human:local`.
- A test with the real `git` command, with `core.autocrlf=true`: two branches append to `notes.jsonl`, the merge has no conflict, the file keeps `LF`, and the fold has the notes of both.
- Laws for `merge_logs`, `fold_threads`, `resolve_bindings`, `anchor`, the identifier source and the JSON-LD comparison, in `tests/resource-laws/`.
- The `ci` job runs the tests of the server only on Linux. The tests of the file store and the test with the real `git` command are different on each system, so they also run in `.github/workflows/smoke-tests.yml`, on Linux, Windows and macOS.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A document is moved and edited by a tool that has no relocator, with no note written between | The resource becomes detached, not bound to a wrong file. The person attaches it again. |
| A new file takes an old path | The function gives the files as candidates when a relocator finds the old document. Without a relocator, the notes stay at the path, on the new file, and no command moves them in this slice. |
| A resource stays detached, for example after the removal of its document | Each list of the notes then runs the search for moved files. The search has limits. A later change can add an event that retires a resource. |
| A hard link from a log to a file outside the workspace | Not protected (SRV-3). It needs write access to the machine, and Git cannot bring it. |
| A path replaced with a link between the check of its kind and the open | Not protected (SRV-3). It needs a process on the machine with the rights of the user, and `@fs.open` cannot refuse a link at the open. |
| A person edits the text that a note is on | The note becomes orphaned and shows its quote. It is not lost and not put on different text. |
| Two servers append to one log at the same time | The reader skips a damaged line with a problem. One note can be lost. A later change can add a lock file. |
| A host does not apply `merge=union` in its merge of a pull request. Not tested for GitHub. | The host shows a conflict. A local merge of the base branch resolves it, because local Git applies the rule. No data is lost. |
| A person removes `.mission-control/.gitattributes`, or its line for the logs | The server adds the line again with the next note. |
| The address of the author is in a file in the repository | The same address is in the commits. A workspace without Git writes `human:local`. |
| Two FNV-1a values are equal for different text | The repair uses the fingerprint only for a missing file, and only when the search gives exactly one candidate. An equal value for two files gives a detached resource, not a wrong match. |
| The logs grow without limit | A read limit refuses a log that is too large, with a problem. A later change can add a compaction that keeps the event identifiers. |

## Open Questions

- Does the merge of a pull request on GitHub apply `merge=union`? The answer changes only how often a person sees a conflict on the host.
- Which stronger hash replaces FNV-1a, if one becomes necessary? The `fingerprint` field already names its algorithm.
- Does the listing of a folder give the spelling of the file system on macOS, as ID-2 needs? Observed on Windows: the listing gives `Proposal.md` for a file with that name. The smoke tests must show it for macOS.
- Does `@fs.kind` without a link give the kind of a link on Linux and macOS, as SRV-3 needs? Observed on Windows. The smoke tests must show it for the two others.
