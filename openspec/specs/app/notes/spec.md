# app/notes Specification

## Purpose

Provides workspace-scoped document and text-range notes in the Mission Control server and web UI, persisted in `.mission-control/notes.jsonl` and `.mission-control/resources.jsonl` inside the workspace tree so notes travel with the Git branch and stay attached after documents move or change.

Example: Ana selects a sentence in `openspec/changes/add-thing/proposal.md` in Source mode and asks "Is this floor too strict?". Ben replies and resolves the thread. A different part of the proposal is edited, and the change is archived to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`. The acceptance test verifies that `anchor` locates the sentence in the archived file, and the web UI shows Ana's resolved thread on the archived proposal in the `Notes` surface of Review with the quote that the note keeps.

## Requirements

### Requirement: Workspace notes server commands
The server SHALL serve `list_workspace_notes`, `read_document_text`, `add_note`, `set_thread_state`, and `attach_resource`. WHEN `list_workspace_notes`, `add_note`, `set_thread_state`, or `attach_resource` succeeds, the server SHALL return `WorkspaceNotes` (bound documents with threads and range selectors, detached resources with optional last path and candidates, and problems), omitting threadless resources. WHEN `list_workspace_notes` runs, the server SHALL write nothing.

#### Scenario: Listing notes after an edited archive requires no writes
- **WHEN** Ana's range thread is on `openspec/changes/add-thing/proposal.md`, another part of the proposal is edited, the folder moves to `openspec/changes/archive/2026-12-06-add-thing/`, and a client calls `list_workspace_notes`
- **THEN** the server returns Ana's thread bound to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with its range selectors and modifies neither `.mission-control/resources.jsonl` nor `.mission-control/notes.jsonl`

#### Scenario: Resource without threads is omitted from reply
- **WHEN** `.mission-control/resources.jsonl` contains a `ResourceBound` for `urn:mc:res:01jf2k00000000000000000001` and `.mission-control/notes.jsonl` has no thread for that resource
- **THEN** `list_workspace_notes` omits `urn:mc:res:01jf2k00000000000000000001` from the reply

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
The server SHALL use one identifier source for all workspaces. WHEN a write command runs, the server SHALL take the last identifier from its memory and the event, note, and resource identifiers of both workspace logs, SHALL append pending `ResourceBound` repairs and new fingerprints, and SHALL append to `.mission-control/resources.jsonl` before `.mission-control/notes.jsonl`.

#### Scenario: First range note writes resources log before notes log
- **WHEN** a client calls `add_note` with target `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}` and text `"Is this floor too strict?"`
- **THEN** the server appends `ResourceBound` to `.mission-control/resources.jsonl` first, appends `NoteAdded` with generated `TextQuoteSelector` and `TextPositionSelector` to `.mission-control/notes.jsonl` second, and returns `WorkspaceNotes` containing the new `Open` thread

#### Scenario: set_thread_state and attach_resource flush pending binding repairs and new fingerprints
- **WHEN** resource `urn:mc:res:01jf2k00000000000000000001` has a pending move repair to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` or a pending new fingerprint and a client calls `set_thread_state` or `attach_resource` in that workspace
- **THEN** the server appends the pending `ResourceBound` event to `.mission-control/resources.jsonl` before appending to `.mission-control/notes.jsonl`

#### Scenario: Shared identifier source seeds from event, note, and resource identifiers of both logs
- **WHEN** `.mission-control/resources.jsonl` contains resource identifier `urn:mc:res:01jf2p00000000000000000005` larger than all event and note identifiers in both logs and write commands run across workspace A and workspace B on the same server
- **THEN** the server seeds its one identifier source from the event, note, and resource identifiers of both logs and generates strictly increasing identifiers across both workspaces after `01jf2p00000000000000000005`

### Requirement: Range selector creation and bindingless threads
WHEN `add_note` targets a `Range`, the server SHALL generate both selectors from `document_text`. WHEN a thread's resource has no binding, the server SHALL return it as a detached resource without a last path with a problem. WHEN `attach_resource` runs, the server SHALL accept any detached resource (including one without a binding) and SHALL write unselected candidates to `excluded`.

#### Scenario: Thread whose resource has no binding appears as detached without last path
- **WHEN** `.mission-control/notes.jsonl` has a thread for `urn:mc:res:01jf2k00000000000000000001` and `.mission-control/resources.jsonl` has no binding for it
- **THEN** `list_workspace_notes` returns that thread as a detached resource with no last path and a problem, and `attach_resource` accepts it and binds it to the selected workspace file

#### Scenario: Attaching a detached resource records unselected candidates as excluded
- **WHEN** a detached resource has candidates `openspec/changes/add-thing/proposal.md` and `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, and a client calls `attach_resource` with `openspec/changes/add-thing/proposal.md`
- **THEN** the server appends a `ResourceBound` for `openspec/changes/add-thing/proposal.md` with `excluded` containing `openspec/changes/archive/2026-12-06-add-thing/proposal.md`

### Requirement: Refusals for add_note
WHEN `add_note` names a non-workspace file, wrong folder-listing spelling, a `Document` or `Range` file over 2 MiB, body text that has only white space or more than 16384 bytes in UTF-8, a `Reply` not in a thread, an empty, out-of-bounds, or over-4096-code-point `Range`, an `exact` mismatch against `document_text`, or encounters an identifier source error, the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: Wrong path case spelling refused on every platform
- **WHEN** the file on disk is `openspec/changes/add-thing/proposal.md` and a client calls `add_note` with path `openspec/changes/add-thing/Proposal.md`
- **THEN** the server refuses the command and writes nothing

#### Scenario: File larger than 2 MiB refused for Document and Range targets
- **WHEN** a client calls `add_note` with a `Document` target or a `Range` target naming a workspace file larger than 2 MiB
- **THEN** the server refuses the command and writes nothing

#### Scenario: Stale range exact mismatch refused
- **WHEN** a client calls `add_note` with `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}` after the file text at `412..432` changed to `"SHALL be at least 85"`
- **THEN** the server refuses the command and writes nothing

#### Scenario: Invalid range bounds refused
- **WHEN** a client calls `add_note` with an empty `Range`, an out-of-bounds `Range`, or a `Range` of 4097 code points
- **THEN** the server refuses the command and writes nothing

#### Scenario: Invalid body text or reply not in a thread refused
- **WHEN** a client calls `add_note` with `""`, with `"   \t\n "`, with a 16385-byte UTF-8 string, or with `{"Reply":{"note":"urn:mc:note:01jf2m00000000000000000099"}}` where that note is not in a thread
- **THEN** the server refuses the command and writes nothing

### Requirement: Refusals for set_thread_state
WHEN `set_thread_state` names an identifier that is not the first note of a thread or encounters an identifier source error (out-of-range clock time or overflow), the server SHALL refuse the command with a message and SHALL write nothing.

#### Scenario: set_thread_state refused for a reply or unknown identifier
- **WHEN** a client calls `set_thread_state` with Ben's reply identifier instead of Ana's first note identifier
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
- **WHEN** every bound resource's file exists at its last path with the exact folder-listing spelling and a client calls `list_workspace_notes`
- **THEN** the server skips the workspace moved-file search

#### Scenario: Case-only rename runs search and finds the new spelling
- **WHEN** a resource is bound to `docs/Guide.md`, the file is renamed to `docs/guide.md`, and a client calls `list_workspace_notes`
- **THEN** the server treats `docs/Guide.md` as missing on every platform and resolves the resource to `docs/guide.md`

#### Scenario: Search skips dot-folders and files over 2 MiB
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and a copy exists only inside `.hidden/proposal.md` or in a 3 MiB `.md` file
- **THEN** neither file is returned as a candidate and the resource resolves as detached

#### Scenario: Search does not follow links
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and a matching copy is reachable only through a symbolic link or a folder that is a link inside the workspace
- **THEN** the search skips the link entry without following it and does not return it as a candidate

#### Scenario: Search hitting file count limit marks result incomplete and keeps partial candidates
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing and the workspace contains more than 4096 matching `.md` files
- **THEN** the search stops at the limit, `WorkspaceNotes` contains a problem, and the resource resolves as detached with only the files found before the stop and any non-excluded relocator files of at most 2 MiB as candidates

### Requirement: Git-derived event actor with valid IRI fallback
WHEN the server writes a note or binding event, the server SHALL set `by` to `human:<email>` from `git config user.email` in that workspace with surrounding white space removed. IF the workspace is not a Git repository, `user.email` is absent, or `human:<email>` is not a valid `Actor` IRI, THEN the server SHALL set `by` to `human:local`.

#### Scenario: Valid Git email produces human actor
- **WHEN** `git config user.email` in the workspace is `ana@example.org` and Ana calls `add_note`
- **THEN** the appended events carry `"by":"human:ana@example.org"`

#### Scenario: Invalid Git email falls back to local actor
- **WHEN** `git config user.email` in the workspace is `Ana <ana@example.org>` and Ana calls `add_note`
- **THEN** the appended events carry `"by":"human:local"`

#### Scenario: Non-Git workspace uses local actor
- **WHEN** a workspace folder is not a Git repository and a user calls `add_note`
- **THEN** the appended events carry `"by":"human:local"`

### Requirement: Union merge and LF line-ending attributes for JSONL logs
WHEN the server writes to workspace note or binding logs, the server SHALL add the line `*.jsonl text eol=lf merge=union` to `.mission-control/.gitattributes` when that line is absent and SHALL keep every other line in `.mission-control/.gitattributes`.

#### Scenario: First write adds attribute line while keeping existing rules
- **WHEN** `.mission-control/.gitattributes` already contains `*.ttl text eol=lf` and a client calls `add_note`
- **THEN** `.mission-control/.gitattributes` keeps `*.ttl text eol=lf` and also contains `*.jsonl text eol=lf merge=union`

#### Scenario: Two branches appending notes merge without conflict and keep LF under autocrlf
- **WHEN** a Git repository with `core.autocrlf=true` has `.mission-control/.gitattributes` and branch A and branch B each append a note to `.mission-control/notes.jsonl`
- **THEN** `git merge` completes with no conflict, `.mission-control/notes.jsonl` keeps `LF` line endings, and `list_workspace_notes` returns the notes from both branches

### Requirement: Workspace real-path containment
The server SHALL resolve the real path of `.mission-control/`, each log, `.mission-control/.gitattributes`, and each command document, and SHALL refuse any path leaving the workspace root. WHEN a command names a linked document or a document below a linked folder whose real path stays in the workspace root, the server SHALL accept it and SHALL bind the path the command names.

#### Scenario: Symbolic link escaping workspace root refused for documents and logs
- **WHEN** a document path named in `add_note` or `read_document_text` resolves through a link outside the workspace root
- **THEN** the server refuses the command and writes nothing outside the workspace

#### Scenario: Document link inside workspace root accepted and bound under command path
- **WHEN** `docs/alias.md` is a symbolic link to `docs/real.md` (or lies below a folder that is a link) whose real path is in the workspace root and a client calls `add_note` for `docs/alias.md`
- **THEN** the server accepts the command and records `docs/alias.md` (with folder-listing spelling, not `docs/real.md`) as `location.path` in `ResourceBound`

### Requirement: Non-following path-kind verification for metadata paths
WHEN the server prepares to read, create, or append metadata paths, the server SHALL inspect path kinds without following links and SHALL require `.mission-control/` to be a folder or missing and each log and `.mission-control/.gitattributes` to be a regular file or missing. The server SHALL refuse every other kind (existing or dangling symbolic links, Windows junctions, pipes, sockets, and wrong kinds); hard links outside the workspace are not protected.

#### Scenario: Symbolic link or junction on logs, folder, or gitattributes refused before read or append
- **WHEN** `.mission-control/`, `.mission-control/notes.jsonl`, `.mission-control/resources.jsonl`, or `.mission-control/.gitattributes` is a symbolic link (including a link to a file outside the workspace that does not yet exist) or a Windows junction
- **THEN** the server detects the kind without following links, refuses the command, and creates or modifies no file

#### Scenario: Wrong file kind on logs, folder, or gitattributes refused
- **WHEN** `.mission-control/notes.jsonl` is a folder, pipe, or socket, or `.mission-control/` is a regular file
- **THEN** the server refuses the command and creates or modifies no file

### Requirement: Log read limit and write serialization
IF a log file exceeds 16 MiB, THEN the server SHALL skip reading that file, SHALL report a problem in `WorkspaceNotes`, and SHALL refuse all write commands for that workspace. The server SHALL append to the logs of one workspace one command at a time under the assumption of one server process per workspace.

#### Scenario: Log larger than 16 MiB reported and blocks writes
- **WHEN** `.mission-control/notes.jsonl` is larger than 16 MiB
- **THEN** `list_workspace_notes` returns a problem naming the oversized log without reading it, and `add_note`, `set_thread_state`, and `attach_resource` are refused

#### Scenario: Concurrent writes serialize one command at a time
- **WHEN** two `add_note` commands run concurrently for the same workspace
- **THEN** both complete with one valid JSONL line per event and no interleaved bytes

### Requirement: Notes section in Knowledge Base reader and Review inspector panels
WHILE a user views a document in the Knowledge Base reader or Review, the UI SHALL render one shared `Notes` section at the end of `Links` or either Review `Metadata` panel (change or main specifications) showing threads, states, range quotes, new-note and reply inputs, resolve/reopen controls, and server problems. WHILE viewing a mounted document outside the workspace, the section SHALL state notes are unavailable with no form.

#### Scenario: Notes section appears at the end of the Review change Metadata panel
- **WHEN** Ana opens `openspec/changes/add-thing/proposal.md` in Review and submits `"Is this floor too strict?"`, and Ben submits a reply and activates the resolve control
- **THEN** the `Notes` section at the end of the change `Metadata` inspector panel calls `add_note` and `set_thread_state` and displays the resolved thread with both messages

#### Scenario: Notes section appears at the end of the Review main specifications Metadata panel
- **WHEN** a user opens a main specification such as `openspec/specs/contracts/commands/spec.md` in Review
- **THEN** the `Notes` section renders at the end of the main specifications `Metadata` inspector panel using the same shared view

#### Scenario: Notes section appears at the end of the Knowledge Base Links panel
- **WHEN** a user opens an in-workspace document in the Knowledge Base reader
- **THEN** the `Notes` section renders at the end of the `Links` inspector panel without creating a second inspector panel

#### Scenario: Mounted document outside workspace tree shows unavailable notice
- **WHEN** a user opens a document from a mount outside the workspace tree in the Knowledge Base reader
- **THEN** the `Notes` section states that notes are not available for the document and renders no note submission form

#### Scenario: Log read problem is visible in the Notes section
- **WHEN** the server returns a `WorkspaceNotes` reply containing a problem for an unread oversized log
- **THEN** the `Notes` section displays that problem rather than hiding it behind an empty list

### Requirement: Notes section Review link and detached resource attachment
WHILE the `Notes` section is displayed, the UI SHALL include a link to the `Notes` surface of Review showing the total workspace thread count. WHEN the workspace has detached resources, the `Notes` section SHALL show their count and a control to attach a detached resource to the open document.

#### Scenario: Notes section links to the Review Notes surface with thread count
- **WHEN** a workspace has 3 threads and a user views `openspec/changes/add-thing/proposal.md`
- **THEN** the `Notes` section displays a link to the `Notes` surface of Review showing 3 threads

#### Scenario: Detached resource without candidates attaches to the open document from the Notes section
- **WHEN** the workspace has a detached resource with no candidate files and the user opens `openspec/changes/add-thing/proposal.md` and uses the attach control in the `Notes` section
- **THEN** the `Notes` section shows the detached resource count and calls `attach_resource` with that resource and `openspec/changes/add-thing/proposal.md`

### Requirement: Notes surface entry and listing in Review
The UI SHALL provide a `Notes` surface in Review needing no open document and a Review landing page entry showing total threads, open threads, and detached resources, including with no OpenSpec changes or specifications and when loading changes fails. WHILE the `Notes` surface is open, the UI SHALL list workspace documents with notes, detached resources (with last path or unknown-path notice, candidates, and threads), and server problems.

#### Scenario: Review landing page entry shows three counts
- **WHEN** a workspace has 3 threads, 1 open thread, and 1 detached resource and the user opens the Review landing page
- **THEN** the `Notes` entry on the Review landing page displays 3 threads, 1 open thread, and 1 detached resource and opens the `Notes` surface when activated

#### Scenario: Review landing page entry and Notes surface remain available with no changes or specifications
- **WHEN** a workspace has no active OpenSpec changes and no main specifications (such as after archiving its only change) and the user opens Review
- **THEN** the Review landing page still displays the `Notes` entry and opens the `Notes` surface showing the workspace's threads

#### Scenario: Review landing page entry and Notes surface remain available when loading changes fails
- **WHEN** loading OpenSpec changes fails for a workspace and workspace notes load successfully
- **THEN** the Review landing page still displays the `Notes` entry and lets the user open the `Notes` surface

#### Scenario: Detached resource without last path shows unknown-path notice and problems stay visible
- **WHEN** the server returns a detached resource with no last path and a log read problem, and a user opens the `Notes` surface of Review
- **THEN** the surface displays words stating that the resource's path is not known and displays the server problem

### Requirement: Notes surface document links and unopened range quotes
WHILE the `Notes` surface is open, the `Notes` surface SHALL start no document load: the UI SHALL link a path when UI state has the document as openable by Review or Knowledge Base (switching perspective when only Knowledge Base opens it) and SHALL show text otherwise. The UI SHALL show range threads of unopened documents with their quote without running `anchor`.

#### Scenario: Archived OpenSpec proposal appears as plain text with stored quote
- **WHEN** Ana's thread is bound to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` and Ben opens the `Notes` surface of Review with no document open
- **THEN** the surface lists `openspec/changes/archive/2026-12-06-add-thing/proposal.md` as plain text (not a link) and shows Ana's thread with the quote stored in the note without running `anchor`

#### Scenario: OpenSpec file larger than 1 MiB appears only in the Notes surface
- **WHEN** an OpenSpec file larger than 1 MiB and at most 2 MiB has a thread added by command
- **THEN** Review does not open that file and the `Notes` surface lists its path as plain text with its threads

#### Scenario: Openable Review document appears as a link
- **WHEN** a workspace has a thread on `openspec/changes/add-thing/proposal.md` and a user opens the `Notes` surface of Review
- **THEN** the surface renders `openspec/changes/add-thing/proposal.md` as a link that opens that document in Review

#### Scenario: Knowledge Base-only document appears as a link that switches perspective
- **WHEN** a workspace has a thread on a document that only the Knowledge Base reader can open and a user clicks its path in the `Notes` surface of Review
- **THEN** the UI dispatches a message that switches the perspective to Knowledge Base and selects that document

#### Scenario: Notes surface starts no load of documents and renders paths absent from UI state as text
- **WHEN** a user opens the `Notes` surface of Review while the UI state does not hold `docs/guide.md` as a document that a perspective opens
- **THEN** the `Notes` surface starts no load of documents and renders `docs/guide.md` as text rather than a link

### Requirement: Notes surface inline thread actions and candidate attachment
WHILE the `Notes` surface of Review is open, the UI SHALL support replying and resolving or reopening threads in place without requiring an open document, and WHEN a user selects a candidate file for a detached resource, the UI SHALL call `attach_resource`.

#### Scenario: Replying and changing thread state in place from the Notes surface
- **WHEN** Ben opens the `Notes` surface of Review with no document open and submits a reply and resolves or reopens Ana's thread on `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the UI calls `add_note` with a `Reply` target and `set_thread_state` without opening the document

#### Scenario: Detached resource with candidate file attaches from the Review Notes surface
- **WHEN** a detached resource in the `Notes` surface lists last path `openspec/changes/add-thing/proposal.md` and candidate `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, and the user selects that candidate
- **THEN** the UI calls `attach_resource` with that resource and candidate path and moves the thread onto the bound document

### Requirement: Source mode text loading, syntax colors, and line attributes
WHILE viewing a workspace document in Source mode, the UI SHALL render `read_document_text` text with `CmLineTokenizer` colors and line-number attributes for selections and marks. WHEN the server refuses `read_document_text`, the Source view SHALL show the lines that came with the document, with no control for a selection and no mark, and SHALL say that notes on a range are not available for the document.

#### Scenario: Source mode displays read_document_text with syntax colors and matching offsets
- **WHEN** a workspace document starts with a UTF-8 byte order mark and ends with a trailing newline and a user opens it in Source mode
- **THEN** the UI displays the exact text returned by `read_document_text` with `CmLineTokenizer` syntax colors and line-number attributes so selection offsets and marks align with `add_note`

#### Scenario: Source view falls back to document lines when read_document_text is refused
- **WHEN** a user opens a workspace document in Source mode and the server refuses `read_document_text` (for example, for a file larger than 2 MiB or a file that was removed)
- **THEN** the Source view shows the lines that came with the document, with no control for a selection and no mark, and says that notes on a range are not available for the document

### Requirement: Source mode range selection and thread marks
WHILE viewing an in-workspace document in Source mode, the UI SHALL count selection offsets in UTF-16 code units from the start of the line across every text node before the boundary, SHALL convert positions to Unicode code points in pure code, SHALL offer an add-note control sending `add_note` with a `Range` target, SHALL mark anchored threads, SHALL show a thread when its mark is clicked, and SHALL move Source view to the mark when its quote is clicked.

#### Scenario: Selecting text across multiple text nodes adds a range note and shows a mark
- **WHEN** Ana opens `openspec/changes/add-thing/proposal.md` in Source mode, selects `"SHALL be at least 80"` on a line split into multiple text nodes by syntax colors or marks, and submits `"Is this floor too strict?"`
- **THEN** the selection helper counts UTF-16 code units from the start of the line through each prior text node, the UI calls `add_note` with the matching Unicode code-point `start`, `end`, and `exact` `"SHALL be at least 80"`, and Source mode marks `"SHALL be at least 80"` in the text

#### Scenario: Clicking a mark and clicking a quote link Source mode and the Notes section
- **WHEN** a user clicks the mark for Ana's thread in Source mode and later clicks the quote of Ana's thread in the `Notes` section
- **THEN** clicking the mark brings Ana's thread into view in the `Notes` section and clicking the quote moves the Source view to the mark

### Requirement: Reading modes and orphaned range note display
WHILE a user views a document in Review's Preview or Structured mode or in the Knowledge Base reader's Preview mode, the UI SHALL display range threads in the `Notes` section with their quote and SHALL render no range marks or range selection controls in the document body. IF `anchor` returns `Orphaned` for a range thread of the open document, THEN the `Notes` section SHALL display its quote with a notice stating that the text changed.

#### Scenario: Review Preview and Structured modes and Knowledge Base Preview mode show quotes without marks
- **WHEN** Ana views `openspec/changes/add-thing/proposal.md` in Review's Preview or Structured mode, or views an in-workspace document in the Knowledge Base reader's Preview mode
- **THEN** the `Notes` section shows range threads with their quotes and the rendered document body has no range mark or range selection control

#### Scenario: Orphaned range note states that the text changed
- **WHEN** `"SHALL be at least 80"` is edited to `"SHALL be at least 85"` and the user opens the proposal
- **THEN** the `Notes` section displays Ana's thread with the quote `"SHALL be at least 80"` and states that the text changed
