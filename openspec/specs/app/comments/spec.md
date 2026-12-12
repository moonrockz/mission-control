# app/comments Specification

## Purpose

Provides workspace-scoped document and text-range comments in the Mission Control server and web UI, persisted in `.mission-control/comments.jsonl` and `.mission-control/resources.jsonl` inside the workspace tree so comments travel with the Git branch and stay attached after documents move or change.

Example: Ana selects a sentence in `openspec/changes/add-thing/proposal.md` in Source mode and asks "Is this floor too strict?". Ben replies and resolves the thread. A different part of the proposal is edited, and the change is archived to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`. The acceptance test verifies that `anchor` locates the sentence in the archived file, and the web UI shows Ana's resolved thread on the archived proposal in the `Comments` surface of Review with the quote that the comment keeps.

## Requirements

### Requirement: Workspace comments server commands
The server SHALL serve `list_workspace_comments`, `read_document_text`, `add_comment`, `set_thread_state`, `attach_resource`, and `convert_notes_log`. WHEN a command other than `read_document_text` succeeds, the server SHALL return `WorkspaceComments` (bound documents with threads and range selectors, detached resources with optional last path and candidates, and problems), omitting threadless resources. WHEN `list_workspace_comments` runs, the server SHALL write nothing.

#### Scenario: Listing comments after an edited archive requires no writes
- **WHEN** Ana's range thread is on `openspec/changes/add-thing/proposal.md`, another part of the proposal is edited, the folder moves to `openspec/changes/archive/2026-12-06-add-thing/`, and a client calls `list_workspace_comments`
- **THEN** the server returns Ana's thread bound to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with its range selectors and modifies neither `.mission-control/resources.jsonl` nor `.mission-control/comments.jsonl`

#### Scenario: Resource without threads is omitted from reply
- **WHEN** `.mission-control/resources.jsonl` contains a `ResourceBound` for `urn:mc:res:01jf2k00000000000000000001` and `.mission-control/comments.jsonl` has no thread for that resource
- **THEN** `list_workspace_comments` omits `urn:mc:res:01jf2k00000000000000000001` from the reply

### Requirement: Document file size limit and UTF-8 decoding
WHEN the server reads a workspace document for `read_document_text`, binding, or range selector creation, the server SHALL enforce a 2 MiB maximum file size and SHALL decode bytes as UTF-8, replacing each invalid byte sequence with `U+FFFD`, before passing text to `document_text` and fingerprinting.

#### Scenario: Invalid UTF-8 bytes decode as replacement characters before normalization
- **WHEN** a workspace file `openspec/changes/add-thing/proposal.md` of at most 2 MiB starts with a UTF-8 byte order mark, uses `CRLF` endings, and contains an invalid UTF-8 byte sequence, and a client calls `read_document_text`
- **THEN** the server replaces invalid bytes with `U+FFFD` before applying `document_text` and computing the `fnv1a64:` fingerprint

### Requirement: Read-only document text command
WHEN `read_document_text` names a valid workspace file of at most 2 MiB with exact folder-listing spelling, the server SHALL return a `DocumentText` reply with fields `text` (from `document_text`) and `fingerprint` (`fnv1a64:`) without writing any file. WHEN `read_document_text` names a non-workspace path, wrong path spelling, or a file larger than 2 MiB, the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: read_document_text returns DocumentText without writing
- **WHEN** a client calls `read_document_text` for `openspec/changes/add-thing/proposal.md`
- **THEN** the server returns a `DocumentText` with `text` from `document_text` and `fingerprint` in `fnv1a64:` form, and writes no file

#### Scenario: read_document_text refuses non-workspace paths, wrong spelling, and oversized files
- **WHEN** a client calls `read_document_text` with a path outside the workspace tree, with `openspec/changes/add-thing/Proposal.md` when the folder listing has `proposal.md`, or with a workspace file larger than 2 MiB
- **THEN** the server refuses each call with a message and writes nothing

### Requirement: Deferred binding repairs, log write order, and identifier seeding
The server SHALL use one identifier source for all workspaces. WHEN a write command runs, the server SHALL take the last identifier from its memory and the event, comment, and resource identifiers of both workspace logs, SHALL append pending `ResourceBound` repairs and new fingerprints, and SHALL append to `.mission-control/resources.jsonl` before `.mission-control/comments.jsonl`.

#### Scenario: First range comment writes resources log before comments log
- **WHEN** a client calls `add_comment` with target `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}` and text `"Is this floor too strict?"`
- **THEN** the server appends `ResourceBound` to `.mission-control/resources.jsonl` first, appends `CommentAdded` with generated `TextQuoteSelector` and `TextPositionSelector` to `.mission-control/comments.jsonl` second, and returns `WorkspaceComments` containing the new `Open` thread

#### Scenario: set_thread_state and attach_resource flush pending binding repairs and new fingerprints
- **WHEN** resource `urn:mc:res:01jf2k00000000000000000001` has a pending move repair to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` or a pending new fingerprint and a client calls `set_thread_state` or `attach_resource` in that workspace
- **THEN** the server appends the pending `ResourceBound` event to `.mission-control/resources.jsonl` before appending to `.mission-control/comments.jsonl`

#### Scenario: Shared identifier source seeds from event, comment, and resource identifiers of both logs
- **WHEN** `.mission-control/resources.jsonl` contains resource identifier `urn:mc:res:01jf2p00000000000000000005` larger than all event and comment identifiers in both logs and write commands run across workspace A and workspace B on the same server
- **THEN** the server seeds its one identifier source from the event, comment, and resource identifiers of both logs and generates strictly increasing identifiers across both workspaces after `01jf2p00000000000000000005`

### Requirement: Range selector creation and bindingless threads
WHEN `add_comment` targets a `Range`, the server SHALL generate both selectors from `document_text`. WHEN a thread's resource has no binding, the server SHALL return it as a detached resource without a last path with a problem. WHEN `attach_resource` runs, the server SHALL accept any detached resource (including one without a binding) and SHALL write unselected candidates to `excluded`.

#### Scenario: Thread whose resource has no binding appears as detached without last path
- **WHEN** `.mission-control/comments.jsonl` has a thread for `urn:mc:res:01jf2k00000000000000000001` and `.mission-control/resources.jsonl` has no binding for it
- **THEN** `list_workspace_comments` returns that thread as a detached resource with no last path and a problem, and `attach_resource` accepts it and binds it to the selected workspace file

#### Scenario: Attaching a detached resource records unselected candidates as excluded
- **WHEN** a detached resource has candidates `openspec/changes/add-thing/proposal.md` and `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, and a client calls `attach_resource` with `openspec/changes/add-thing/proposal.md`
- **THEN** the server appends a `ResourceBound` for `openspec/changes/add-thing/proposal.md` with `excluded` containing `openspec/changes/archive/2026-12-06-add-thing/proposal.md`

### Requirement: Refusals for add_comment
WHEN `add_comment` names a non-workspace file, wrong folder-listing spelling, a `Document` or `Range` file over 2 MiB, body text that has only white space or more than 16384 bytes in UTF-8, a `Reply` not in a thread, an empty, out-of-bounds, or over-4096-code-point `Range`, an `exact` mismatch against `document_text`, or encounters an identifier source error, the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: Wrong path case spelling refused on every platform
- **WHEN** the file on disk is `openspec/changes/add-thing/proposal.md` and a client calls `add_comment` with path `openspec/changes/add-thing/Proposal.md`
- **THEN** the server refuses the command and writes nothing

#### Scenario: File larger than 2 MiB refused for Document and Range targets
- **WHEN** a client calls `add_comment` with a `Document` target or a `Range` target naming a workspace file larger than 2 MiB
- **THEN** the server refuses the command and writes nothing

#### Scenario: Stale range exact mismatch refused
- **WHEN** a client calls `add_comment` with `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}` after the file text at `412..432` changed to `"SHALL be at least 85"`
- **THEN** the server refuses the command and writes nothing

#### Scenario: Invalid range bounds refused
- **WHEN** a client calls `add_comment` with an empty `Range`, an out-of-bounds `Range`, or a `Range` of 4097 code points
- **THEN** the server refuses the command and writes nothing

#### Scenario: Invalid body text or reply not in a thread refused
- **WHEN** a client calls `add_comment` with `""`, with `"   \t\n "`, with a 16385-byte UTF-8 string, or with `{"Reply":{"comment":"urn:mc:comment:01jf2m00000000000000000099"}}` where that comment is not in a thread
- **THEN** the server refuses the command and writes nothing

### Requirement: Refusals for set_thread_state
WHEN `set_thread_state` names an identifier that is not the first comment of a thread or encounters an identifier source error (out-of-range clock time or overflow), the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: set_thread_state refused for a reply or unknown identifier
- **WHEN** a client calls `set_thread_state` with Ben's reply identifier instead of Ana's first comment identifier
- **THEN** the server refuses the command and writes nothing

### Requirement: Refusals for attach_resource
WHEN `attach_resource` names a resource absent from the logs, a resource that is not detached, a path that is not a workspace file or whose spelling differs from the folder listing, a file larger than 2 MiB, or encounters an identifier source error (out-of-range clock time or overflow), the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: attach_resource refused for unknown, bound, or missing-file inputs
- **WHEN** a client calls `attach_resource` with a resource absent from the logs, a resource already bound to a file, or a path that is not an existing file in the workspace tree
- **THEN** the server refuses the command and writes nothing

#### Scenario: attach_resource refused for wrong path spelling or oversized file
- **WHEN** a client calls `attach_resource` with `openspec/changes/add-thing/Proposal.md` when the file on disk is `proposal.md`, or with a workspace file larger than 2 MiB
- **THEN** the server refuses the command and writes nothing

### Requirement: Bounded workspace search and spelling checks for moved files
The server SHALL treat a file as present at `L` only when its folder listing matches `L`'s spelling. WHEN `L` is missing, the server SHALL search files with `L`'s extension (skipping bundle exclusions, dot-folders, link entries without following links, and files over 2 MiB) up to 32 levels, 8192 folders, and 4096 files. IF a limit stops the search, THEN the server SHALL record a problem and SHALL detach needing resources.

#### Scenario: Search does not run when all bound paths exist with matching spelling
- **WHEN** every bound resource's file exists at its last path with the exact folder-listing spelling and a client calls `list_workspace_comments`
- **THEN** the server skips the workspace moved-file search

#### Scenario: Case-only rename runs search and finds the new spelling
- **WHEN** a resource is bound to `docs/Guide.md`, the file is renamed to `docs/guide.md`, and a client calls `list_workspace_comments`
- **THEN** the server treats `docs/Guide.md` as missing on every platform and resolves the resource to `docs/guide.md`

#### Scenario: Search skips dot-folders and files over 2 MiB
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and a copy exists only inside `.hidden/proposal.md` or in a 3 MiB `.md` file
- **THEN** neither file is returned as a candidate and the resource resolves as detached

#### Scenario: Search does not follow links
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and a matching copy is reachable only through a symbolic link or a folder that is a link inside the workspace
- **THEN** the search skips the link entry without following it and does not return it as a candidate

#### Scenario: Search hitting file count limit marks result incomplete and keeps partial candidates
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and the workspace contains more than 4096 matching `.md` files
- **THEN** the search stops at the limit, `WorkspaceComments` contains a problem, and the resource resolves as detached with only the files found before the stop and any non-excluded relocator files of at most 2 MiB as candidates

### Requirement: Git-derived event actor with valid IRI fallback
WHEN the server writes a comment or binding event, the server SHALL set `by` to `human:<email>` from `git config user.email` in that workspace with surrounding white space removed. IF the workspace is not a Git repository, `user.email` is absent, or `human:<email>` is not a valid `Actor` IRI, THEN the server SHALL set `by` to `human:local`.

#### Scenario: Valid Git email produces human actor
- **WHEN** `git config user.email` in the workspace is `ana@example.org` and Ana calls `add_comment`
- **THEN** the appended events carry `"by":"human:ana@example.org"`

#### Scenario: Invalid Git email falls back to local actor
- **WHEN** `git config user.email` in the workspace is `Ana <ana@example.org>` and Ana calls `add_comment`
- **THEN** the appended events carry `"by":"human:local"`

#### Scenario: Non-Git workspace uses local actor
- **WHEN** a workspace folder is not a Git repository and a user calls `add_comment`
- **THEN** the appended events carry `"by":"human:local"`

### Requirement: Union merge and LF line-ending attributes for JSONL logs
WHEN the server writes to workspace comment or binding logs, the server SHALL add the line `*.jsonl text eol=lf merge=union` to `.mission-control/.gitattributes` when that line is absent and SHALL keep every other line in `.mission-control/.gitattributes`.

#### Scenario: First write adds attribute line while keeping existing rules
- **WHEN** `.mission-control/.gitattributes` already contains `*.ttl text eol=lf` and a client calls `add_comment`
- **THEN** `.mission-control/.gitattributes` keeps `*.ttl text eol=lf` and also contains `*.jsonl text eol=lf merge=union`

#### Scenario: Two branches appending comments merge without conflict and keep LF under autocrlf
- **WHEN** a Git repository with `core.autocrlf=true` has `.mission-control/.gitattributes` and branch A and branch B each append a comment to `.mission-control/comments.jsonl`
- **THEN** `git merge` completes with no conflict, `.mission-control/comments.jsonl` keeps `LF` line endings, and `list_workspace_comments` returns the comments from both branches

### Requirement: Workspace real-path containment
The server SHALL resolve the real path of `.mission-control/`, each log, `.mission-control/.gitattributes`, and each command document, and SHALL refuse any path leaving the workspace root. WHEN a command names a linked document or a document below a linked folder whose real path stays in the workspace root, the server SHALL accept it and SHALL bind the path the command names.

#### Scenario: Symbolic link escaping workspace root refused for documents and logs
- **WHEN** a document path named in `add_comment` or `read_document_text` resolves through a link outside the workspace root
- **THEN** the server refuses the command and writes nothing outside the workspace

#### Scenario: Document link inside workspace root accepted and bound under command path
- **WHEN** `docs/alias.md` is a symbolic link to `docs/real.md` (or lies below a folder that is a link) whose real path is in the workspace root and a client calls `add_comment` for `docs/alias.md`
- **THEN** the server accepts the command and records `docs/alias.md` (with folder-listing spelling, not `docs/real.md`) as `location.path` in `ResourceBound`

### Requirement: Non-following path-kind verification for metadata paths
WHEN the server prepares to read, create, or append metadata paths, the server SHALL inspect path kinds without following links and SHALL require `.mission-control/` to be a folder or missing and each log and `.mission-control/.gitattributes` to be a regular file or missing. The server SHALL refuse every other kind (existing or dangling symbolic links, Windows junctions, pipes, sockets, and wrong kinds); hard links outside the workspace are not protected.

#### Scenario: Symbolic link or junction on logs, folder, or gitattributes refused before read or append
- **WHEN** `.mission-control/`, `.mission-control/comments.jsonl`, `.mission-control/resources.jsonl`, or `.mission-control/.gitattributes` is a symbolic link (including a link to a file outside the workspace that does not yet exist) or a Windows junction
- **THEN** the server detects the kind without following links, refuses the command, and creates or modifies no file

#### Scenario: Wrong file kind on logs, folder, or gitattributes refused
- **WHEN** `.mission-control/comments.jsonl` is a folder, pipe, or socket, or `.mission-control/` is a regular file
- **THEN** the server refuses the command and creates or modifies no file

### Requirement: Log read limit and write serialization
IF a log file exceeds 16 MiB, THEN the server SHALL skip reading that file, SHALL report a problem in `WorkspaceComments`, and SHALL refuse all write commands for that workspace. The server SHALL append to the logs of one workspace one command at a time under the assumption of one server process per workspace.

#### Scenario: Log larger than 16 MiB reported and blocks writes
- **WHEN** `.mission-control/comments.jsonl` is larger than 16 MiB
- **THEN** `list_workspace_comments` returns a problem naming the oversized log without reading it, and `add_comment`, `set_thread_state`, and `attach_resource` are refused

#### Scenario: Concurrent writes serialize one command at a time
- **WHEN** two `add_comment` commands run concurrently for the same workspace
- **THEN** both complete with one valid JSONL line per event and no interleaved bytes

### Requirement: Problem for a v0.9.0 notes log
WHEN a path `.mission-control/notes.jsonl` exists in a workspace, the server SHALL add one problem that names it to each `WorkspaceComments` reply, SHALL set `notes_log` to `NotesLogFound` for a regular file and to `NotesLogBlocked` for each other path kind without a refusal of `list_workspace_comments`, and SHALL refuse `add_comment`, `set_thread_state`, and `attach_resource` with a message that names the file. The server SHALL NOT read the file except in `convert_notes_log`.

#### Scenario: Old notes log is reported and not read
- **WHEN** `.mission-control/notes.jsonl` holds Ana's v0.9.0 `NoteAdded` line, `.mission-control/comments.jsonl` does not exist, and a client calls `list_workspace_comments`
- **THEN** the reply has no thread for Ana's note, has `notes_log` `NotesLogFound` and one problem that names `.mission-control/notes.jsonl`, and the server writes nothing

#### Scenario: Writes are refused while the old log exists
- **WHEN** `.mission-control/notes.jsonl` and `.mission-control/comments.jsonl` both exist and a client calls `add_comment`, `set_thread_state`, or `attach_resource`
- **THEN** the server refuses each command with a message that names `.mission-control/notes.jsonl`, and changes no file

#### Scenario: Old log path of another kind blocks writes and has no conversion
- **WHEN** `.mission-control/notes.jsonl` is a folder or a symbolic link and a client calls `list_workspace_comments`
- **THEN** the reply has `notes_log` `NotesLogBlocked` and a problem that tells the user to remove or replace the path, and the server does not follow a link

### Requirement: Conversion of a v0.9.0 notes log
WHEN `convert_notes_log` runs, the server SHALL read `.mission-control/notes.jsonl` as strict UTF-8 without a leading byte order mark, SHALL map each non-empty line with `convert_notes_line`, SHALL append in file order each mapped line that `.mission-control/comments.jsonl` does not already have, and SHALL then remove the old file only when its bytes did not change since the read. The server SHALL append no binding repair and SHALL make no identifier.

#### Scenario: Conversion keeps the identifiers and the thread state
- **WHEN** `.mission-control/notes.jsonl` holds Ana's `NoteAdded` with note `urn:mc:note:01jf2m00000000000000000003` and Ben's `ThreadStateSet` with thread `urn:mc:note:01jf2m00000000000000000003` and state `"Resolved"`, and a client calls `convert_notes_log`
- **THEN** `.mission-control/comments.jsonl` gets a `CommentAdded` line whose `comment.id` is `urn:mc:comment:01jf2m00000000000000000003` and a `ThreadStateSet` line whose `thread` is `urn:mc:comment:01jf2m00000000000000000003`, both with their old `event` identifiers, `.mission-control/notes.jsonl` is removed, `.mission-control/resources.jsonl` does not change, and the reply shows Ana's `Resolved` thread with `notes_log` `NoNotesLog`

#### Scenario: Conversion appends after the lines of an existing comment log
- **WHEN** `.mission-control/comments.jsonl` already holds Ben's `CommentAdded` line and `.mission-control/notes.jsonl` holds Ana's `NoteAdded` line, and a client calls `convert_notes_log`
- **THEN** the bytes of Ben's line do not change, the converted line of Ana is appended after it, and the reply shows both threads

#### Scenario: A line that is not a v0.9.0 event is copied unchanged
- **WHEN** `.mission-control/notes.jsonl` starts with a byte order mark, uses `CRLF` endings, and holds a valid `NoteAdded` line and a truncated final line `{"ThreadStateSet":{"event":"urn:mc:event:01jf2n` with no line feed, and a client calls `convert_notes_log`
- **THEN** `.mission-control/comments.jsonl` gets the converted `CommentAdded` line and the truncated text unchanged as a complete line, both with `LF` endings and no byte order mark, and the reply has the problem that the log reader gives for the damaged line

#### Scenario: A repeated conversion appends nothing that is there
- **WHEN** `.mission-control/comments.jsonl` already holds the converted lines of `.mission-control/notes.jsonl`, because the server stopped before it removed the old file, and a client calls `convert_notes_log`
- **THEN** the server appends no line, removes `.mission-control/notes.jsonl`, and the reply shows each comment once with no problem

#### Scenario: Conversion after a stop during the append
- **WHEN** `.mission-control/comments.jsonl` ends with the first half of a converted line and no line feed, because the server stopped during the append, and a client calls `convert_notes_log`
- **THEN** the server appends a line feed and each converted line that is not complete in the log, removes `.mission-control/notes.jsonl`, and the reply shows each comment once and one problem for the damaged half line

#### Scenario: Old log that changed during the conversion is kept
- **WHEN** another program appends a line to `.mission-control/notes.jsonl` after the server read it and before the removal
- **THEN** the server keeps `.mission-control/notes.jsonl`, the reply has `notes_log` `NotesLogFound` and a problem that says to convert again, and a second conversion appends only the new line

#### Scenario: Identifiers after a conversion are larger than the converted identifiers
- **WHEN** the server converts a log whose largest identifier is `urn:mc:event:01jf2m00000000000000000004`, the clock of the server is fixed at a time before that identifier, and a client then calls `add_comment`
- **THEN** each identifier of the new comment is larger than `01jf2m00000000000000000004`

### Requirement: Refusals for convert_notes_log
IF `convert_notes_log` finds no `.mission-control/notes.jsonl`, finds a metadata path of a kind that the path-kind rules do not allow, finds an old log larger than 16 MiB or not valid UTF-8, or finds that the append would make `.mission-control/comments.jsonl` larger than 16 MiB, THEN the server SHALL refuse the command with a message and SHALL write or remove no file.

#### Scenario: Conversion without an old log is refused
- **WHEN** a workspace has no `.mission-control/notes.jsonl` and a client calls `convert_notes_log`
- **THEN** the server refuses the command and writes nothing

#### Scenario: Conversion of an old log that is a link is refused
- **WHEN** `.mission-control/notes.jsonl` is a symbolic link or a junction and a client calls `convert_notes_log`
- **THEN** the server refuses the command, does not follow the link, and writes or removes no file

#### Scenario: Conversion of an old log that is not UTF-8 is refused
- **WHEN** `.mission-control/notes.jsonl` contains an invalid UTF-8 byte sequence and a client calls `convert_notes_log`
- **THEN** the server refuses the command with a message that names the file, and writes or removes no file

#### Scenario: Conversion that would pass the log limit is refused
- **WHEN** `.mission-control/comments.jsonl` is 16 MiB less 10 bytes and the converted lines are longer than 10 bytes, and a client calls `convert_notes_log`
- **THEN** the server refuses the command, and `.mission-control/comments.jsonl`, `.mission-control/notes.jsonl`, and `.mission-control/.gitattributes` do not change

### Requirement: Git merge of a converted branch
WHEN a Git merge joins a branch that converted `.mission-control/notes.jsonl` with a branch that appended to it, the server SHALL show once each event of both branches that has its own identifier: from the v0.9.0 lines that the merge put into `.mission-control/comments.jsonl`, or after one more `convert_notes_log` when the merge result keeps `.mission-control/notes.jsonl`.

#### Scenario: Modify and delete conflict keeps the old log
- **WHEN** branch A converts the log, branch B appends Ben's `NoteAdded` reply to `.mission-control/notes.jsonl`, Git reports a modify/delete conflict on merge, and the user keeps the file of branch B
- **THEN** the reply has `notes_log` `NotesLogFound`, and after `convert_notes_log` it shows Ana's thread and Ben's reply each once

#### Scenario: Rename merge puts a v0.9.0 line into the comment log
- **WHEN** Git merges branch B into branch A as a rename of `.mission-control/notes.jsonl` to `.mission-control/comments.jsonl` with no conflict, so that Ben's raw `NoteAdded` line is in `.mission-control/comments.jsonl`
- **THEN** `list_workspace_comments` shows Ben's reply in Ana's thread with no problem for that line

### Requirement: Comments inspector tab in the Knowledge Base reader and Review
WHILE a user views a document in the Knowledge Base reader or Review, the UI SHALL show a `Comments` inspector tab next to `Links` or `Metadata` with the threads, states, range quotes, new-comment and reply inputs, resolve and reopen controls, and server problems of that document, and SHALL show no comments in `Links` or `Metadata`. WHILE viewing a mounted document outside the workspace, the tab SHALL state that comments are not available and SHALL show no form.

#### Scenario: Comments tab is next to the Metadata tab of a Review change document
- **WHEN** Ana opens `openspec/changes/add-thing/proposal.md` in Review, selects the `Comments` inspector tab, and submits `"Is this floor too strict?"`, and Ben submits a reply and activates the resolve control
- **THEN** the `Comments` tab calls `add_comment` and `set_thread_state` and displays the resolved thread with both messages, and the change `Metadata` tab shows no comments

#### Scenario: Comments tab is next to the Metadata tab of a main specification
- **WHEN** a user opens a main specification such as `openspec/specs/contracts/commands/spec.md` in Review
- **THEN** the inspector shows the main specifications `Metadata` tab and a `Comments` tab with the same shared comments view

#### Scenario: Comments tab is next to the Links tab of the Knowledge Base reader
- **WHEN** a user opens an in-workspace document in the Knowledge Base reader
- **THEN** the inspector shows a `Links` tab and a `Comments` tab, and the `Links` tab shows only the links of the document and its mount controls

#### Scenario: Mounted document outside workspace tree shows unavailable notice
- **WHEN** a user opens a document from a mount outside the workspace tree in the Knowledge Base reader and selects the `Comments` tab
- **THEN** the `Comments` tab states that comments are not available for the document and renders no comment submission form

#### Scenario: Log read problem is visible in the Comments tab
- **WHEN** the server returns a `WorkspaceComments` reply containing a problem for an unread oversized log
- **THEN** the `Comments` tab displays that problem rather than hiding it behind an empty list

### Requirement: Comments tab label and kept tab selection
WHILE the inspector shows the `Comments` tab, the UI SHALL show the count of open threads of the open document on the tab label. WHEN a user selects an inspector tab, the UI SHALL keep that tab selected when the user opens another document in the same perspective, until the page is closed.

#### Scenario: Tab label counts the open threads of the open document
- **WHEN** `docs/guide.md` has 3 threads, 2 of them `Open`, and a user opens it in the Knowledge Base reader
- **THEN** the label of the `Comments` tab shows `2`

#### Scenario: Selected Comments tab stays selected for the next document
- **WHEN** a user selects the `Comments` tab while reading `docs/guide.md` and then follows a link to `docs/setup.md` in the Knowledge Base reader
- **THEN** the inspector shows the `Comments` tab of `docs/setup.md`

### Requirement: Comments tab Review link and detached resource attachment
WHILE the `Comments` tab is displayed, the UI SHALL include a link to the `Comments` surface of Review showing the total workspace thread count. WHEN the workspace has detached resources, the `Comments` tab SHALL show their count and a control to attach a detached resource to the open document.

#### Scenario: Comments tab links to the Review Comments surface with thread count
- **WHEN** a workspace has 3 threads and a user views `openspec/changes/add-thing/proposal.md`
- **THEN** the `Comments` tab displays a link to the `Comments` surface of Review showing 3 threads

#### Scenario: Detached resource without candidates attaches to the open document from the Comments tab
- **WHEN** the workspace has a detached resource with no candidate files and the user opens `openspec/changes/add-thing/proposal.md` and uses the attach control in the `Comments` tab
- **THEN** the `Comments` tab shows the detached resource count and calls `attach_resource` with that resource and `openspec/changes/add-thing/proposal.md`

### Requirement: Comments surface entry and listing in Review
The UI SHALL provide a `Comments` surface in Review needing no open document and a Review landing page entry showing total threads, open threads, and detached resources, including with no OpenSpec changes or specifications and when loading changes fails. WHILE the `Comments` surface is open, the UI SHALL list workspace documents with comments, detached resources (with last path or unknown-path notice, candidates, and threads), and server problems.

#### Scenario: Review landing page entry shows three counts
- **WHEN** a workspace has 3 threads, 1 open thread, and 1 detached resource and the user opens the Review landing page
- **THEN** the `Comments` entry on the Review landing page displays 3 threads, 1 open thread, and 1 detached resource and opens the `Comments` surface when activated

#### Scenario: Review landing page entry and Comments surface remain available with no changes or specifications
- **WHEN** a workspace has no active OpenSpec changes and no main specifications (such as after archiving its only change) and the user opens Review
- **THEN** the Review landing page still displays the `Comments` entry and opens the `Comments` surface showing the workspace's threads

#### Scenario: Review landing page entry and Comments surface remain available when loading changes fails
- **WHEN** loading OpenSpec changes fails for a workspace and workspace comments load successfully
- **THEN** the Review landing page still displays the `Comments` entry and lets the user open the `Comments` surface

#### Scenario: Detached resource without last path shows unknown-path notice and problems stay visible
- **WHEN** the server returns a detached resource with no last path and a log read problem, and a user opens the `Comments` surface of Review
- **THEN** the surface displays words stating that the resource's path is not known and displays the server problem

### Requirement: Comments surface document links and unopened range quotes
WHILE the `Comments` surface is open, the `Comments` surface SHALL start no document load: the UI SHALL link a path when UI state has the document as openable by Review or Knowledge Base (switching perspective when only Knowledge Base opens it) and SHALL show text otherwise. The UI SHALL show range threads of unopened documents with their quote without running `anchor`.

#### Scenario: Archived OpenSpec proposal appears as plain text with stored quote
- **WHEN** Ana's thread is bound to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` and Ben opens the `Comments` surface of Review with no document open
- **THEN** the surface lists `openspec/changes/archive/2026-12-06-add-thing/proposal.md` as plain text (not a link) and shows Ana's thread with the quote stored in the comment without running `anchor`

#### Scenario: OpenSpec file larger than 1 MiB appears only in the Comments surface
- **WHEN** an OpenSpec file larger than 1 MiB and at most 2 MiB has a thread added by command
- **THEN** Review does not open that file and the `Comments` surface lists its path as plain text with its threads

#### Scenario: Openable Review document appears as a link
- **WHEN** a workspace has a thread on `openspec/changes/add-thing/proposal.md` and a user opens the `Comments` surface of Review
- **THEN** the surface renders `openspec/changes/add-thing/proposal.md` as a link that opens that document in Review

#### Scenario: Knowledge Base-only document appears as a link that switches perspective
- **WHEN** a workspace has a thread on a document that only the Knowledge Base reader can open and a user clicks its path in the `Comments` surface of Review
- **THEN** the UI dispatches a message that switches the perspective to Knowledge Base and selects that document

#### Scenario: Comments surface starts no load of documents and renders paths absent from UI state as text
- **WHEN** a user opens the `Comments` surface of Review while the UI state does not hold `docs/guide.md` as a document that a perspective opens
- **THEN** the `Comments` surface starts no load of documents and renders `docs/guide.md` as text rather than a link

### Requirement: Comments surface inline thread actions and candidate attachment
WHILE the `Comments` surface of Review is open, the UI SHALL support replying and resolving or reopening threads in place without requiring an open document, and WHEN a user selects a candidate file for a detached resource, the UI SHALL call `attach_resource`.

#### Scenario: Replying and changing thread state in place from the Comments surface
- **WHEN** Ben opens the `Comments` surface of Review with no document open and submits a reply and resolves or reopens Ana's thread on `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the UI calls `add_comment` with a `Reply` target and `set_thread_state` without opening the document

#### Scenario: Detached resource with candidate file attaches from the Review Comments surface
- **WHEN** a detached resource in the `Comments` surface lists last path `openspec/changes/add-thing/proposal.md` and candidate `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, and the user selects that candidate
- **THEN** the UI calls `attach_resource` with that resource and candidate path and moves the thread onto the bound document

### Requirement: Source mode text loading, syntax colors, and line attributes
WHILE viewing a workspace document in Source mode, the UI SHALL render `read_document_text` text with `CmLineTokenizer` colors and line-number attributes for selections and marks. WHEN the server refuses `read_document_text`, the Source view SHALL show the lines that came with the document, with no control for a selection and no mark, and SHALL say that comments on a range are not available for the document.

#### Scenario: Source mode displays read_document_text with syntax colors and matching offsets
- **WHEN** a workspace document starts with a UTF-8 byte order mark and ends with a trailing newline and a user opens it in Source mode
- **THEN** the UI displays the exact text returned by `read_document_text` with `CmLineTokenizer` syntax colors and line-number attributes so selection offsets and marks align with `add_comment`

#### Scenario: Source view falls back to document lines when read_document_text is refused
- **WHEN** a user opens a workspace document in Source mode and the server refuses `read_document_text` (for example, for a file larger than 2 MiB or a file that was removed)
- **THEN** the Source view shows the lines that came with the document, with no control for a selection and no mark, and says that comments on a range are not available for the document

### Requirement: Source mode range selection and thread marks
WHILE viewing an in-workspace document in Source mode, the UI SHALL count selection offsets in UTF-16 code units from the start of the line across every text node before the boundary, SHALL convert positions to Unicode code points in pure code, SHALL offer an add-comment control sending `add_comment` with a `Range` target, SHALL mark anchored threads, SHALL show a thread when its mark is clicked, and SHALL move Source view to the mark when its quote is clicked.

#### Scenario: Selecting text across multiple text nodes adds a range comment and shows a mark
- **WHEN** Ana opens `openspec/changes/add-thing/proposal.md` in Source mode, selects `"SHALL be at least 80"` on a line split into multiple text nodes by syntax colors or marks, activates the add-comment control, and submits `"Is this floor too strict?"` in the inline composer
- **THEN** the selection helper counts UTF-16 code units from the start of the line through each prior text node, the UI calls `add_comment` with the matching Unicode code-point `start`, `end`, and `exact` `"SHALL be at least 80"`, and Source mode marks `"SHALL be at least 80"` in the text

#### Scenario: Clicking a mark and clicking a quote link Source mode and the Comments tab
- **WHEN** a user with the `Links` inspector tab selected clicks the mark for Ana's thread in Source mode and later clicks the quote of Ana's thread in the `Comments` tab
- **THEN** clicking the mark selects the `Comments` tab and brings Ana's thread into view, and clicking the quote moves the Source view to the mark

### Requirement: Inline range comment composer in Source mode
WHEN a user activates the add-comment control of a Source mode selection, the UI SHALL open a composer in the document below the last selected line, with the quote, a text input, `Cancel`, and `Add comment`. WHEN the user submits it, the UI SHALL call `add_comment` with the `Range` target. WHEN the user cancels it, the UI SHALL close it, SHALL clear its text, and SHALL call no command. The composer row SHALL NOT change the offsets of a selection.

#### Scenario: Range comment is written in the document, not in the inspector
- **WHEN** a user reads `docs/guide.md` in Source mode with the `Links` inspector tab selected, selects a sentence on line 6, and activates the add-comment control
- **THEN** a composer opens between line 6 and line 7 with the selected sentence as its quote, and the inspector keeps the `Links` tab

#### Scenario: Refused range comment keeps the composer and its text
- **WHEN** a user submits the inline composer and the server refuses `add_comment` because the text at the range changed
- **THEN** the composer stays open with the typed text and shows the message of the server

#### Scenario: Cancel closes the composer without a command
- **WHEN** a user types in the inline composer and activates `Cancel`
- **THEN** the composer closes, the UI calls no command, and the selection controls show no draft

#### Scenario: Selection offsets after the composer row do not change
- **WHEN** the composer is open below line 6 of `docs/guide.md` in Source mode and the user selects a word on line 9
- **THEN** the selection helper gives the same line and the same offsets as it gives with no composer open

### Requirement: Composer drafts and replies
The UI SHALL keep the text of the range composer apart from the text of the document comment form, and SHALL keep one composer open at a time. WHEN an `add_comment` reply arrives, the UI SHALL clear and close only the draft and composer of the sent target, and only when that draft has the sent revision. WHEN the server refuses the request, the UI SHALL show the message in that composer if it is open with the sent revision, and otherwise in the `Comments` tab.

#### Scenario: A reply clears only the draft that it sent
- **WHEN** a user submits a range comment from the Source composer, switches to Structured mode, and types in the composer of a section card before the reply arrives
- **THEN** the reply closes no card composer and keeps the typed text of the card composer

#### Scenario: A draft that changed during the save stays
- **WHEN** a user submits a document comment from a card composer and types more text in it before the reply arrives
- **THEN** the reply keeps the composer open with the changed text

#### Scenario: Same text typed again after Cancel stays
- **WHEN** a user submits `"Is this step still needed?"` from a card composer, activates `Cancel`, opens the composer again, and types the same text before the reply arrives
- **THEN** the reply keeps the composer open with the typed text

#### Scenario: Refusal after the composer moved
- **WHEN** a user submits a range comment, activates `Cancel` before the reply, and the server refuses the request
- **THEN** the `Comments` tab shows the message of the server, and no composer opens

### Requirement: Inline document comment composer in Structured mode
WHILE the Structured mode of Review or of the Knowledge Base reader shows an in-workspace document, the UI SHALL show an add-comment control on each section card and each requirement card. WHEN a user activates it, the UI SHALL open a composer in that card. WHEN the user submits it, the UI SHALL call `add_comment` with the `Document` target of the open document.

#### Scenario: Document comment from a section card
- **WHEN** a user reads `docs/guide.md` in the Structured mode of the Knowledge Base reader, activates the add-comment control of the `Definition` card, and submits `"Does this formula include returns?"`
- **THEN** the UI calls `add_comment` with `{"Document":{"path":"docs/guide.md"}}`, the composer closes, and the label of the `Comments` tab counts one more open thread

#### Scenario: One composer at a time
- **WHEN** a composer is open in the `Definition` card and the user activates the add-comment control of another card
- **THEN** the composer moves to the other card with the same text, and only one composer is open

#### Scenario: No composer for a mounted document outside the workspace
- **WHEN** a user reads a document from a mount outside the workspace tree in the Structured mode of the Knowledge Base reader
- **THEN** the section cards show no add-comment control

### Requirement: Thread marks select the Comments tab
WHEN a user clicks a thread mark or a comment pin in Source, Structured, or Preview mode, the UI SHALL select the `Comments` inspector tab, also when another inspector tab was selected, SHALL open the inspector when it is collapsed, and SHALL bring the thread into view.

#### Scenario: Clicking a mark opens a collapsed inspector
- **WHEN** a user docked the inspector in a slot that it shares with the `Project` panel, collapsed that slot with the `Project` tab selected, and clicks the mark of Ana's thread in Source mode
- **THEN** the slot opens with the `Comments` tab of the inspector selected and Ana's thread in view

#### Scenario: Clicking a mark in Preview opens the thread
- **WHEN** a user reads `openspec/changes/add-thing/proposal.md` in Review's Preview mode with the `Metadata` tab selected and clicks the highlighted text of Ana's thread
- **THEN** the inspector selects the `Comments` tab and brings Ana's thread into view

### Requirement: Thread marks in Structured and Preview modes
WHILE the Structured or Preview mode shows an in-workspace document whose rendered lines equal the lines that `read_document_text` returned, the UI SHALL mark each anchored range thread in the rendered block or card title that holds the start of its range. WHEN the plain text of the quote occurs exactly once in the rendered text of that block, the UI SHALL highlight that text. Otherwise the UI SHALL show a pin in the margin of the block or title with its count of threads.

#### Scenario: Quote with inline Markdown is highlighted in Preview
- **WHEN** Ana's range thread quotes `` `commenting` `` on a line of a paragraph, and a user opens the document in Preview mode
- **THEN** the rendered paragraph highlights the code text `commenting`, and the highlight is a mark of Ana's thread

#### Scenario: Quote that cannot be matched gets a pin on its block
- **WHEN** a range thread quotes text that starts in one list item and ends in the next, and a user opens the document in Structured mode
- **THEN** the list that holds the start of the range has a pin in its margin that counts 1 thread, and the list has no highlight for that thread

#### Scenario: Two threads in one block share a pin
- **WHEN** two range threads in one paragraph quote the same word, which occurs twice in that paragraph
- **THEN** the paragraph has one pin that counts 2 threads, and clicking the pin brings the first of the threads into view in the `Comments` tab

#### Scenario: Range in a card that is not rendered Markdown has no mark
- **WHEN** a range thread starts in a requirement of `openspec/changes/add-thing/specs/app/thing/spec.md`, and a user opens that spec in Review's Structured mode, which shows the requirement as an EARS requirement card
- **THEN** the requirement card has no mark and no pin, and the `Comments` tab lists the thread with its quote

#### Scenario: Quote in a section title gets a pin on the card title
- **WHEN** a range thread quotes a word of the heading `## Definition` of `docs/guide.md`, and a user opens the document in the Structured mode of the Knowledge Base reader
- **THEN** the title of the `Definition` card has a pin that counts 1 thread

#### Scenario: No marks when the rendered lines are older than the text
- **WHEN** `docs/guide.md` changed on disk after the Knowledge Base loaded it and before `read_document_text` returned, and a user reads it in Preview mode
- **THEN** the rendered document has no mark and no pin, and the `Comments` tab lists its range threads with their quotes

#### Scenario: No marks when the text does not load
- **WHEN** the server refuses `read_document_text` for a document, and a user opens it in Preview mode
- **THEN** the rendered document has no mark and no pin, and the `Comments` tab lists its range threads with their quotes

### Requirement: Reading modes and orphaned range comment display
WHILE a user views a document in the Structured or Preview mode of Review or of the Knowledge Base reader, the UI SHALL display range threads in the `Comments` tab with their quote and SHALL render no range selection control in the document body. IF `anchor` returns `Orphaned` for a range thread of the open document, THEN the `Comments` tab SHALL display its quote with a notice stating that the text changed, and no mode SHALL mark it.

#### Scenario: Structured and Preview modes have no range selection
- **WHEN** Ana views `openspec/changes/add-thing/proposal.md` in Review's Structured or Preview mode, or views an in-workspace document in the Knowledge Base reader's Structured or Preview mode, and selects text
- **THEN** the `Comments` tab shows range threads with their quotes and the rendered document body shows no add-comment control for the selection

#### Scenario: Orphaned range comment states that the text changed
- **WHEN** `"SHALL be at least 80"` is edited to `"SHALL be at least 85"` and the user opens the proposal
- **THEN** the `Comments` tab displays Ana's thread with the quote `"SHALL be at least 80"` and states that the text changed, and no mode shows a mark or pin for it

### Requirement: Convert control for a v0.9.0 notes log
WHILE a `WorkspaceComments` reply has `notes_log` `NotesLogFound`, the `Comments` tab and the `Comments` surface of Review SHALL show the problem for `.mission-control/notes.jsonl` with a `Convert` control. WHEN a user activates the control, the UI SHALL call `convert_notes_log` and SHALL show the reply. IF the server refuses the command, THEN the UI SHALL show the message of the server and SHALL keep the control.

#### Scenario: Convert shows the old notes as comments
- **WHEN** Ben's workspace has `.mission-control/notes.jsonl` with Ana's thread on `docs/guide.md`, Ben opens `docs/guide.md` in the Knowledge Base reader, selects the `Comments` tab, and activates `Convert`
- **THEN** the UI calls `convert_notes_log`, and the `Comments` tab shows Ana's thread and no `Convert` control

#### Scenario: Refused conversion keeps the control
- **WHEN** a user activates `Convert` and the server refuses `convert_notes_log` because `.mission-control/notes.jsonl` is a symbolic link
- **THEN** the UI shows the message of the server and still shows the problem with its `Convert` control

### Requirement: Comment on a reviewed HTML page
WHEN the server accepts a preview comment, the server SHALL persist the item, referring document, page identity, revision, page digest, identities and digests of the displayed local dependencies and any Source anchor with the thread. WHEN the server reads the thread, the server SHALL return that context and distinguish it from a later rendering. The server SHALL keep existing comments without this context readable.

#### Scenario: Changed style sheet after restart
- **WHEN** a reviewer comments on a Source range, the server restarts and only the local style sheet changes
- **THEN** the thread retains the earlier revision, referring document, dependencies and range in history and does not appear as a comment on the new rendering

#### Scenario: Ordinary comment from an earlier release
- **WHEN** the server reads a document comment that has no preview context
- **THEN** the thread keeps its document target and has no inferred preview revision

### Requirement: Stale preview submission
WHEN a reviewer submits a preview comment, the server SHALL verify the selected page and its local dependencies against the authorized snapshot for that comment before writing. IF any reference is stale, unavailable or no longer permitted, THEN the server SHALL refuse the write with a reason and leave both the comment and resource logs unchanged.

#### Scenario: Unchanged quotation with a new style sheet
- **WHEN** only the style sheet changes in a live workspace before the reviewer sends a comment and the selected HTML text still matches
- **THEN** the server refuses the stale submission, writes nothing and the UI keeps the draft for the earlier revision
