# Tasks

## 1. Review before implementation

- [x] 1.1 Run an adversarial review of proposal.md, design.md and the spec deltas with a model that did not write them (Codex), because the change alters a format on disk. Fix each confirmed finding in the artifacts, and verify that `openspec validate rename-notes-to-comments --strict` passes.
- [x] 1.2 Re-check the revised FMT-1, CONV-1, CONV-2, CONV-3 and UI-3 with a new reviewer that did not write them, fix each confirmed finding, and verify that `openspec validate rename-notes-to-comments --strict` passes.

## 2. Rename notes to comments (NAME-1)

<!-- Beads issue: to be created when the group starts. -->

- [x] 2.1 Rename the names, problems, docs and log format of `pkgs/resource` (`CommentAdded`, field `comment`, `urn:mc:comment:`, `CommentStore`, `LogKind::CommentLog` with `.mission-control/comments.jsonl`), and the matching tests in `pkgs/resource` and `tests/resource-laws`. Run `moon info` for the changed packages. Verify that `moon test` passes for `pkgs/resource` and `tests/resource-laws` on all four targets.
- [x] 2.2 Rename the contract types and commands in `pkgs/contracts/app` (`comments.mbt`, `list_workspace_comments`, `add_comment`, `WorkspaceComments`, `CommentTarget::Reply(comment~)`) and `pkgs/contracts/README.md`. Run `moon info`, and verify that the round-trip tests in `pkgs/contracts/app/app_test.mbt` pass.
- [x] 2.3 Rename the server files, handlers, locks, messages and log path (`pkgs/server/comments*.mbt`, `core/comments_rules.mbt`), and the feature files and steps of `tests/resource-acceptance`. Change the test file and the scenario filter in `.github/workflows/smoke-tests.yml` (it names `pkgs/server/notes_wbtest.mbt` and `workspace notes Git union merge`). Run `moon info`. Verify that `moon test` passes for `pkgs/server` and `tests/resource-acceptance`, including the Git union merge scenario.
- [x] 2.4 Rename the web state, views, messages, CSS classes, element ids and UI text in `apps/web` (`state/comments.mbt`, `ui/comments_view.mbt`, `review/comments_surface.mbt`, `ReviewSurface::ReviewComments`, `mc-comment*`), and `tests/web-laws`. Run `mise run web:assets` and `moon info`, and verify that `moon test` passes for `apps/web` and `tests/web-laws`.
- [x] 2.5 Rename the feature in `README.md`, `docs/guides/web-ui.md`, `docs/guides/product-layout.md`, `pkgs/resource/README.md`, `pkgs/resource/moon.mod` and `tests/README.md`. Verify that `mise run validate:packages`, `mise run validate:web-assets` and `mise run validate:openspec` pass. (`validate:web-bundle` fails until 2.7.)
- [x] 2.6 Search the tracked files (without `CHANGELOG.md`, `openspec/changes/archive/` and generated files) for `note` with no case match, and list each match that is left with the reason that it is not this feature (NAME-1). Verify that `mise run lint` and `mise run test` pass.
- [x] 2.7 Build `pkgs/server/ui/bundle.mbt` with `mise run web:bundle`, and verify that `mise run validate` passes. (The bundle that CI checks is built on Linux in 8.1.) Commit the rename with a `BREAKING CHANGE:` footer.

## 3. Convert a v0.9.0 notes log (FMT-1, CONV-1, CONV-2)

<!-- Beads issue: to be created when the group starts. -->

- [x] 3.1 Add `convert_notes_log` and the `NotesLog` union (`NoNotesLog`, `NotesLogFound`, `NotesLogBlocked`) with the `notes_log` field of `WorkspaceComments` to `pkgs/contracts/app`. Verify with round-trip tests of the request, the reply with each case and the bare-string encoding.
- [x] 3.2 Add the pure `convert_notes_line` to `pkgs/resource` (CONV-2), and make the comment log reader decode the mapped line (CONV-3). Add property laws to `tests/resource-laws`: the mapped JSON of a v0.9.0 line equals the old JSON with only the three renames (also with a `FragmentSelector`), each other line comes back unchanged (also a `NoteAdded` with no `note` object, or with a `comment` field next to `note`), the mapping is idempotent, `urn:mc:note:` in the body text does not change, and a raw line and its mapped line read as one event with no problem. Verify that the laws pass on all four targets.
- [x] 3.3 Make the server report the problem and `NotesLogFound` or `NotesLogBlocked` when the path `.mission-control/notes.jsonl` exists, with the non-following path-kind check and without reading the file, and refuse `add_comment`, `set_thread_state` and `attach_resource` while it exists (FMT-1). Verify with unit tests in `pkgs/server` for the list command, each write command and each path kind.
- [x] 3.4 Implement `convert_notes_log` under the workspace write lock with the ten steps of CONV-1: strict UTF-8, the removal of a byte order mark and of `CR`, the drop of lines that are there, the refusals, the `.gitattributes` line, the append, and the removal only of unchanged bytes. Add the main scenarios of "Conversion of a v0.9.0 notes log", "Refusals for convert_notes_log" and "Git merge of a converted branch" to a new feature file in `tests/resource-acceptance` (`features/notes_conversion.feature`), with real Git for both merges and a fixed clock for the identifiers. The other conversion and refusal scenarios (a link, text that is not UTF-8, the log limit, a stop during the append, a changed log, and the identifiers) are tests of the server in `pkgs/server/comments_convert_wbtest.mbt`. Also test: a complete event in `comments.jsonl` with no line feed before a retry, a retry that the size limit refuses, a change of `notes.jsonl` before the second read, a `resources.jsonl` of a wrong kind (refused before any write), and a merged log larger than 16 MiB (the problem of a log that is too large). Add the conversion steps to the smoke tests if they depend on the platform. Verify that the acceptance tests pass natively and on wasm.

## 4. Comments inspector tab (UI-1)

<!-- Beads issue: to be created when the group starts. -->

- [x] 4.1 Change `PerspectiveView.inspector` to a list of panels, show one tab for each panel in the inspector slot (also when the slot is shared with another role), key each tab by its role and panel id, and keep the selected panel id for each perspective in memory with a fallback to the first panel. Verify with tests in `apps/web/chrome` and `apps/web/state` for one panel, two panels, a shared slot and a missing id.
- [x] 4.2 Add the `message-square` icon to `apps/web/assets/svg/icons/` and run `mise run web:assets`. Give the Knowledge Base reader `[Links, Comments]` and each Review document view `[Metadata, Comments]`, remove the comments section from `Links` and `Metadata`, and show the count of open threads on the tab label. Verify with view tests in `apps/web/knowledge` and `apps/web/review`.
- [x] 4.3 Make a click on a thread mark or pin select the inspector role and the `Comments` tab in its slot and open the slot when it is collapsed. Verify with state tests in `apps/web/state`, also with the inspector docked in a collapsed slot that it shares with the `Project` role.
- [x] 4.4 Show the `Convert` control with the old-log problem in the `Comments` tab and the `Comments` surface of Review only for `NotesLogFound`, call `convert_notes_log`, and keep the control with the message on a refusal. Verify with state and view tests for each `NotesLog` case.

## 5. Knowledge Base Structured mode (UI-2)

<!-- Beads issue: to be created when the group starts. -->

- [x] 5.1 Add `KbStructured` as the first and default Knowledge Base reading mode, render it with `@ui.render_md_structured` over `body_lines` in the live and the mockup reader, and update the reader section of `docs/guides/web-ui.md`. Verify with tests in `apps/web/knowledge` for the switch order, the default, the section cards and a diagram.

## 6. Inline comment composers (UI-3)

<!-- Beads issue: to be created when the group starts. -->

- [x] 6.1 Give `CommentRangeDraft` its own text, make `NewThreadWrite` keep its target and sent text, and add the `InlineComposer` state (`NoComposer`, `RangeComposer`, `CardComposer`) with one open composer, a move with its text to another card, `Cancel` that clears its draft, and the refusal and draft-clearing rules of UI-3. Add the draft revision and the failure message that carries its write. Verify with state tests (`Cancel` and the same text again, a change of only white space, a refusal after `Cancel`, after a move to another card and after a switch of document) and a law in `tests/web-laws` that a reply clears only the draft of its target with the sent revision.
- [x] 6.2 Render the Source composer as a row below the last selected line, with no `data-line` attribute and no `moonbit-line` class, keep its line in `source_kept_lines`, and remove the range form from the `Comments` tab. Verify with tests in `apps/web/ui` and with the browser checks of `mise run test:browser` that the offsets of a selection after the row are the same as without it, that a selection across the row gives the offsets of its two lines, that a selection with an end in the row gives no add-comment control, and that the inspector tab does not change.
- [x] 6.3 Render the add-comment control and the composer on the section cards of both Structured modes and on the Review requirement cards, with no control for a mounted document outside the workspace. Verify with view tests in `apps/web/knowledge` and `apps/web/review`.

## 7. Marks in Structured and Preview (UI-4)

<!-- Beads issue: to be created when the group starts. -->

- [x] 7.1 Give each `MdBlock` of the Markdown parser its source line span. Verify with property laws in `tests/web-laws` that the spans of the blocks are in order, do not overlap, and lie inside the parsed lines.
- [x] 7.2 Load `read_document_text` in each reading mode, and map anchored threads to blocks with the five steps of UI-4: the check that the rendered lines equal the text, the frontmatter offset of the Knowledge Base, the block or card title, the plain-text match of the quote, and the pin fallback. Verify with pure tests for a document with frontmatter, rendered lines that differ from the text, a quote with inline Markdown, a quote across two list items, a quote in a section title, two equal quotes in one block, an EARS requirement card, and a refused text load.
- [x] 7.3 Render the highlights (one `mark` for each text piece of a match across inline elements) and the margin pins in `render_md_preview` and `render_md_section_cards`, and send the mark-click message from both. Verify with view tests in `apps/web/ui`, `apps/web/review` and `apps/web/knowledge` that a click selects the `Comments` tab with the thread.

## 8. Integration

- [x] 8.1 Build `pkgs/server/ui/bundle.mbt` with `mise run web:bundle` on the Linux machine, and verify that `mise run validate` passes there.
- [x] 8.2 Run the server with a workspace that has a v0.9.0 `notes.jsonl`. Record screenshots or a GIF of the Knowledge Base `Structured` mode, the `Comments` tab with its count, a mark click in Source and in Preview that selects the tab, a pin, the Source and Structured inline composers, and the `Convert` control before and after a conversion. Verify that the evidence shows each behavior.
- [x] 8.3 Run `mise run lint`, `mise run validate`, `mise run test`, `mise run test:browser` and `mise run test:launch`, and verify that each passes.

## Workflow follow-up

- Run the code review of the branch and fix its findings before the pull request.
- Open one pull request with the evidence of 8.2, and merge it after `ci-ok` passes.
- Archive the change, then cut the v0.10.0 release with highlights that name the breaking rename, the `Convert` control and the refused writes before a conversion. Check that the release notes mark the `BREAKING CHANGE:` commit.
