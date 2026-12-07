# Proposal

## Why

Reviewers call a remark on a document a comment, and the W3C Web Annotation payload already has the motivation `commenting`. But Mission Control calls these remarks "notes" in the UI, the server commands, the published modules and the file on disk. The two names cause confusion. This confusion is smallest now, a short time after v0.9.0 first released the feature.

Also, the `Notes` section is at the end of the Knowledge Base `Links` panel and of the Review `Metadata` panels. On a long panel, a reviewer must scroll past the other information to find the comments, and can easily miss them. And the Knowledge Base reader has only `Preview` and `Source`, but Review also has `Structured`. The two readers of the same Markdown are not consistent.

Example: Ana opens `docs/guide.md` in the Knowledge Base. The reader opens in `Structured` mode, the same as Review. She selects the `Comments` tab of the inspector, which shows only the comment threads of the guide, and adds the comment "Is this step still needed?". The workspace writes it to `.mission-control/comments.jsonl`. Ben's workspace has a `.mission-control/notes.jsonl` from v0.9.0. His `Comments` tab shows a problem that names the old file, and a `Convert` control. When he clicks it, his old notes show as comments.

## What Changes

- **BREAKING**: The word "note" becomes "comment" at each layer: UI text, web state and views, CSS classes and element identifiers, server commands and replies, contract types, `moonrockz/resource` types, functions and problems, docs, and specs.
- **BREAKING**: Server commands change their names: `list_workspace_notes` becomes `list_workspace_comments`, and `add_note` becomes `add_comment`. The reply `WorkspaceNotes` becomes `WorkspaceComments`. The `Reply` target field `note` becomes `comment`. `read_document_text`, `set_thread_state` and `attach_resource` keep their names.
- **BREAKING**: The format on disk changes. The comment log is `.mission-control/comments.jsonl`. The event key `NoteAdded` becomes `CommentAdded`. The event field `note` becomes `comment`. Comment identifiers use `urn:mc:comment:<ulid>` in place of `urn:mc:note:<ulid>`. `ThreadStateSet`, `.mission-control/resources.jsonl` and the W3C Web Annotation terms do not change.
- New: WHEN `.mission-control/notes.jsonl` exists, the server reports a problem that names it, and refuses the commands that write comments until the user converts the file. A new server command, `convert_notes_log`, appends the converted lines that are not there yet to `.mission-control/comments.jsonl` and then removes the old file. A retry after a stop gives each comment once. The `Comments` tab shows a `Convert` control on that problem. The server does not read the old file for any other purpose.
- New: The comment log reader accepts a v0.9.0 line in `.mission-control/comments.jsonl`, for example after a Git merge with a branch that did not convert. The writer never writes the old names.
- New: The comments of the open document move into their own `Comments` inspector tab in the Knowledge Base reader and in both Review document views. The tab label shows the count of open threads on the document. The `Links` and `Metadata` panels show only their own information again. The inspector can show more than one panel as tabs.
- New: Inline composers add comments in the document. In `Source` mode, the add-comment control of a selection opens a composer below the selected line. In `Structured` mode, each section card (and each requirement card in Review) has an add-comment control that opens a composer in the card for a comment on the whole document. The range form moves out of the `Comments` tab into the Source composer.
- New: Range comments also have marks in `Structured` and `Preview` mode. The rendered text of the quote is highlighted when it can be matched in its paragraph, list or table, and that block gets a pin in its margin when it cannot. A click on a mark or a pin opens the thread in the `Comments` tab, the same as in `Source`.
- New: The Knowledge Base reader gets a `Structured` reading mode. It is the first and default mode, and it shows the document as section cards with diagrams, the same as Review's `Structured` mode for a Markdown document.

## Capabilities

### New Capabilities
- `app/comments`: workspace comments in the server and the web UI. It replaces `app/notes` with the new names, the `Comments` inspector tab, and the conversion of a v0.9.0 `notes.jsonl`.
- `resource/comments`: the comment event log, payload, identifiers, threads, anchoring and stores of `moonrockz/resource`. It replaces `resource/notes` with the new names and the new format on disk.

### Modified Capabilities
- `app/notes`: removed. `app/comments` replaces each requirement.
- `resource/notes`: removed. `resource/comments` replaces each requirement.
- `resource/identity`: the requirements that say "notes" now say "comments", and the store registry is the comment store registry.
- `contracts/commands`: the shared command list and the round-trip scenarios use the new command names, the new types and `convert_notes_log`.
- `app/knowledge-base`: the reader has the `Structured`, `Preview` and `Source` modes with `Structured` as the default, and it has a `Comments` inspector tab next to `Links`.

## Tracking

Beads issues are made when the work starts. `tasks.md` names them.

## Impact

- Published modules, all at the next version (v0.10.0, because the changes break the API):
  - `moonrockz/resource`: the type, function and problem names, and the log format.
  - `moonrockz/mission-control-contracts`: the command names, the wire types and the new command.
  - `moonrockz/mission-control-server`: the handlers, the files, the conversion and the problem.
  - `moonrockz/mission-control-web`: the views, the state, the inspector tabs and the `Structured` mode.
  - `moonrockz/mission-control-cli` and `moonrockz/mission-control-desktop`: they embed the UI bundle and the server.
- Code: `pkgs/resource`, `pkgs/contracts/app`, `pkgs/server` (the `notes*.mbt` files become `comments*.mbt`), `apps/web` (`state`, `ui`, `review`, `knowledge`, `chrome`, `theme`), and the regenerated `apps/web/theme/page_css.generated.mbt` and `pkgs/server/ui/bundle.mbt`.
- Tests: `tests/resource-acceptance` and `tests/resource-laws` (their feature files and steps), `tests/web-laws`, and the unit tests of each package.
- Docs: `README.md`, `docs/guides/web-ui.md`, `docs/guides/product-layout.md`, `pkgs/resource/README.md`, `pkgs/contracts/README.md` and `tests/README.md`. `CHANGELOG.md` keeps its history.

## Out of scope

- The Knowledge Base `Structured` mode does not show the EARS requirement sheet or the task list. Knowledge Base documents do not carry parsed requirements or tasks.
- The selected inspector tab is not kept after the page closes. The saved panel layout (`PanelDockConfig`) does not change.
- Range selection and new range comments stay in `Source` mode only, because rendered text has no source offsets. A highlight in `Structured` or `Preview` is a plain-text match, not an exact source position.
- No other reader of `notes.jsonl` and no compatibility with the old command names. A client of v0.9.0 does not work with a server of this version.
- The archived change `2026-12-07-add-resource-notes` and `CHANGELOG.md` do not change.
- Unrelated uses of the word "note", for example release notes, the OKF concept type `Note`, the Mermaid `note` keyword, and folders that users call `notes`.
