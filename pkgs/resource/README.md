# `moonrockz/resource`

Pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) resources for Mission Control: an identifier that a document gets one time and that does not come from its path, the binding log that records where the document is, the repair of a binding after a move, and comments on a document or on a range of its text.

## Packages

| Package | Holds | Imports |
| --- | --- | --- |
| `moonrockz/resource/text` | `document_text`, `fingerprint`, ranges of text, selectors, `select`, `anchor`, lines and columns | Only the core library |
| `moonrockz/resource` | Identifiers, `Actor`, events, bindings, `resolve_bindings`, `fold_threads`, `merge_logs`, `select_store`, `to_dataset` | `text`, `moonrockz/rdf` |
| `moonrockz/resource/store` | `CommentStore`, `BindingLog`, the in-memory implementations | The root package. `moonbitlang/async` only for its tests |
| `moonrockz/resource/view` | `Outline`, `Part`, `PartKey`, `Selector`, `StructureProvider`, `ProviderRegistry`, `Subject`, `Fact`, `FactOrigin`, `Classification`, `ResourceView`, `Classifier`, `build_view` | Root package, `text`, `moonrockz/rdf` |
| `moonrockz/resource/extension` | The contract of an extension call: `ExtensionName`, `ExportName`, `ExtensionPort`, `ExtensionCallError`, `ExtensionSet`, `request_outline`, `outline_request`, `read_outline_reply`, `outline_reply`, `ReplyLimits`, and the structure provider of an extension: `StructureDeclaration`, `ExtensionStructureProvider`, `StructurePlan` | The root package, `text`, `view` |

A user of one part does not get the dependencies of the others. The web UI imports only `text`.

## The text of a document

`document_text` gives the text of a document from the decoded text of its file: without a byte order mark at the start, and with each `CRLF` changed to `LF`. The fingerprint and the ranges of text both use it, so a checkout with a different line ending gives the same values.

A position counts Unicode code points from 0, as the W3C Web Annotation model requires. A MoonBit `String` and a selection in a browser count UTF-16 code units. `DocumentText::utf16_offset` and `DocumentText::code_point_offset` change one into the other.

```mbt nocheck
let text = @text.document_text("The score of a proposal SHALL be at least 80.\n")
let selectors = @text.select(text, @text.TextRange(start=24, end=44))
// Later, after a different part of the text changed:
match @text.anchor(edited_text, selectors) {
  Anchored(range) => ... // the range of "SHALL be at least 80" now
  Orphaned => ... // the selected text is not in the document
}
```

`anchor` finds the selected text by its quote. The position only selects between places that are equal in their text, so an edit before the range does not move a comment to wrong text.

## Comments, threads and stores

A comment is a W3C Web Annotation. `read_comment_log` and `read_binding_log` read the two logs of a workspace: they accept `LF` and `CRLF` and any order of the lines, remove events with the same identifier, and skip a line that they cannot read with a `Problem`. `CommentEvent::to_line` and `ResourceBound::to_line` give the line that a writer appends, and `append_text` adds a line feed first when a log does not end with one.

`fold_threads` makes the threads from the events in any order. `MergedLog::of_store` and `merge_logs` join the logs of several stores, and `select_store` gives the store for a new event. `current_bindings` and `resolve_bindings` find the document of each resource again after a move, from the facts that the shell gives (`BindingFacts`), and `workspace_view` gives the documents with comments and the detached resources.

`moonrockz/resource/store` has the `CommentStore` and `BindingLog` traits and their in-memory implementations:

```mbt nocheck
let store = @store.MemoryCommentStore(@resource.StoreId::workspace())
store.append_now([event])
let threads = @resource.fold_threads(store.read_now().events())
```

The in-memory implementations have `read_now` and `append_now`, which are not `async`, so that the laws run on `wasm-gc` too. The server has the file implementations.

`to_dataset` projects a comment event into an `@rdf.Dataset` with no blank node. `web_annotation_context` is the JSON-LD context of the W3C vocabulary, for a JSON-LD reader.

## Resource views, outlines and facts

`moonrockz/resource/view` is the single read model for a resource text snapshot:

- A `StructureProvider` turns normalized `DocumentText` into an immutable `Outline`: an ordered tree of `Part` nodes, each with a `PartKey` (`0`, `0.0`, ...), `PartKind`, optional section title, and `Selector` (`TextSpan` in code points or an opaque `Scheme`). `ProviderRegistry` maps one provider per `MediaType` and unique ASCII lower-case extensions.
- A `Classification` holds facts about `Whole`, `Part(PartKey)`, or `Within(PartKey, TextRange)` as RDF quads in named origin graphs (`FactOrigin`: `OfResource`, `BuiltIn`, `PolicyRoot`, `BundleLayer(LayerLabel)`, `CommandLine`), with no blank nodes and no statements in the default graph. `Classification::merge` is an associative, commutative, idempotent monoid for one subject, fingerprint, and `OutlineDigest`.
- `ResourceView` pairs a `Subject` (`Bound` or `Unbound`, never creating a binding on read), a text `Fingerprint`, an `Outline`, and a validated `Classification`. `view.trusted_by(origin)` filters each origin statement to only the origins that `origin` trusts.
- `build_view` runs `Classifier` implementations in one pass in caller order, giving each classifier a `ClassifierInput` containing only the facts so far that its origin trusts, and attaching the classifier's origin to every fact it emits without modifying the outline.

## Extensions

An extension is a WebAssembly module that a team builds from a different programming language and that Mission Control calls for an outline, for facts or for findings. `moonrockz/resource/extension` is the contract of such a call. It runs no module: a host in a different module implements the call port, and a test implements it with a test double.

- `ExtensionPort` is the call port: the name of an export and the bytes of a request in, the bytes of a reply or an `ExtensionCallError` out. The error has eight causes, such as `Guest`, `Denied`, `MemoryLimit`, `InstructionLimit` and `Stopped`. A `GuestMessage` keeps at most 1024 code points of a message.
- `ExportName::outline()` is `outline_v1`: the contract version is in the name of the export.
- A request and a reply are JSON in UTF-8. A case has the wrapper form: `"Paragraph"` or `{"Section": {"level": 2}}`. `outline_request` writes the media type and the text of one resource, with U+FFFD for a surrogate that is not in a pair, so each position of a reply is a position of the text.
- `read_outline_reply` is strict: it refuses an unknown key, a null value, a case in a different form, more than 128 levels of nesting, and a reply over its `ReplyLimits` (4194304 bytes, 50000 parts and a depth of 32 by default). It makes the outline with `Outline::from_drafts`, so the outline rules are the same code for a provider in MoonBit and for an extension. Each fault is a case of `OutlineReplyError`, and no reply stops the program.
- `request_outline` does the three steps for a caller: it writes the request, calls `outline_v1` one time and reads the reply. Its `OutlineCallError` is `CallFailed` with the call error or `ReplyRefused` with the reply error.
- `ExtensionSet` gives one of three answers for an `ExtensionName`: loaded with its call port, unavailable with a reason, or no extension. It asks its source one time for each name.
- `StructureDeclaration` says for which media type and which file extensions an extension is the structure provider. A `FileExtension` has ASCII letters and digits in lower case, without the dot.
- `ExtensionStructureProvider` implements `StructureProvider` for one declaration. It asks the `ExtensionSet` at the first outline, not when it is made, so a caller that asks for no outline loads no module. Each failure is `ParseFailed` with a message that names the extension and the cause: an extension that is unavailable, a call error, or a reply that is not an outline.
- `StructurePlan` takes the built-in registry and the structure declarations. It gives a provider to each declaration in the order of the extension names, and it refuses a declaration that names a media type or a file extension of an earlier provider, so an extension cannot take `md`. `problems` has a typed `StructureProblem` for each refused declaration. `extension_for` and `refusal_for` answer for a path without a set of extensions, so a caller knows which module a document needs before it reads one. `registry` makes the `ProviderRegistry` with a set of extensions.

```mbt nocheck
let outline = @extension.request_outline(port, media_type, text)

// The same call in its three steps:
let request = @extension.outline_request(media_type, text)
let reply = port.call(@extension.ExportName::outline(), request)
let outline = @extension.read_outline_reply(reply, text)
```

```mbt nocheck
let plan = @extension.StructurePlan(@markdown.default_registry(), declarations)
match plan.extension_for(path) {
  Some(name) => ... // read the module of `name`, then make the set
  None => ...       // `plan.refusal_for(path)` says if a refused declaration names the path
}
let registry = plan.registry(set)
```

The folder `kits/contract/` has the conformance fixtures of the contract, and its README states their form. The guest kits for other languages read the same files.
