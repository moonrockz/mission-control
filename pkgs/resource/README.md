# `moonrockz/resource`

Pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) resources for Mission Control: an identifier that a document gets one time and that does not come from its path, the binding log that records where the document is, the repair of a binding after a move, and comments on a document or on a range of its text.

## Packages

| Package | Holds | Imports |
| --- | --- | --- |
| `moonrockz/resource/text` | `document_text`, `fingerprint`, ranges of text, selectors, `select`, `anchor`, lines and columns | Only the core library |
| `moonrockz/resource` | Identifiers, `Actor`, events, bindings, `resolve_bindings`, `fold_threads`, `merge_logs`, `select_store`, `to_dataset` | `text`, `moonrockz/rdf` |
| `moonrockz/resource/store` | `CommentStore`, `BindingLog`, the in-memory implementations | The root package. `moonbitlang/async` only for its tests |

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