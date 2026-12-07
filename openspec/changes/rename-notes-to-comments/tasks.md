# Tasks

## 1. Review before implementation

- [ ] 1.1 Run an adversarial review of proposal.md, design.md and the spec deltas with a model that did not write them (Codex), because the change alters a format on disk. Fix each confirmed finding in the artifacts, and verify that `openspec validate rename-notes-to-comments --strict` passes.

## 2. Rename notes to comments (NAME-1)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 2.1 Rename the names, problems, docs and log format of `pkgs/resource` (`CommentAdded`, field `comment`, `urn:mc:comment:`, `CommentStore`, `LogKind::CommentLog` with `.mission-control/comments.jsonl`), and the matching tests in `pkgs/resource` and `tests/resource-laws`. Verify that `moon test` passes for `pkgs/resource` and `tests/resource-laws` on all four targets.
- [ ] 2.2 Rename the contract types and commands in `pkgs/contracts/app` (`comments.mbt`, `list_workspace_comments`, `add_comment`, `WorkspaceComments`, `CommentTarget::Reply(comment~)`) and `pkgs/contracts/README.md`. Verify that the round-trip tests in `pkgs/contracts/app/app_test.mbt` pass.
- [ ] 2.3 Rename the server files, handlers, locks, messages and log path (`pkgs/server/comments*.mbt`, `core/comments_rules.mbt`), and the feature files and steps of `tests/resource-acceptance`. Verify that `moon test` passes for `pkgs/server` and `tests/resource-acceptance`, including the Git union merge scenario.
- [ ] 2.4 Rename the web state, views, messages, CSS classes, element ids and UI text in `apps/web` (`state/comments.mbt`, `ui/comments_view.mbt`, `review/comments_surface.mbt`, `ReviewSurface::ReviewComments`, `mc-comment*`), and `tests/web-laws`. Run `mise run web:assets`, and verify that `moon test` passes for `apps/web` and `tests/web-laws`.
- [ ] 2.5 Rename the feature in `README.md`, `docs/guides/web-ui.md`, `docs/guides/product-layout.md`, `pkgs/resource/README.md`, `pkgs/resource/moon.mod` and `tests/README.md`. Verify that `mise run validate` passes.
- [ ] 2.6 Search the tracked files (without `CHANGELOG.md`, `openspec/changes/archive/` and generated files) for `note` with no case match, and list each match that is left with the reason that it is not this feature (NAME-1). Verify that `mise run lint` and `mise run test` pass.

## 3. Convert a v0.9.0 notes log (FMT-1, CONV-1, CONV-2)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 3.1 Add `convert_notes_log` and the `NotesLog` union (`NoNotesLog`, `NotesLogFound`) with the `notes_log` field of `WorkspaceComments` to `pkgs/contracts/app`. Verify with round-trip tests of the request, the reply and the bare-string encoding.
- [ ] 3.2 Add the pure `convert_notes_line` to `pkgs/server/core`. Add property laws to `tests/resource-laws`: a converted v0.9.0 line decodes to the old event with only the names changed and the same ULIDs, any other line comes back unchanged, and `urn:mc:note:` in the body text does not change. Verify that the laws pass.
- [ ] 3.3 Make the server report the problem and `NotesLogFound` when `.mission-control/notes.jsonl` exists, with the non-following path-kind check and without reading the file. Verify with unit tests in `pkgs/server` for the list and write commands.
- [ ] 3.4 Implement `convert_notes_log` under the workspace write lock: the path-kind and size refusals, the `.gitattributes` line, append then remove, and the `WorkspaceComments` reply. Add the scenarios of "Conversion of a v0.9.0 notes log" and "Refusals for convert_notes_log" to a new feature file in `tests/resource-acceptance`, including a repeated conversion. Verify that the acceptance tests pass natively and on wasm.

## 4. Comments inspector tab (UI-1)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 4.1 Change `PerspectiveView.inspector` to a list of panels, show one tab for each panel in the inspector slot (also when the slot is shared with another role), and keep the selected panel id for each perspective in memory with a fallback to the first panel. Verify with tests in `apps/web/chrome` and `apps/web/state` for one panel, two panels, a shared slot and a missing id.
- [ ] 4.2 Add the `message-square` icon to `apps/web/assets/svg/icons/` and run `mise run web:assets`. Give the Knowledge Base reader `[Links, Comments]` and each Review document view `[Metadata, Comments]`, remove the comments section from `Links` and `Metadata`, and show the count of open threads on the tab label. Verify with view tests in `apps/web/knowledge` and `apps/web/review`.
- [ ] 4.3 Make a click on a thread mark select the `Comments` tab and open a collapsed companion panel. Verify with state tests in `apps/web/state`.
- [ ] 4.4 Show the `Convert` control with the old-log problem in the `Comments` tab and the `Comments` surface of Review, call `convert_notes_log`, and keep the control on a refusal. Verify with state and view tests.

## 5. Knowledge Base Structured mode (UI-2)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 5.1 Add `KbStructured` as the first and default Knowledge Base reading mode, render it with `@ui.render_md_structured` over `body_lines` in the live and the mockup reader, and update the reader section of `docs/guides/web-ui.md`. Verify with tests in `apps/web/knowledge` for the switch order, the default, the section cards and a diagram.

## 6. Inline comment composers (UI-3)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 6.1 Add the `InlineComposer` state (none, range, or document composer of a card) over the drafts that exist, with one open composer, a move with its text to another card, `Cancel`, and the refusal and draft-clearing rules. Verify with state tests and a law in `tests/web-laws` that a reply never clears a draft that changed after the send.
- [ ] 6.2 Render the Source composer as a row below the last selected line, skipped by the selection offsets, and remove the range form from the `Comments` tab. Verify with tests in `apps/web/ui` that the offsets of a selection after the row are the same as without it, and that the inspector tab does not change.
- [ ] 6.3 Render the add-comment control and the composer on the section cards of both Structured modes and on the Review requirement cards, with no control for a mounted document outside the workspace. Verify with view tests in `apps/web/knowledge` and `apps/web/review`.

## 7. Marks in Structured and Preview (UI-4)

<!-- Beads issue: to be created when the group starts. -->

- [ ] 7.1 Give each `MdBlock` of the Markdown parser its source line span. Verify with property laws in `tests/web-laws` that the spans of the blocks are in order, do not overlap, and lie inside the parsed lines.
- [ ] 7.2 Load `read_document_text` in each reading mode, and map anchored threads to blocks with the frontmatter offset of the Knowledge Base, the plain-text match of the quote, and the pin fallback. Verify with pure tests for a document with frontmatter, a quote with inline Markdown, a quote across two list items, two equal quotes in one block, an EARS requirement card, and a refused text load.
- [ ] 7.3 Render the highlights (one `mark` for each text piece of a match across inline elements) and the margin pins in `render_md_preview` and `render_md_section_cards`, and send the mark-click message from both. Verify with view tests in `apps/web/ui`, `apps/web/review` and `apps/web/knowledge` that a click selects the `Comments` tab with the thread.

## 8. Integration

- [ ] 8.1 Build `pkgs/server/ui/bundle.mbt` with `mise run web:bundle` on the Linux machine, and verify that `mise run validate` passes there.
- [ ] 8.2 Run the server with a workspace that has a v0.9.0 `notes.jsonl`. Record screenshots or a GIF of the Knowledge Base `Structured` mode, the `Comments` tab with its count, a mark click in Source and in Preview that selects the tab, a pin, the Source and Structured inline composers, and the `Convert` control before and after a conversion. Verify that the evidence shows each behavior.
- [ ] 8.3 Run `mise run lint`, `mise run validate`, `mise run test`, `mise run test:browser` and `mise run test:launch`, and verify that each passes.

## Workflow follow-up

- Run the code review of the branch and fix its findings before the pull request.
- Open one pull request with the evidence of 8.2, and merge it after `ci-ok` passes.
- Archive the change, then cut the v0.10.0 release with highlights that name the breaking rename and the `Convert` control.
