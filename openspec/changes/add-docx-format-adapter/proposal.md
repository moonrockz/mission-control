# Proposal

## Why

A team keeps a part of its knowledge in Word documents. Mission Control reads Markdown only, so that knowledge has no place in a knowledge base, and no rule, comment or score can apply to it.

Example: Ana has `handbook.docx`, the handbook of her team. It has a title, a list of steps, a table and a picture. She wants the handbook in the knowledge base as `guides/handbook.md`, where the rules and the comments of Mission Control work. When the Word file gets a new version, she wants the Markdown document to get the new text and keep its comments. When she changes the Markdown document, she wants a Word file to send to a person who does not use Mission Control.

OpenSpec trees already have this flow in the two directions: an import and an export each give an edit plan, and nothing is written before a caller applies the plan. This change gives Word documents the same flow.

## What Changes

- A new library module, `moonrockz/okf-docx`, imports a `.docx` file into an edit plan that writes one Markdown document and its picture files, and exports a Markdown document into an edit plan that writes a `.docx` file.
- The import and the export are pure functions on a document set. Each returns the plan and a list of losses: the kinds of content that the result does not have, such as a comment of the Word file or a code block of the Markdown document.
- An import keeps the frontmatter of a Markdown document that is already at the target. The frontmatter belongs to the knowledge base, and the body belongs to the Word file.
- An export replaces all the bytes of a Word file that is already at the target. It merges nothing into that file.
- **BREAKING** `FileChange` in `moonrockz/okf` gets the alternative `UpdateBinary`, for a binary file that exists and gets new bytes. A `match` on `FileChange` that has no wildcard must get the new alternative.
- The package of the Word file is read and written by `moonbitlang/docx2html`. This change adds no reader or writer of the Word format.

Out of scope:

- A command of the CLI, a command of the server and a control in the web UI for an import or an export. The OpenSpec import and export have none at this time. One later change can give a command to the two formats together.
- A structure provider for Word files, and a stored content model that is not Markdown. A Word document gets its parts, facts and scores as the Markdown document that the import writes.
- A merge into a Word file that exists. Its comments, tracked changes, styles, headers and footers do not stay.
- The comments and the tracked changes of a Word file, in the two directions. An import records them as losses. A comment of Mission Control (`resource/comments`) does not become a comment of the Word file, and a comment of the Word file does not become a comment of Mission Control.
- A change to the Markdown view of the web UI. Its `Structured` and `Preview` modes read a smaller set of Markdown than `@mdc`, so they show a backslash escape, struck text, a picture and a nested list of an imported document in a different form. The design names this risk.
- A split of one Word file into more than one Markdown document.
- OpenDocument files. No `moonbitlang` package reads them, and the community package `ZSeanYves/markitdown` is not evaluated.
- Access to Google Docs. A person exports a `.docx` file from Google Drive first.
- Spreadsheets, presentations and PDF files.
- A live view of a Word file in the web UI.
- A record in the Markdown document of the Word file that it came from. A caller gives the two paths for each import and each export.

## Capabilities

### New Capabilities

- `okf/docx`: The import of a Word document into an edit plan for Markdown, the export of a Markdown document into an edit plan for a Word document, the losses of each direction, and the round trip of the content that the two formats share.

### Modified Capabilities

- `okf/editing`: An edit plan can replace the bytes of a binary file that exists, and leaves out a replacement that changes nothing.

## Tracking

Beads issue `moonbase-1g5.5` tracks the planning artifacts of this change. It is a part of the epic `moonbase-1g5`. The task groups get their own issues when the tasks are approved.

The owner decided on 2026-12-07 that this proposal is filed with the requirements pull request of the current campaign, and that a later campaign implements it. That campaign also adds a command for the import and the export of Word and OpenSpec documents, and the forms that the Markdown view of the web UI does not show. Before the first task starts, compare this change with `main` again, because `main` moves in the time between.

## Impact

- New published module: `moonrockz/okf-docx` (`pkgs/okf-docx`), pure, on four targets. Add it to `moon.work`, to `tests/moon.mod`, to the publish list of the release and to the table in `README.md`. It depends on `moonrockz/okf`, `moonrockz/mdc` and `moonbitlang/docx2html`.
- `moonrockz/okf`: the new alternative `UpdateBinary` of `FileChange` in `pkgs/okf/edit`, and its write in `pkgs/okf/provider`. The module gets no new dependency.
- `moonrockz/mission-control-tests`: laws for the round trip, for the escape of text and for equal results on four targets, and an acceptance suite with Word files as fixtures.
- New dependencies from outside the repository: `moonbitlang/docx2html@0.8.0`, which brings `moonbitlang/ooxml@0.1.4`. `Milky2018/xml@0.6.1` is already a dependency of `moonrockz/rdf`. The published `moonbitlang/docx2html@0.8.0` also names `moonbitlang/async@0.22.9` for its command packages; the workspace has `moonbitlang/async@0.22.10`.
- `.gitattributes`: the Word fixtures keep their exact bytes.
- No change to `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli` or `moonrockz/mission-control-web`.
- The code of this change needs no other change of the campaign. It comes after `add-resource-read-model`, because that change gives the imported Markdown document its parts and facts. It does not need `score-resources-from-facts` or `add-rego-classifier-tier`.
