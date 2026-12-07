# Proposal

## Why

A reviewer cannot attach a question or a comment to a document in Mission Control. The comment goes into a chat or a pull request, away from the document, and nothing connects it to the document after the document moves.

Example: Ana reads the proposal of the change `add-thing`, selects the sentence that sets a floor for a score, and asks "Is this floor too strict?". Two days later a different part of the proposal is edited and the change is archived, so its folder moves to `openspec/changes/archive/2026-12-06-add-thing/`. Ana's question must still be on that proposal and on that sentence.

This change is also the first slice of a larger design: resources with a stable identity, and linked data about them (notes now; classification, scores and a bridge between specification formats later). The slice gives that identity its first use, with a result that a user can try.

## What Changes

- A new library module, `moonrockz/resource`, gives a resource an identifier that is made one time and does not come from its path. A binding log records which file has the identifier at this time, and a repair step finds the file again after a move.
- The same module has notes: an event log that only grows, a pure function that makes threads from the events, a store trait with an in-memory store, a registry of stores, a pure merge of their logs, and a pure function that selects the store for a write.
- The server keeps the notes of a workspace in `.mission-control/notes.jsonl` and the bindings in `.mission-control/resources.jsonl`, in the workspace tree. Notes thus go with the branch.
- A note is about a full document or about a range of its source text. A range keeps the selected text and a little text before and after it, in the W3C Web Annotation form, and a pure function finds the text again after the document changes.
- The server has commands to list the notes of a workspace, to read the text of a document as the notes see it, to add a note or a reply, to resolve or open a thread again, and to attach the notes of a lost document to a document.
- The web UI has a `Notes` section for the document in the Knowledge Base reader and in Review. Review has a `Notes` surface for all the notes of the workspace, with the notes that lost their document, and it needs no open document. In Source mode, a person selects text to add a note on it, and the text of each thread has a mark.
- The JSON of each new union uses the union encoding rule in `CODING_STANDARDS.md`. The one exception is the note itself, which has the W3C Web Annotation form, because that format requires its own `type` fields.

Out of scope:

- The selection of text in the Preview and Structured modes, and a mark on the text in those modes. They show a note on a range with its quote.
- A search for similar text after the text of a range changed, and a command that gives a thread a new range.
- A view of an archived OpenSpec change. The notes of an archived document are in the `Notes` surface of Review.
- A document from a mount outside the workspace tree.
- A change to the text of a note, and the removal of a note.
- A second store, such as a store for private notes, a store at an external path, a dedicated branch or a database.
- An identifier in the frontmatter of a document, and a sidecar file.
- Classification, scores and the conversion between specification formats.
- Events that start a repair or a synchronization. Each step starts from a command.

## Capabilities

### New Capabilities

- `resource/identity`: Identifiers of resources that are made one time, the binding log, and the repair of a binding after a move.
- `resource/notes`: Note events, threads, stores of notes, the merge of logs from more than one store, and the selection of a store for a write.
- `app/notes`: The notes of a workspace in the server and in the web UI.

### Modified Capabilities

- `contracts/commands`: The shared app commands get the commands for notes.

## Tracking

No tracker item exists for this change. Make the items when the tasks are approved.

## Impact

- New published module: `moonrockz/resource` (`pkgs/resource`), pure, on four targets. Add it to `moon.work`, to `apps/desktop-host/moon.work` and to the publish list of the release. It depends on `moonrockz/rdf`, and on `moonbitlang/async` only for its tests, and not on `moonrockz/okf`. It has three packages, and its `text` package has no dependency.
- `moonrockz/mission-control-contracts`: new commands and wire types for notes.
- `moonrockz/mission-control-server`: a new dependency on `moonrockz/resource`; the file store for the logs, the operations for the commands, and a rule that finds an archived OpenSpec change.
- `moonrockz/mission-control-web`: a new dependency on `moonrockz/resource`, for its `text` package; the `Notes` section, the `Notes` surface of Review, a Source view that the web UI renders itself, and a browser function that reads the selection of text in Source mode. `pkgs/server/ui/bundle.mbt` changes with it.
- `moonrockz/mission-control-tests`: laws for the merge, the fold, the repair of a binding and the anchor of a range, and an acceptance suite.
- `.github/workflows/smoke-tests.yml`: the tests of the file store and of the Git merge rule run on Linux, Windows and macOS.
- `moonrockz/rdf`: used to compare a note with its JSON-LD form. No change to its API.
- New files in a workspace: `.mission-control/notes.jsonl`, `.mission-control/resources.jsonl` and `.mission-control/.gitattributes`. No current file changes its format.
- No breaking change.
