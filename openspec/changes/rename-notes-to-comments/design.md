# Design

## Context

See [proposal.md](proposal.md) for the reasons. v0.9.0 has these facts that this design changes:

- The feature uses "note" at each layer. The names are in `pkgs/resource` (for example `NoteId`, `NoteEvent`, `NoteStore`), `pkgs/contracts/app/notes.mbt` (`WorkspaceNotes`, `list_workspace_notes`, `add_note`), `pkgs/server/notes*.mbt`, and `apps/web` (`state/notes.mbt`, `ui/notes_view.mbt`, `review/notes_surface.mbt`, the `mc-note*` CSS classes).
- A log line is `{"NoteAdded":{"event":…,"v":1,"at":…,"by":…,"note":{"id":"urn:mc:note:<ulid>",…}}}` or `{"ThreadStateSet":{…,"thread":"urn:mc:note:<ulid>","state":"Resolved"}}`, in `.mission-control/notes.jsonl`.
- A perspective gives the inspector slot one `DockPanel` (`PerspectiveView.inspector : DockPanel?`). The slot header shows tabs only when two roles (for example `Inspector` and `Project`) share one slot. The `Notes` section is the last child of the Knowledge Base `Links` panel and of the two Review `Metadata` panels.
- `KbReadMode` has `KbPreview` and `KbSource`, and the default is `KbPreview`. Review has `Structured`, `Preview` and `Source`. `@ui.render_md_structured` (`apps/web/ui/markdown_view.mbt`) is shared. The Review renderers for the EARS sheet and the task list are private to `apps/web/review`. A Knowledge Base document has `body_lines` and `source_lines`, but no requirements or tasks.
- `WorkspaceNotes.problems` is text for people. The UI cannot find one kind of problem in it without parsing the text.

## Goals / Non-Goals

**Goals:**

- One name, "comment", at each layer. A reader of the code, the wire, the disk or the UI sees the same word.
- A v0.9.0 workspace keeps its comments, if the user converts the old log once.
- The comments of a document are one click away in the inspector and are never below other information.
- The Knowledge Base reader and Review offer the same reading modes for Markdown.

**Non-Goals:**

- Automatic conversion. The server converts only when a user asks for it.
- A reader for the old format. The conversion is the only code that knows the v0.9.0 line.
- A saved inspector tab. The selection is in memory only.
- Parsed requirements or tasks in the Knowledge Base.

## Decisions

The decisions follow Ben. His workspace has `.mission-control/notes.jsonl` from v0.9.0 with Ana's thread on `docs/guide.md`. He installs the new version and opens `docs/guide.md` in the Knowledge Base.

### NAME-1. One mechanical rename, done first and alone

All names change in one commit group before any new behavior, so that a reviewer can check the rename as a rename. The rule: "note" becomes "comment", "notes" becomes "comments", and "noted" becomes "commented". This table gives the names that are not obvious from the rule:

| v0.9.0 | New |
| --- | --- |
| `list_workspace_notes`, `add_note` | `list_workspace_comments`, `add_comment` |
| `WorkspaceNotes`, `WireNotedDocument`, `AddNote` | `WorkspaceComments`, `WireCommentedDocument`, `AddComment` |
| `NoteTarget::Reply(note~)`, wire `{"Reply":{"note":…}}` | `CommentTarget::Reply(comment~)`, wire `{"Reply":{"comment":…}}` |
| `NoteEvent::NoteAdded`, wire key `NoteAdded`, field `note` | `CommentEvent::CommentAdded`, wire key `CommentAdded`, field `comment` |
| `urn:mc:note:<ulid>`, `IdKind::NoteKind` | `urn:mc:comment:<ulid>`, `IdKind::CommentKind` |
| `LogKind::NoteLog`, `.mission-control/notes.jsonl` | `LogKind::CommentLog`, `.mission-control/comments.jsonl` |
| `NoteStore`, `MemoryNoteStore` | `CommentStore`, `MemoryCommentStore` |
| `pkgs/server/notes.mbt`, `notes_files.mbt`, `notes_documents.mbt`, `core/notes_rules.mbt` | `comments.mbt`, `comments_files.mbt`, `comments_documents.mbt`, `core/comments_rules.mbt` |
| `ReviewSurface::ReviewNotes`, `mc-note*` CSS, `mc-note-*` element ids | `ReviewSurface::ReviewComments`, `mc-comment*`, `mc-comment-*` |

These names do not change: `ThreadStateSet`, `thread`, `ResourceBound`, `.mission-control/resources.jsonl`, `read_document_text`, `set_thread_state`, `attach_resource`, the motivations `commenting` and `replying`, and the record version `v: 1`. `v` stays `1` because the new file has a new name and new keys. No reader sees a v0.9.0 line in `comments.jsonl` unless the conversion copies a line that it cannot convert (CONV-2).

The rename does not touch unrelated words: release notes, the OKF type `Note`, the Mermaid `note` keyword, `policy_notes`, the palette note and folders that users call `notes`. `CHANGELOG.md` and the archived change keep their text. The comment `NOTE-1` in `pkgs/resource/codec.mbt` names a decision of the archived design, so it stays.

Alternative: rename only the UI text. Rejected by the user, because the code, the wire and the disk would keep the old word for all time.

### FMT-1. The problem for the old log is typed

When Ben's client calls `list_workspace_comments`, the server sees `.mission-control/notes.jsonl`. It checks the path kind without following links, the same as for the other logs. It does not read the file. The reply gets two things:

- a problem text for people in `problems`, which names the file and says that its comments are not shown until it is converted;
- a new field `notes_log : NotesLog`, with the payload-free cases `NoNotesLog` and `NotesLogFound`. On the wire these are the bare strings `"NoNotesLog"` and `"NotesLogFound"`.

The UI shows the `Convert` control when `notes_log` is `NotesLogFound`. It does not parse problem text. The field is in the contract because the control is a behavior, and behavior must not depend on the words of a message.

Alternative: a `Bool` field. Rejected by the coding standards (no primitive obsession), and a union can grow a case, for example a log that is too large to convert.

### CONV-1. `convert_notes_log` appends, then removes

Ben activates `Convert`. The UI sends `convert_notes_log` with the `WorkspaceRef`. The server takes the write lock of the workspace, the same lock as `add_comment`, so no other write runs at the same time.

#### Conversion sequence

```mermaid
sequenceDiagram
    participant UI
    participant Server
    participant Disk as .mission-control/
    UI->>Server: convert_notes_log(workspace)
    Server->>Disk: check path kinds (no links), sizes
    alt notes.jsonl missing, link, or too large
        Server-->>UI: refusal message, nothing written
    else
        Server->>Disk: read notes.jsonl
        Server->>Server: convert each line (pure)
        Server->>Disk: add *.jsonl line to .gitattributes if absent
        Server->>Disk: append converted lines to comments.jsonl
        Server->>Disk: remove notes.jsonl
        Server->>Disk: read comments.jsonl and resources.jsonl
        Server-->>UI: WorkspaceComments (notes_log = NoNotesLog)
    end
```

The order is append, then remove (see [Conversion sequence](#conversion-sequence)). If the server stops after the append and before the removal, the old file is still there. The problem and the control stay, and a second conversion appends the same lines again. The log reader already keeps one event for equal lines with the same `event` identifier and records no problem, so the second conversion gives the same threads. The reverse order (remove, then append) could lose the comments, so it is rejected.

The conversion writes no `ResourceBound` repairs and makes no new identifiers. It only moves lines. The bindings in `resources.jsonl` do not change, because they name resources (`urn:mc:res:`), not comments.

The command removes the file with the same non-following checks as the reads. If `notes.jsonl` becomes a link between the check and the removal, the removal acts on the link itself, not on its target. This is the same limit that the other metadata paths have.

### CONV-2. A pure line conversion in the server core

The conversion of one line is a pure function in `pkgs/server/core` (`convert_notes_line : String -> String`). It is not in `moonrockz/resource`, so that the published resource API has no code for the old format.

For each non-empty line:

1. Parse the line as JSON. If it is not an object with one key `NoteAdded` or `ThreadStateSet`, copy the line unchanged.
2. Rename the key `NoteAdded` to `CommentAdded` and the field `note` to `comment`. Change the prefix `urn:mc:note:` to `urn:mc:comment:` in `comment.id`, in a string `comment.target`, and in `thread`. The ULID text does not change.
3. Decode the result with the comment log decoder. If it decodes, write the canonical line that the writer makes for that event. If not, copy the original line unchanged.

Ben's file:

```json
{"NoteAdded":{"event":"urn:mc:event:01jf2m00000000000000000002","v":1,"at":"2026-12-06T14:03:11.250Z","by":"human:ana@example.org","note":{"type":"Annotation","id":"urn:mc:note:01jf2m00000000000000000003","motivation":"commenting","target":"urn:mc:res:01jf2k00000000000000000001","body":{"type":"TextualBody","format":"text/markdown","value":"Is this step still needed?"}}}}
{"ThreadStateSet":{"event":"urn:mc:event:01jf2m00000000000000000004","v":1,"at":"2026-12-06T15:10:02.004Z","by":"human:ben@example.org","thread":"urn:mc:note:01jf2m00000000000000000003","state":"Resolved"}}
```

becomes these lines in `comments.jsonl`:

```json
{"CommentAdded":{"event":"urn:mc:event:01jf2m00000000000000000002","v":1,"at":"2026-12-06T14:03:11.250Z","by":"human:ana@example.org","comment":{"type":"Annotation","id":"urn:mc:comment:01jf2m00000000000000000003","motivation":"commenting","target":"urn:mc:res:01jf2k00000000000000000001","body":{"type":"TextualBody","format":"text/markdown","value":"Is this step still needed?"}}}}
{"ThreadStateSet":{"event":"urn:mc:event:01jf2m00000000000000000004","v":1,"at":"2026-12-06T15:10:02.004Z","by":"human:ben@example.org","thread":"urn:mc:comment:01jf2m00000000000000000003","state":"Resolved"}}
```

A line that is damaged, or that has a key the old reader skipped, is copied unchanged. The reader then reports it as a problem, as it did in v0.9.0, so the conversion loses no byte that it cannot read. Property laws check that a converted line decodes to the event of the old line with only the names changed, and that the conversion of a line that is not a v0.9.0 event is the line itself.

Alternative: rename the text with string replacement. Rejected, because `urn:mc:note:` can be in the body text of a comment, and a replacement there changes what a person wrote.

### UI-1. The inspector takes a list of panels

`PerspectiveView.inspector` becomes `ReadOnlyArray[DockPanel]`. An empty list means no inspector. The Knowledge Base reader gives `[Links, Comments]`. Each Review document view gives `[Metadata, Comments]`. The Review landing page and the `Comments` surface give the panels that they give now.

The inspector slot shows one tab for each panel when it has more than one. It uses the tab style that the slot uses now for two roles in one slot. When the inspector role shares a slot with another role, the slot shows a tab for each panel of each role. The id of a tab becomes `dock-tab-<slot>-<role>-<panel id>`.

The model keeps the selected panel id of the inspector for each perspective, in memory. When the perspective draws, the UI selects the panel with that id. If no panel has that id, it selects the first panel. So `Comments` stays selected when Ben follows a link to the next document, and it is not saved in `PanelDockConfig`.

The `Comments` panel has the id `comments`, a new `message-square` icon in `apps/web/assets/svg/icons/` (no icon there fits now), the label `Comments`, and the count of `Open` threads of the open document as its badge (an empty badge for zero). Its content is the comments section without its own `h3` heading, because the tab names it.

Clicking a mark sends a message that sets the selected panel of the perspective to `comments`, opens the companion panel when it is collapsed, and then shows the thread as in v0.9.0. The add-comment control of a Source selection does not change the tab, because the composer opens in the document (UI-3).

Alternative: a new `DockPanelRole::Comments` that the user can move to any slot. Rejected for now. It changes `PanelDockConfig`, which is saved on disk, and the user asked for a tab, not a new slot.

### UI-2. The Knowledge Base Structured mode reuses the shared renderer

`KbReadMode` gets `KbStructured`, first in the order of the switch and the default of a new model. The reader shows `@ui.render_md_structured(doc.body_lines, …)` with the same word wrap, copy, diagram zoom and overlay handlers that `Preview` uses. `body_lines` has no frontmatter, so the cards do not show it. The mockup Knowledge Base reader also gets the mode, with the same renderer over its sample lines, because the switch uses the same type.

In `Structured`, the reader has no comment marks and no range selection, the same as `Preview`. `state/comments.mbt` checks `KbSource` for marks, so `KbStructured` needs no change there. The cards get the add-comment control of UI-3.

### UI-3. Inline composers use the drafts that exist

Ben wants to comment without a trip to the inspector. Two composers open in the document:

- **Source mode.** The add-comment control of a selection opens a composer as a row below the last selected line. The row is not a source line: it has no line number, and the selection helper skips it when it counts offsets, the same as it skips the add-comment control row now (`source_kept_lines`). The composer shows the quote, a text input, `Cancel` and `Add comment`. It sends `add_comment` with the `Range` target.
- **Structured mode.** Each section card, and in Review each requirement card, gets a small add-comment control in its header. It opens the composer at the end of that card. It sends `add_comment` with the `Document` target. A comment on a card is a comment on the whole document, because the text of a rendered card has no source offsets. The task list of a `tasks.md` has no cards, so it has no inline control. The `Comments` tab form stays for it.

The composers keep no state of their own. The Source composer edits the range draft that v0.9.0 keeps for the selected range (`CommentRangeDraft` after NAME-1), and the Structured composer edits the document draft of the open document, which the `Comments` tab form also edits. So the text that Ben types in a card is also in the tab form, and only one composer can be open: the model has one place for the open composer (`InlineComposer`: none, the range composer, or the card id of a document composer). Opening a composer on another card moves it with its text. A refusal keeps the composer open with the draft and the message of the server, as the tab form does now. After the reply, `take_comment_written` clears the draft only when it still equals the sent text, the rule of the v0.9.0 fix for a draft that changed while the server saved it.

The range form leaves the `Comments` tab, because the composer replaces it. The tab keeps the form for a comment on the whole document, the reply forms and the thread controls.

Alternative: show each thread inline under its line as well. Rejected for this change: the inserted rows would need the same offset rules in more places, and the `Comments` tab already lists the threads.

### UI-4. Marks in Structured and Preview come from block line spans

Ben reads the proposal in Preview. Ana's range thread quotes `` `commenting` `` on line 6. He wants to click the text and see her thread.

The Markdown renderer (`apps/web/ui/markdown_view.mbt`) is our own pure parser. Its `MdBlock` values do not know their source lines now. The parser gets a line span for each block: the first and the last index in the lines that it parses. This is a small change, because the parser already walks the lines by index.

The UI then maps each thread in four pure steps:

1. **Anchor.** `anchor` gives the code-point range of the quote in the document text. Structured and Preview need that text, so the UI loads `read_document_text` for an in-workspace document in each mode, not only in Source. It is one request per document, the same as for Source now. If the server refuses it, no mode has marks, and the `Comments` tab still lists the threads.
2. **Line.** The start of the range becomes a line index of the document text. The Knowledge Base renders `body_lines`, which has no frontmatter, so the UI subtracts the count of frontmatter lines (the lines of `source_lines` before the first line of `body_lines`). Review renders `source_lines`, so its offset is 0. A test checks this offset with a document that has frontmatter, because it is the step that is easiest to get wrong.
3. **Block.** The block whose span holds that line gets the thread. A thread whose start line is in no rendered Markdown block gets no mark. This applies to the EARS requirement cards and the task list in Review, which are drawn from parsed data and not from lines.
4. **Highlight or pin.** The UI parses the quote with the inline parser and joins its text, so `` `commenting` `` becomes `commenting` and `**full COGS**` becomes `full COGS`. When that plain text occurs exactly once in the joined text of the block, the renderer highlights it. The match can cross inline elements, for example from plain text into bold text. Then each text piece in the match gets its own `mark` element with the same thread id. In all other cases (no match, more than one match, or a quote across two list items), the block gets one pin in its margin. The pin counts the threads of the block that have no highlight. A click on the pin opens the first of them.

A click on a highlight or a pin sends the same message as a Source mark click (UI-1). Structured and Preview still have no range selection. A new range comment comes only from Source, because the offsets of rendered text are not source offsets.

Alternative: map rendered text back to source offsets, so that each quote is highlighted at its exact place. Rejected: the renderer would need a source position for each inline node, and the pin already covers the cases where a plain-text match fails.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A v0.9.0 client or server meets this version. The command names and the reply type differ, so the calls fail. | The CLI, the server and the web UI ship together in one bundle, so a user does not mix them. The release notes mark the change as breaking. |
| Branch A converts and removes `notes.jsonl` while branch B appends a note to it. Git reports a modify/delete conflict. | The user keeps the file of branch B. The problem and the `Convert` control show again, and a second conversion appends the lines. Equal lines read as one event (CONV-1). |
| A repository has a file at `.mission-control/notes.jsonl` that is not a v0.9.0 log. | The conversion copies each line it cannot convert, so no text is lost, and the reader reports the lines as problems. |
| The rename touches many files in five modules, and a missed name leaves the old word. | NAME-1 puts the rename in its own task group. The group ends with a search for `note` that lists each match that is left and its reason. |
| Three scenario titles in `contracts/commands` and `resource/identity` keep the word "notes", because OpenSpec keeps the scenario titles of a modified requirement. | Their text uses the new names. A later change can rename the titles. |

## Migration Plan

1. Release the change as v0.10.0. The changelog highlights say that notes are now comments, and that a workspace with `.mission-control/notes.jsonl` shows a `Convert` control.
2. A user opens a workspace with an old log and activates `Convert` once, then commits the new `comments.jsonl` and the removal of `notes.jsonl`.
3. Rollback: v0.9.0 cannot read `comments.jsonl`. A user who goes back to v0.9.0 must restore `notes.jsonl` from Git. The conversion does not change the old file before it removes it, so Git has the original.
