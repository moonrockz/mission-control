# Tasks

## 1. Adversarial review and module setup

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 1.1 Run an independent adversarial review of `openspec/changes/add-docx-format-adapter/` (`proposal.md`, `design.md`, spec deltas, and `tasks.md`) in a new agent context using a different model per `.agents/skills/adversarial-review/SKILL.md`, with attention to the format on disk (IMP-1, RT-1), the input that is not trusted (SEC-1) and the claims about `moonbitlang/docx2html` (LIB-1), and verify the verdict holds or resolve all findings before any code task starts.
- [ ] 1.2 Create the pure `pkgs/okf-docx` (`moonrockz/okf-docx`) module (`moon.mod` depending on `moonrockz/okf`, `moonrockz/mdc` and `moonbitlang/docx2html@0.8.0`, a `moon.pkg` that permits the experimental package `moonbitlang/core/archive/zip`, and `README.md`) with one smoke test that writes a Word tree with `write_docx` and reads it with `read_docx_with_messages`; register it in `moon.work`, `tests/moon.mod`, `scripts/publish.mbtx` and `scripts/release.mbtx` (in dependency order after `moonrockz/okf`), `docs/guides/release-process.md`, `docs/guides/product-layout.md` and the table of `README.md` (MOD-1, LIB-1); verify that the workspace resolves `moonbitlang/async` to one version, and that `mise run validate:packages`, `mise run validate:versions`, `mise run test:scripts`, and `moon check --deny-warn` and `moon test pkgs/okf-docx --deny-warn` pass on all four targets (`wasm`, `wasm-gc`, `js`, `native`).

## 2. Binary updates in edit plans (`pkgs/okf/edit`, `pkgs/okf/provider`)

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 2.1 Add `UpdateBinary(path~, before~, after~)` to `FileChange` in `pkgs/okf/edit/plan.mbt` with its rules in `FileChange::path`, the constructor of `EditPlan` (left out when the bytes are equal; `CreateBinary` then `UpdateBinary` becomes `CreateBinary` with the last bytes; two `UpdateBinary` changes keep the first `before` and the last `after`), `render` (`update <path> (binary, <n> bytes to <m> bytes)`) and `apply_to`, write it with `write_bytes` in `apply` of `pkgs/okf/provider/provider.mbt`, and document the alternative in the doc comments and in `pkgs/okf/README.md`, with unit tests for each scenario of `Edit plans` (EDIT-1); verify `moon test pkgs/okf/edit pkgs/okf/provider --deny-warn` passes on all four targets.
- [ ] 2.2 Add property-based laws in `tests/okf-laws/` for plans with binary changes: a replacement with equal bytes gives an empty plan, a plan of two replacements of one path is equal to one replacement with the first `before` and the last `after`, and `apply_to` of a plan gives a set whose entry has the bytes `after` (EDIT-1); verify `moon test tests/okf-laws --deny-warn` passes on all four targets.

## 3. Import of a Word document (`pkgs/okf-docx`)

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 3.1 Implement the Markdown writer for the Word tree in its canonical form: headings by style identifier and by style name, paragraphs, empty paragraphs left out, strong emphasis, emphasis, strikethrough with spaces outside the markers and equal runs joined, hard line breaks, ordered and bullet lists nested by level, links, the escape of each character that Markdown reads as markup, `LF` line ends and one `LF` at the end, with a unit test for each of these rows of the table of IMP-2 and for each scenario of the matching requirements (IMP-1, IMP-2); verify `moon test pkgs/okf-docx --deny-warn` passes on all four targets.
- [ ] 3.2 Implement tables (pipe table with a header row, a cell with more than one paragraph or with a span written in one cell), images (`<stem>-media/image-<n>.<ext>` for PNG, JPEG and GIF with a relative Markdown image, the alternative text for each other type) and footnotes and endnotes as `[^n]` with definitions at the end, with unit tests for each of these rows of the table of IMP-2 (IMP-2, IMP-3); verify `moon test pkgs/okf-docx --deny-warn` passes on all four targets.
- [ ] 3.3 Implement the opaque `Conversion` and `Losses` values (a kind and a count for each loss, a fixed order, one case for a message of the reader, `is_portable`), the typed `ConvertError`, and `import_docx`: `Create` for a new target and `Update` for a target that exists, the frontmatter of the target kept byte for byte, `CreateBinary` or `UpdateBinary` for each picture, the deletion of each stale `image-<n>` file of the media folder and of no other file, an empty plan when the target holds the result, and the refusal of a target that has no Markdown file name, with unit tests and doc comments (FLOW-1, IMP-3, IMP-4, LOSS-1); verify `moon test pkgs/okf-docx --deny-warn` passes on all four targets.
- [ ] 3.4 Implement the checks before the reader runs: the refusal of a source that is not a binary file of the set, of a source of more than 16 MiB, and of an archive that `read_all` of `moonbitlang/core/archive/zip` refuses with the limits of 256 MiB in total and 4096 entries, and the call of the reader without `external_file_access`, with tests that use a file of plain text, an archive that expands above the limit, an archive whose directory states sizes that are too small, and a Word file with a linked picture (SEC-1); verify that each test gets a typed error or a loss and that `moon test pkgs/okf-docx --deny-warn` passes on all four targets.

## 4. Export of a Markdown document (`pkgs/okf-docx`)

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 4.1 Implement the map from the `@mdc` tree to the Word tree for each row of the table of EXP-1: headings with `Heading1` to `Heading6`, paragraphs, runs for strong emphasis, emphasis and strikethrough, line breaks, hyperlinks, list paragraphs to level 9, tables with a header row and filled rows, code in `Courier New`, block quotes as their blocks, source text for footnotes and formulas, nothing for raw HTML, thematic breaks and frontmatter, and the removal of control characters; prove with a test how `@mdc` gives a link by reference and a footnote reference, and write such a link as text with a loss if it has no address (EXP-1); verify with a unit test for each row that `write_docx` accepts the tree, and that `moon test pkgs/okf-docx --deny-warn` passes on all four targets.
- [ ] 4.2 Implement `export_docx`: the refusal of a source that is not a Markdown document of the set and of a target without the extension `.docx`, images from a relative path with a check of the first bytes against the type, `CreateBinary` for a new target and `UpdateBinary` for a target that exists, an empty plan when the target holds equal bytes, the losses of the export with no loss for frontmatter, and the error `WriterRefused` with the message of the writer, with unit tests and doc comments (FLOW-1, EXP-1, EXP-2, LOSS-1); verify `moon test pkgs/okf-docx --deny-warn` passes on all four targets.

## 5. Round trip laws, fixtures and acceptance tests

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 5.1 Create `tests/okf-docx-laws/` with a generator of Markdown documents with portable content and a generator of documents with each other kind of content, and add the laws: a second export after `import(export(m))` gives the bytes of the first export, `import(export(c))` gives the text of a document `c` that the import wrote, the export gives a plan for each generated document and the Word tree has each word of the Markdown text, the text of a Word paragraph is equal to the text that `@mdc` reads from the written Markdown, and equal input gives an equal plan and equal losses (RT-1, IMP-1, TEST-1); verify `moon test tests/okf-docx-laws --deny-warn` passes on all four targets.
- [ ] 5.2 Create `tests/okf-docx-fixtures/` with a test helper that makes the Word files of the worked example with the authoring functions of `docx2html`, add the line `tests/okf-docx-fixtures/** -text` to `.gitattributes` for the fixture files that are committed, and create `tests/okf-docx-acceptance/` with Gherkin scenarios through an in-memory store for each step of the example (import of `handbook.docx` with the comment as a loss, frontmatter added, import of the new version that keeps the frontmatter and updates the body, `anchor` of `moonrockz/resource` on the new text for a range with the quote `Deploy on **Tuesday**` that `select` made on the first text, a second import with an empty plan, export to `out/handbook.docx`, export over a file that exists, a second export with an empty plan) and for the refusals of SEC-1 (TEST-1, CMT-1); verify `moon test tests/okf-docx-acceptance --deny-warn` passes on all four targets.
- [ ] 5.3 Add to `tests/okf-docx-fixtures/` the three files with the content of the worked example that the owner supplies from Microsoft Word, LibreOffice Writer and an export of Google Docs, with one acceptance scenario for each that states the Markdown text and the losses of its import (TEST-1); verify `moon test tests/okf-docx-acceptance --deny-warn` passes on all four targets.

## 6. Documentation and final checks

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 6.1 Document the import and the export of Word documents, the portable content, the two tables of losses, the media folder, the rule for frontmatter and the limits in `pkgs/okf-docx/README.md`, and add a section with the worked example to `docs/guides/okf-and-openspec.md` (FLOW-1, IMP-2, EXP-1); verify that each code example of the two documents is equal to a test of `pkgs/okf-docx` that passes.
- [ ] 6.2 Run the code review against `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md`, and the pre-push and pre-PR gate of `.agents/skills/test-director/references/strict-mode.md` (`mise run format`, `mise run lint`, `mise run validate`, `mise run check`). In the campaign flow of `SOFTWARE_FACTORY.md`, this gate runs on the integration branch of the wave of this change before its pull request opens (TEST-1); verify that each command passes and that the report names the commit.

## Workflow follow-up

- A later campaign implements this change. Before the first task starts, compare the change with `main` again and update it with `openspec-update-change`.
- Create beads (`bd`) tracker items for the approved groups in the epic of that campaign and add each issue ID to its group heading above.
- Ask the owner for the three fixture files of task 5.3 before group 5 starts.
- Archive the change with `openspec-archive-change` once implementation and all verification gates pass.
