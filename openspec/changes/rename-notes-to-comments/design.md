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
- A second reader of `notes.jsonl`. The server reads that file only in `convert_notes_log`. (The comment log reader accepts a v0.9.0 line that a Git merge puts into `comments.jsonl`, see CONV-3.)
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

These names do not change: `ThreadStateSet`, `thread`, `ResourceBound`, `.mission-control/resources.jsonl`, `read_document_text`, `set_thread_state`, `attach_resource`, the motivations `commenting` and `replying`, and the record version `v: 1`. `v` stays `1` because the new file has a new name and new keys. A v0.9.0 line can still reach `comments.jsonl` by a Git merge, and the reader accepts it (CONV-3).

The rename does not touch unrelated words: release notes, the OKF type `Note`, the Mermaid `note` keyword, `policy_notes`, the palette note and folders that users call `notes`. `CHANGELOG.md` and the archived change keep their text. The comment `NOTE-1` in `pkgs/resource/codec.mbt` names a decision of the archived design, so it stays.

Alternative: rename only the UI text. Rejected by the user, because the code, the wire and the disk would keep the old word for all time.

### FMT-1. The state of the old log is typed

When Ben's client calls `list_workspace_comments`, the server sees `.mission-control/notes.jsonl`. It checks the path kind without following links, the same as for the other logs. It does not read the file. The reply gets two things:

- a problem text for people in `problems`, which names the file and says that its comments are not shown until it is converted;
- a new field `notes_log : NotesLog`, with three payload-free cases. On the wire they are bare strings.

| Case | Path `.mission-control/notes.jsonl` | `Convert` control |
| --- | --- | --- |
| `NoNotesLog` | does not exist | no |
| `NotesLogFound` | a regular file | yes |
| `NotesLogBlocked` | a link, a junction, a folder or another kind | no. The problem tells the user to remove or replace the path. |

The UI shows the `Convert` control only for `NotesLogFound`. It does not parse problem text. The field is in the contract because the control is a behavior, and behavior must not depend on the words of a message. The size and the UTF-8 of the file are checked when the user converts, because the list command does not read the file. A refusal then shows next to the control (UI-1).

While the path exists (`NotesLogFound` or `NotesLogBlocked`), the server refuses `add_comment`, `set_thread_state` and `attach_resource` for the workspace, with a message that names the file and the `Convert` control. Each of these commands makes new identifiers (an event identifier at least). The identifier source starts after the largest identifier of the logs that it reads, and it does not read the old log. So a write before the conversion could make an identifier that a line of the old log already has. Blocking the writes is simpler and safer than a second reader of the old file only for its identifiers. `list_workspace_comments` and `read_document_text` continue.

Alternative: a `Bool` field. Rejected by the coding standards (no primitive obsession), and it cannot express a path that blocks the writes but cannot be converted.

### CONV-1. `convert_notes_log` appends what is missing, then removes the same file

Ben activates `Convert`. The UI sends `convert_notes_log` with the `WorkspaceRef`. The server takes the write lock of the workspace, the same lock as `add_comment`, so no other write of Mission Control runs at the same time.

#### Conversion sequence

```mermaid
sequenceDiagram
    participant UI
    participant Server
    participant Disk as .mission-control/
    UI->>Server: convert_notes_log(workspace)
    Server->>Disk: check path kinds (no links)
    Server->>Disk: read notes.jsonl bytes (limit 16 MiB)
    alt refusal (see the table)
        Server-->>UI: refusal message, nothing written
    else
        Server->>Server: decode strict UTF-8, map each line (pure)
        Server->>Disk: read comments.jsonl
        Server->>Server: drop mapped lines that comments.jsonl already has
        Server->>Disk: add *.jsonl line to .gitattributes if absent
        Server->>Disk: append the other mapped lines to comments.jsonl
        Server->>Disk: read notes.jsonl bytes again
        alt bytes are the same
            Server->>Disk: remove notes.jsonl
        else bytes changed
            Server->>Server: keep notes.jsonl, add a problem
        end
        Server-->>UI: WorkspaceComments
    end
```

The steps in words:

1. Check the kinds of `.mission-control`, `notes.jsonl`, `comments.jsonl`, `resources.jsonl` and `.gitattributes` without following links, with the rules of the other logs. `notes.jsonl` must be a regular file.
2. Read the bytes of `notes.jsonl` with the 16 MiB read limit.
3. Decode the bytes as strict UTF-8. The lossy decoder of the other logs is not used here, because a replacement character would change bytes that the conversion then removes. Remove one byte order mark at the start.
4. Split the text at `LF`, remove one `CR` at the end of each line, and skip the empty lines. An unterminated last line is a line like the others. (The v0.9.0 reader skipped it, but no v0.9.0 writer leaves one: `append_text` writes a line feed after each line. So such a line is the remains of a stopped write. If it is complete JSON, it is kept as the event; if not, the reader reports it, see the scenario of a truncated line.)
5. Map each line with `convert_notes_line` (CONV-2).
6. Read `comments.jsonl` with the same limit, and drop each mapped line that is already a complete line of it (a line with a line feed after it; equal text after the removal of a `CR`). An unterminated last line does not count, because the reader skips it.
7. Refuse when the append would make `comments.jsonl` larger than 16 MiB. Nothing is written.
8. Add the `*.jsonl` line to `.gitattributes`, then append the lines that are left, in file order, with the `append_text` rule (a line feed first when the log does not end with one).
9. Read the bytes of `notes.jsonl` again, with the same non-following check. Remove the file only when the bytes are the same as in step 2. If they changed (for example, Git checked out another branch), keep the file and add a problem that says to convert again. The check makes the time short in which another program can append and lose its line, but it cannot close it (see Limits).
10. Read `comments.jsonl` and `resources.jsonl`, and return `WorkspaceComments`.

#### Refusals

| Condition | Checked in | Files changed |
| --- | --- | --- |
| No `notes.jsonl` | step 1 | none |
| A metadata path of a kind that the path-kind rules do not allow, also a link or a junction at `notes.jsonl` | step 1 | none |
| `notes.jsonl` larger than 16 MiB | step 2 | none |
| `notes.jsonl` is not valid UTF-8 | step 3 | none |
| `comments.jsonl` larger than 16 MiB, or the append would make it larger | steps 6, 7 | none |
| A read or a write fails | any step | the steps before it (see Recovery) |

#### Recovery

Each step can stop, for example when the server stops or a disk is full. The steps keep `notes.jsonl` until the last step, so each stop leaves the old file and the `Convert` control. A second conversion starts again at step 1:

- A stop before step 8 changed only `.gitattributes`, which the next write would also change.
- A stop after step 8 left all lines in `comments.jsonl`. Step 6 drops all of them, so the retry appends nothing and removes the old file. The log does not get larger with each retry, so a retry cannot pass the size limit because of the earlier attempt.
- A stop in step 8 can leave an incomplete last line in `comments.jsonl`. The retry appends a line feed first and then the lines that are not complete lines of the log, so each line is there once as a complete line. An incomplete line becomes a damaged line that the reader reports. A complete event that had no line feed becomes a complete line, and its copy from the retry reads as the same event with no problem. This is the same result as a stopped `add_comment`.
- The bytes of an incomplete last line count toward the size limit. If they make the retry pass 16 MiB, the retry is refused (see Limits).

The server does not flush the files to the disk with `fsync`, the same as the other appends. After a power loss, the recovery above applies to what the disk kept.

The conversion writes no `ResourceBound` repairs and makes no new identifiers. It is not a write command in the sense of the binding repair rule: it does not plan or append pending repairs or new fingerprints. The bindings in `resources.jsonl` do not change, because they name resources (`urn:mc:res:`), not comments. After the conversion, the identifier source reads `comments.jsonl`, so it starts after the largest converted identifier. A test with a fixed clock checks that the next `add_comment` makes a larger identifier.

The removal in step 9 acts on the path that steps 1 and 9 checked. If the path becomes a link between the check and the removal, the removal acts on the link itself, not on its target. This is the same limit that the other metadata paths have.

#### Limits

These limits are accepted. The adversarial re-check showed each of them with a test, and each needs a second program or a log near 16 MiB:

- **An append by another program at the time of the removal.** The workspace lock stops only writes of the same Mission Control server. A program that appends to `notes.jsonl` after the read of step 9 and before the removal loses its line. Mission Control cannot lock a file against other programs on each system. The only program that appends to `notes.jsonl` is a v0.9.0 server, and the user replaced it. The release notes say: stop each older Mission Control before you convert.
- **A log near the size limit.** The mapping makes a line about 9 bytes longer. An old log near 16 MiB can be too large to convert, and a stop during the append near the limit can make the retry too large. The server refuses with a message that names the file and the limit, and changes no file. The user must make the log smaller by hand. This is the rule of the other logs: a log larger than 16 MiB is not read.

### CONV-2. A pure line mapping in `moonrockz/resource`

The mapping of one line is a pure function in `pkgs/resource`: `convert_notes_line : String -> String`. It is in the resource module, not in the server core, because the comment log reader also uses it (CONV-3).

For each line:

1. Parse the line as JSON. If it is not an object with exactly one key `NoteAdded` or `ThreadStateSet` whose value is an object, return the line unchanged.
2. For `NoteAdded`, rename the key to `CommentAdded` and the field `note` to `comment`. Do this only when the event has an object field `note` and no field `comment`. Otherwise return the line unchanged: a `NoteAdded` with no `note` object is damaged, and a `comment` field next to `note` (an extension that the old decoder ignored) would collide with the new name. The reader then reports the line as an unknown event, so the text stays for a person to repair.
3. Change the prefix `urn:mc:note:` to `urn:mc:comment:` in the string `comment.id`, in a string `comment.target` (the target of a reply), and in the string `thread`. The ULID text does not change. No other value changes, so `urn:mc:note:` in the body text stays.
4. If steps 2 and 3 changed nothing (a line that is already in the new format), return the line unchanged. Otherwise write the edited JSON object as one line.

The edit acts on the JSON value, not on the typed event. So each field stays, also a field that the typed event does not keep, for example a `FragmentSelector` in a selector array. The order of the keys stays. The spelling of a value can change (for example an escaped character becomes the character), but not the value.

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

A damaged line, or a line with a key that the old reader skipped, comes back unchanged. The reader then reports it as a problem, as it did in v0.9.0, so the conversion loses no byte that it cannot read. Property laws check that:

- the mapped JSON of a v0.9.0 line equals the old JSON with only the three renames;
- each other line comes back unchanged;
- the mapping of a mapped line is the mapped line;
- `urn:mc:note:` in the body text does not change.

Alternative: rename the text with string replacement. Rejected, because `urn:mc:note:` can be in the body text of a comment, and a replacement there changes what a person wrote. Alternative: decode the line and write the canonical line of the typed event. Rejected by the adversarial review, because the canonical line drops fields that the typed event does not keep.

### CONV-3. The comment log reader accepts a v0.9.0 line

Branch A converts. Branch B, still on v0.9.0, appends Ben's reply to `notes.jsonl`. Git can merge these two branches in two ways:

- It sees a modify/delete conflict on `notes.jsonl`. The user keeps the file of branch B. The problem and the `Convert` control show again. A second conversion appends only the lines that `comments.jsonl` does not have (CONV-1 step 6).
- It sees a rename of `notes.jsonl` to `comments.jsonl` (when most lines are equal, for example lines that the mapping did not change), and merges branch B's new line into `comments.jsonl` with no conflict. The line is a raw `NoteAdded` line in `comments.jsonl`.

For the second case, the comment log reader maps each line with `convert_notes_line` before it decodes the line. So Ben's raw reply reads as his comment, with no problem. If a raw line and its converted line are both in the log, they decode to equal events, and the reader keeps one, with no problem. This is the only place where the reader knows the old names. The writer never writes them.

Acceptance tests in `tests/resource-acceptance` make both merges with real Git: one with a modify/delete conflict and one that Git merges as a rename. Each ends with the threads of both branches, each once. The re-check ran both merges with Git 2.56: the first gave `CONFLICT (modify/delete)`, and the second gave a rename (`R079`) with the raw line in `comments.jsonl`.

Two limits come from the union merge of v0.9.0, not from this change, and stay:

- Two servers on two branches can make the same event identifier when both clocks are at or before the largest identifier of the shared log. The reader keeps one of the two events and reports one problem for that identifier (the rule of v0.9.0). So "each once" holds only for events with different identifiers.
- A union merge can make a log larger than 16 MiB, also from two logs that are each smaller. A rename merge after a conversion keeps the converted lines and the raw lines of the base, so the log can be about twice as large. The server then reports that the log is too large, as for each log larger than 16 MiB. Comment logs are small in practice (a thread is a few hundred bytes).

Alternative: report a raw line as a problem with its own `Convert`. Rejected, because the log is append-only, so a converted copy cannot replace the raw line, and the problem would stay for all time.

### UI-1. The inspector takes a list of panels

`PerspectiveView.inspector` becomes `ReadOnlyArray[DockPanel]`. An empty list means no inspector. The Knowledge Base reader gives `[Links, Comments]`. Each Review document view gives `[Metadata, Comments]`. The Review landing page and the `Comments` surface give the panels that they give now.

The inspector slot shows one tab for each panel when it has more than one. It uses the tab style that the slot uses now for two roles in one slot. When the inspector role shares a slot with another role, the slot shows a tab for each panel of each role. A tab is keyed by its role and its panel id, so two roles can have a panel with the same id. The id of a tab element becomes `dock-tab-<slot>-<role>-<panel id>`.

The model keeps the selected panel id of the inspector role for each perspective, in memory. When the perspective draws, the UI selects the panel of the inspector role with that id. If no panel has that id, it selects the first panel. So `Comments` stays selected when Ben follows a link to the next document, and it is not saved in `PanelDockConfig`.

The `Comments` panel has the id `comments`, a new `message-square` icon in `apps/web/assets/svg/icons/` (no icon there fits now), the label `Comments`, and the count of `Open` threads of the open document as the badge in its tab header (an empty badge for zero). Its content is the comments section without its own `h3` heading, because the tab names it.

Clicking a mark or a pin sends a message that selects the inspector role in its slot (also when the slot shares tabs with another role), selects the panel `comments`, opens the slot when it is collapsed, and then shows the thread as in v0.9.0. A test docks the inspector in a collapsed slot that it shares with the `Project` role. The add-comment control of a Source selection does not change the tab, because the composer opens in the document (UI-3).

The `Convert` control is in the `Comments` tab and in the `Comments` surface of Review, next to the problem for the old log. A refusal of `convert_notes_log` shows its message next to the control, and the control stays.

Alternative: a new `DockPanelRole::Comments` that the user can move to any slot. Rejected for now. It changes `PanelDockConfig`, which is saved on disk, and the user asked for a tab, not a new slot.

### UI-2. The Knowledge Base Structured mode reuses the shared renderer

`KbReadMode` gets `KbStructured`, first in the order of the switch and the default of a new model. The reader shows `@ui.render_md_structured(doc.body_lines, …)` with the same word wrap, copy, diagram zoom and overlay handlers that `Preview` uses. `body_lines` has no frontmatter, so the cards do not show it. The mockup Knowledge Base reader also gets the mode, with the same renderer over its sample lines, because the switch uses the same type.

`Structured` has no range selection, the same as `Preview`. It has the marks and pins of UI-4 and the add-comment controls of UI-3.

### UI-3. Inline composers with their own drafts

Ben wants to comment without a trip to the inspector. Two composers open in the document:

- **Source mode.** The add-comment control of a selection opens a composer as a row below the last selected line. The row is not a source line. It has no `data-line` attribute and no `moonbit-line` class, so the selection helper (`apps/web/browser/selection.mbt`) finds no line for a boundary inside it, and the offsets of a selection on another line do not change: each offset counts from the start of its own `[data-line]` element. When the view skips lines, `source_kept_lines` keeps the line of the composer and its context, through the parameter that now keeps the line of the add-comment control. The composer shows the quote, a text input, `Cancel` and `Add comment`. It sends `add_comment` with the `Range` target.
- **Structured mode.** Each section card, and in Review each requirement card, gets a small add-comment control in its header. It opens the composer at the end of that card. It sends `add_comment` with the `Document` target. A comment on a card is a comment on the whole document, because the text of a rendered card has no source offsets. The task list of a `tasks.md` has no cards, so it has no inline control. The `Comments` tab form stays for it.

v0.9.0 has one `draft : String` for the document form and the range form, and `draft_range` decides the target. `NewThreadWrite` keeps only the sent text. This change separates them:

- `CommentRangeDraft` gets its own `text`. The range composer edits it. The document draft (`draft`) is only for a comment on the whole document. The Structured composer and the `Comments` tab form both edit it, so the text that Ben types in a card is also in the tab form.
- The model has one place for the open composer: `InlineComposer` with the cases `NoComposer`, `RangeComposer` and `CardComposer(card id)`. Opening a composer on another card moves it with its text. Opening the range composer closes a card composer, and the reverse; each keeps its draft.
- Each draft has a revision number. The UI makes it larger at each edit, at `Cancel` and when it opens a composer. `NewThreadWrite` keeps the workspace, the document, the target and the revision that it sent. When the reply comes, the UI clears and closes the draft and composer of that target only when the draft still has the sent revision. So a draft that changed while the server saved it stays, also when the user cancelled, opened the composer again and typed the same text, or changed only white space. This makes the rule of the v0.9.0 fix exact.
- A refusal shows the message of the server in the composer when the composer of that target is still open with the sent revision, and keeps it open with its text. Otherwise (the user cancelled, moved the composer, or opened another document), the message shows in the `Comments` tab with the problems, and no composer opens or changes. The failure message of the write carries the write, so the reducer knows its target. `Cancel` closes the composer, clears the text of its draft, and calls no command.

The range form leaves the `Comments` tab, because the composer replaces it. The tab keeps the form for a comment on the whole document, the reply forms and the thread controls.

Alternative: show each thread inline under its line as well. Rejected for this change: the inserted rows would need the same offset rules in more places, and the `Comments` tab already lists the threads.

### UI-4. Marks in Structured and Preview come from block line spans

Ben reads the proposal in Preview. Ana's range thread quotes `` `commenting` `` on line 6. He wants to click the text and see her thread.

The Markdown renderer (`apps/web/ui/markdown_view.mbt`) is our own pure parser. Its `MdBlock` values do not know their source lines now. The parser gets a line span for each block: the first and the last index in the lines that it parses. This is a small change, because the parser already walks the lines by index.

The UI then maps each thread in five pure steps:

1. **Same text.** The rendered lines and the anchor text come from two loads: the document of the perspective and `read_document_text`. The UI loads `read_document_text` for an in-workspace document in each mode, not only in Source (the state already loads it in each mode when the open document has a range thread). The UI compares the rendered lines with the lines of that text, after the frontmatter offset of step 3. If they are not equal (the file changed between the two loads), Structured and Preview show no marks and no pins until the next load. If the server refuses the text, no mode has marks. In both cases the `Comments` tab still lists the threads.
2. **Anchor.** `anchor` gives the code-point range of the quote in the document text.
3. **Line.** The start of the range becomes a line index of the document text. The Knowledge Base renders `body_lines`, which has no frontmatter, so the UI subtracts the count of frontmatter lines (the lines of `source_lines` before the first line of `body_lines`). Review renders `source_lines`, so its offset is 0. A test checks this offset with a document that has frontmatter, because it is the step that is easiest to get wrong.
4. **Block.** The block whose span holds that line gets the thread. In Structured, the title of a section card is drawn apart from the blocks of the card, so a thread that starts on a title line gets a pin on the card title. A thread whose start line is in no rendered Markdown block and no card title gets no mark. This applies to the EARS requirement cards and the task list in Review, which are drawn from parsed data and not from lines.
5. **Highlight or pin.** The UI parses the quote with the inline parser and joins its text, so `` `commenting` `` becomes `commenting` and `**full COGS**` becomes `full COGS`. When that plain text occurs exactly once in the joined text of the block, the renderer highlights it. The match can cross inline elements, for example from plain text into bold text. Then each text piece in the match gets its own `mark` element with the same thread id. In all other cases (no match, more than one match, a quote across two list items, or a card title), the block gets one pin in its margin. The pin counts the threads of the block that have no highlight. A click on the pin opens the first of them.

A click on a highlight or a pin sends the same message as a Source mark click (UI-1). Structured and Preview still have no range selection. A new range comment comes only from Source, because the offsets of rendered text are not source offsets.

Alternative: map rendered text back to source offsets, so that each quote is highlighted at its exact place. Rejected: the renderer would need a source position for each inline node, and the pin already covers the cases where a plain-text match fails.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A v0.9.0 client or server meets this version. The command names and the reply type differ, so the calls fail. | The CLI, the server and the web UI ship together in one bundle, so a user does not mix them. The release notes mark the change as breaking (`feat!:` and a `BREAKING CHANGE:` footer, which `scripts/release.mbtx` reads). |
| A Git merge of a converting branch with a v0.9.0 branch. | CONV-3: a conflict brings back the `Convert` control, and a clean rename merge leaves raw lines that the reader accepts. Acceptance tests cover both. Equal identifiers from two branches and a merged log larger than 16 MiB keep the v0.9.0 rules (CONV-3). |
| Another program appends to `notes.jsonl` during the conversion. | The check before the removal makes the time short. The release notes say to stop each older Mission Control before the conversion (CONV-1 Limits). |
| The writes are refused until the user converts. | The refusal names the file and the control. The conversion is one click, and the list and the text commands continue. |
| A repository has a file at `.mission-control/notes.jsonl` that is not a v0.9.0 log. | The conversion copies each line it cannot map, so no text is lost, and the reader reports the lines as problems. A file that is not UTF-8 is refused, not changed. |
| The comment log reader knows the old names (CONV-3). | It is one pure function with property laws. The writer never writes the old names. |
| The rename touches many files in five modules, and a missed name leaves the old word. | NAME-1 puts the rename in its own task group. The group ends with a search for `note` that lists each match that is left and its reason. |
| Three scenario titles in `contracts/commands` and `resource/identity` keep the word "notes", because OpenSpec keeps the scenario titles of a modified requirement. | Their text uses the new names. A later change can rename the titles. |

## Migration Plan

1. Release the change as v0.10.0. The commit of the rename has a `BREAKING CHANGE:` footer, so the release notes mark it. The changelog highlights say that notes are now comments, and that a workspace with `.mission-control/notes.jsonl` shows a `Convert` control and refuses new comments until it is converted.
2. A user opens a workspace with an old log and activates `Convert` once, then commits the new `comments.jsonl` and the removal of `notes.jsonl`.
3. Rollback: v0.9.0 cannot read `comments.jsonl`. A user who goes back to v0.9.0 must restore `notes.jsonl` from Git. The conversion does not change the old file before it removes it, so Git has the original. A folder workspace without Git has no copy; the release notes say this.
