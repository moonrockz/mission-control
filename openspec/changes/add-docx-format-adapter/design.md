# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope.

Observed in the code at the time of this design:

- `import_openspec` and `export_openspec` in `pkgs/okf/openspec/convert.mbt` are pure functions. Each takes an `@okf.DocumentSet` and store paths, and returns an `@edit.EditPlan`. No command of the CLI, no command of the server and no control of the web UI calls them. Only tests call them.
- `load_set` in `pkgs/okf/provider/provider.mbt` reads a file with the extension `.md` as text and each other file as bytes. A `.docx` file is thus a `Bytes` entry of a document set.
- `FileChange` in `pkgs/okf/edit/plan.mbt` has `Create`, `CreateBinary`, `Update` and `Delete`. `Update` has the text before and after, and the constructor of `EditPlan` leaves out an update with equal text. `CreateBinary` has only the new bytes.
- `apply` in `pkgs/okf/provider/provider.mbt` writes `CreateBinary` with `write_bytes`, which also writes over a file that exists. The constructor of `EditPlan` keeps one change for each path: a later change replaces an earlier change of the same path. `render` shows `CreateBinary` as `create <path> (binary, <n> bytes)`.
- `import_openspec` gives `Create` for each file, also when the target has that file.
- `@mdc` (`pkgs/mdc/views.mbt`) gives these blocks: block quote, code block, heading, HTML block, link reference definition, list, paragraph, thematic break, formula block, table and footnote definition. It gives these inlines: autolink, break, code span, emphasis, image, link, raw HTML, strong emphasis, text, strikethrough and formula span. It has no inline for a footnote reference.
- A Markdown file without frontmatter is a valid document of a bundle, of the kind `NonConcept` (`pkgs/okf/document.mbt`).
- A comment of Mission Control stays with its document while the file is at its path, also when the text of the file changes, if no relocator gives a different file (`resource/identity`, "Path-first resolution for present bound files"). The only relocator at this time is `OpenSpecArchive` in `pkgs/server/core/comments_rules.mbt`, for an archived OpenSpec change.
- A comment on a range finds its text again by its quote, and it is orphaned when the quote is not in the text (`resource/comments`, "Quote-based range anchoring"). The quote is text of the file, thus Markdown source text, and the web UI has a range selection only in `Source` mode (`app/comments`, "Source mode range selection and thread marks").
- `Source` mode marks the range of an anchored comment. `Structured` and `Preview` mode mark it in the block that holds the start of its range: a highlight when the plain text of the quote occurs one time in the rendered text of that block, and a pin in the margin of the block if not. No mode marks an orphaned comment (`app/comments`, "Thread marks in Structured and Preview modes").
- `add_comment` and `read_document_text` refuse a file of more than 2 MiB (`app/comments`).
- The `Structured` and `Preview` modes of the web UI do not use `@mdc`. Their parser (`apps/web/ui/markdown_view.mbt`) reads headings, paragraphs, block quotes, code blocks, lists of one level, tables, thematic breaks, code spans, `**`, `*` and links. It has no rule for a backslash escape, `~~`, an image, a footnote or a nested list. `Structured` is the default mode of the Knowledge Base reader.

Observed in `moonbitlang/docx2html` (the `moonbitlang/office.mbt` repository at commit `3ca18ef`, and the published version 0.8.0):

- `read_docx` and `read_docx_with_messages` give a typed tree, `DocumentElement`, with paragraphs (style identifier, style name, list numbering), runs (bold, italic, struck, underline, font, color), hyperlinks, tables with rows and cells and spans, images with their bytes, footnotes and endnotes, and the comments of the Word file.
- `write_docx` and `write_docx_with_annotations` write a complete package from such a tree. The writer accepts the style identifiers `Heading1` to `Heading6` and `Normal`, list levels 1 to 9, tables that have a full grid, and PNG, JPEG and GIF images. It refuses indentation, a style name without an identifier, a raw line break in text, a control character, and an empty table.
- `convert_to_markdown` writes Markdown as the Mammoth library does. Run in a scratch module: a table of two cells became two paragraphs, and `Body text.` became `Body text\.`.
- The default of `external_file_access` is `false`. The reader then records the message `could not read external image '<target>', external file access is disabled` and gives no image.
- `open_zip` calls `read_all` of `moonbitlang/core/archive/zip` with the default limits, which are 2 GiB for each entry and for the total. `read_all` accepts smaller limits and refuses an archive that is larger.
- The library packages have no target limit in their `moon.pkg` files and no foreign function. The command packages are limited to `native` and `wasm`.

Proven with a scratch module outside the repository that depends on `moonbitlang/docx2html@0.8.0`: `moon check` and `moon test` pass on `native`, `wasm`, `wasm-gc` and `js`. On each target, two calls of `write_docx` with an equal tree gave equal bytes, and `read_docx` gave back the heading style, the list numbering, the bold run, the hyperlink and the table.

The worked example in this design: Ana has `handbook.docx`. It has the title `Team handbook` with the style `Heading 1`, the sentence `Deploy on Tuesday` with a bold `Tuesday`, a list of two steps, a table of two rows, the picture `logo.png` and one comment of a reviewer in the Word file. Ana imports the file to `guides/handbook.md`. She adds `type: Guide` to the frontmatter. Bao opens `guides/handbook.md` in `Source` mode and adds a comment of Mission Control on the sentence. A new version of the Word file gets a third step, and Ana imports it again. Then Ana changes the Markdown document and exports it to `out/handbook.docx`.

## Goals / Non-Goals

**Goals:**

- A Word document becomes one Markdown document that the rest of Mission Control reads with no special case.
- A person knows what the conversion did not keep, before a file is written.
- A second import or export of unchanged input changes no file, so that the comments of the document and the Git history do not change.
- The conversion is pure code that tests run without I/O, with equal results on four targets.

**Non-Goals:**

- The proposal lists the scope. This design adds two limits: it keeps no map between a place in the Word file and a place in the Markdown document, and it writes no option that changes the form of the result.

## Decisions

The data flow is in [Import and export of a Word document](#import-and-export-of-a-word-document).

#### Import and export of a Word document

```mermaid
flowchart LR
  W["handbook.docx (bytes in the document set)"] --> L["limits and ZIP check"]
  L --> R["docx2html reader"]
  R --> T["Word tree"]
  T --> MW["Markdown writer"]
  MW --> P1["plan: handbook.md, media files"]
  MW --> X1["losses"]
  M["handbook.md (text in the document set)"] --> MP["mdc parser"]
  MP --> MT["Markdown tree"]
  MT --> MAP["map to the Word tree"]
  MAP --> DW["docx2html writer"]
  DW --> P2["plan: handbook.docx"]
  MAP --> X2["losses"]
```

### FLOW-1. Two pure functions give a plan and its losses

The entry is the same kind as for OpenSpec: a function for each direction, on a document set, with no I/O.

```moonbit
/// The result of an import or an export.
pub struct Conversion {
  priv plan : @edit.EditPlan
  priv losses : Losses
}

pub fn import_docx(
  set : @okf.DocumentSet,
  source : @okf.StorePath, // handbook.docx
  target : @okf.StorePath, // guides/handbook.md
) -> Conversion raise ConvertError

pub fn export_docx(
  set : @okf.DocumentSet,
  source : @okf.StorePath, // guides/handbook.md
  target : @okf.StorePath, // out/handbook.docx
) -> Conversion raise ConvertError
```

These signatures are a proposal. `Conversion` has `plan()`, `losses()` and `is_portable()`, which is true when there is no loss. A caller shows the plan with `render`, shows the losses, and applies the plan through a store as it does for each other plan.

Alternative: a command `kb import` in this change. The command tree, the contract, the operation, the exit codes and the output forms of such a command are the same for each format, and OpenSpec has no command at this time. A command for Word only gives two formats two different entries. One later change can add the command for the two formats.

### FLOW-2. Markdown is the only stored form

The import writes Markdown, and each other part of Mission Control reads that Markdown. There is no structure provider for a `.docx` file and no stored tree of our own between the two formats. The Word tree of `docx2html` lives only during one call.

This follows the read model of `add-resource-read-model`, in which a structure provider for each media type owns the parts of a resource. A Word document gets its parts from the Markdown provider, after the import.

Alternative: a neutral content model, such as the document type of Docling, that the two formats convert to and from. It gives a second form to store, to version and to keep in step with the Markdown file, and no rule or view reads it at this time.

The owner confirmed this decision on 2026-12-07.

### MOD-1. The adapter is a module of its own

The code is in a new published module, `moonrockz/okf-docx`, at `pkgs/okf-docx`. It depends on `moonrockz/okf` for the plan and the document set, on `moonrockz/mdc` for the Markdown tree, and on `moonbitlang/docx2html`.

Alternative: a package `pkgs/okf/docx` of `moonrockz/okf`, as `pkgs/okf/openspec` is. Then each user of `moonrockz/okf` gets `moonbitlang/docx2html`, `moonbitlang/ooxml` and their later versions in its dependency set. `docx2html` moves fast: versions 0.7.2, 0.7.3 and 0.8.0 changed its dependencies, and 0.8.0 uses `moonbitlang/core/archive/zip`, which is an experimental package of the core library. A problem in that chain must not stop a user who validates a knowledge base and has no Word file.

The cost is the release work of one more module: `moon.work`, `tests/moon.mod`, the publish list and the release documents.

### LIB-1. docx2html reads and writes the package

The adapter uses `read_docx_with_messages` for the import and `write_docx` for the export. It uses no command package and no file access of `docx2html`.

The published 0.8.0 names `moonbitlang/async@0.22.9` as a dependency, for its command packages. The repository at commit `3ca18ef` does not. The workspace has `moonbitlang/async@0.22.10`. Assumption: the workspace resolves the two to one version. Task 1.2 proves it with `mise run validate:versions` and a build.

### IMP-1. The import has its own Markdown writer

The adapter walks the Word tree and writes the Markdown text itself. It does not use `convert_to_markdown`.

`convert_to_markdown` loses each table and puts a backslash before each period, as the scratch run showed. Its form is the form of an HTML converter, and a person must read and edit the result in a knowledge base. An own writer also gives one canonical form, which RT-1 needs.

The canonical form:

- One empty line between two blocks. `LF` line ends on each system. One `LF` at the end.
- ATX headings. `-` for a bullet item, and `1.`, `2.` and so on for ordered items. A nested item is indented by the width of the marker of its parent.
- `**` for strong emphasis, `*` for emphasis and `~~` for strikethrough. Spaces at the two ends of a run go outside the markers. Two runs side by side with equal formatting become one.
- A pipe table with one line for each row. The first row is the header row.
- A backslash before each character that Markdown reads as markup at that place: for example `*`, `_`, `` ` ``, `[`, `<` and `\` in text, `|` in a cell, and `#`, `>`, `-`, `+` or a number with a period at the start of a block.

### IMP-2. The map from the Word tree to Markdown

| Word | Markdown | Loss |
| --- | --- | --- |
| Paragraph with the style identifier `Heading1` to `Heading6`, or the style name `heading 1` to `heading 6` in upper or lower case | Heading of that level | None |
| Other paragraph with content | Paragraph | The style, when it is not `Normal` or `ListParagraph`. Alignment and indentation |
| Empty paragraph | Nothing | None |
| Paragraph with list numbering | List item, ordered or bullet, nested by level | None |
| Bold, italic, struck run | `**`, `*`, `~~` | None |
| Underline, font, size, color, highlight, capitals, superscript, subscript | Text | One loss kind for each |
| Line break | Hard line break | None |
| Tab | One space | Tab |
| Page break, column break | Nothing | Break |
| Hyperlink with an address | Link | None |
| Hyperlink to a bookmark only | Text | Link without address |
| Table, cells of one paragraph, no span | Pipe table | None |
| Cell with more than one paragraph, cell with a span, table in a cell | Text of the cell in one cell, paragraphs joined with a space | One loss kind for each |
| PNG, JPEG, GIF image | File in the media folder and a Markdown image | None |
| Image of a different type, linked image | Alternative text | Image type, or the message of the reader |
| Footnote, endnote | `[^n]` and a definition at the end | None on the import |
| Comment | Nothing | Comment |
| Message of the reader | Nothing | The message |

In the example, the plan creates `guides/handbook.md` and `guides/handbook-media/image-1.png`, and the losses are `Comment: 1`.

### IMP-3. Pictures are files next to the document

An image becomes the file `<stem>-media/image-<n>.<ext>` next to the target, with `n` from 1 in the order of the document. The Markdown image has the relative path, so the document also shows its pictures in a different tool.

A new import can have fewer pictures. The plan then deletes each file `image-<n>` with one of the three extensions that is in the media folder and that the import does not write. It touches no other file of that folder.

Alternative: the bytes as a `data:` address in the Markdown text. The text then has megabytes that a person cannot read, and a comment cannot be on it: `add_comment` and `read_document_text` refuse a file of more than 2 MiB.

### IMP-4. The frontmatter of the target stays

When the target exists, the import keeps its frontmatter block byte for byte and replaces the body. When the target does not exist, the document has no frontmatter and is a `NonConcept` until a person gives it a `type`.

In the example, the second import updates the body of `guides/handbook.md` with the third step. `type: Guide` stays.

The import writes `Create` for a new file and `Update` with the text before and after for a file that exists. It thus differs from `import_openspec`, which gives `Create` in each case. The dry run then says `update`, and an import that changes nothing gives an empty plan.

Alternative: the import writes frontmatter from the properties of the Word file. Each team has its own vocabulary of types, and the title is already the first heading.

### EXP-1. The map from the Markdown tree to the Word tree

The writer of `docx2html` refuses a tree that it cannot write. The map must thus give only what the writer accepts, for each Markdown document.

| Markdown | Word | Loss |
| --- | --- | --- |
| Heading of level `n` | Paragraph with the style identifier `Heading<n>` | None |
| Paragraph | Paragraph without a style | None |
| Strong emphasis, emphasis, strikethrough | Bold, italic, struck run | None |
| Hard line break | Line break | None |
| Line end in a paragraph | One space | None |
| Link, autolink | Hyperlink | None. A link without an address becomes text, with a loss |
| List item of level 1 to 9 | Paragraph with numbering | Deeper item at level 9. Second and later block of an item without numbering. A first number that is not 1 |
| Table | Table, first row as header, each row filled to the width of the header | Column alignment |
| Image with a relative path to a PNG, JPEG or GIF file of the set | Image with the bytes | None |
| Other image, missing file, file whose first bytes are not of its type | Alternative text | Image |
| Code block, code span | Text in the font `Courier New`. Lines of a block have line breaks | Code |
| Block quote | Its blocks | Block quote |
| Footnote definition, footnote reference, formula | Source text | One loss kind for each |
| Raw HTML, thematic break | Nothing | One loss kind for each |
| Frontmatter | Nothing | None |
| Control character that XML cannot hold | Nothing | Control character |

A block quote cannot keep a visible form, because the writer accepts neither indentation nor a quote style. `@mdc` gives no inline for a footnote reference, so the export cannot make a Word footnote at this time, although the writer has `write_docx_with_annotations`.

Frontmatter is not a loss. It is data of the knowledge base about the document, not content of the document, and IMP-4 keeps it on the way back.

Assumption: `@mdc` gives a link by reference with the address of its definition. Task 4.1 proves it. If it does not, such a link becomes text with a loss.

If the writer still refuses a tree, the export gives the error `WriterRefused` with the message of the writer and no plan. A law (RT-1) shows that this does not occur for generated documents.

### EXP-2. The export replaces the file

The export writes a new, complete package. When `out/handbook.docx` exists, the plan replaces all its bytes. The comments, the styles, the headers and the tracked changes of the old file are gone. The owner selected this level.

`docx2html` also has functions that change a package in place, such as `write_docx_with_comments` and the paragraph insert functions. They are not used. A merge needs a map between the paragraphs of the two formats and a rule for each conflict, which is a different design.

### EDIT-1. A plan can update a binary file

`FileChange` gets one alternative:

```moonbit
UpdateBinary(path~ : @okf.StorePath, before~ : Bytes, after~ : Bytes)
```

It is the binary form of `Update`:

- The constructor of `EditPlan` leaves it out when `before` and `after` are equal.
- Two changes of one path in one plan become one. `CreateBinary` then `UpdateBinary` is `CreateBinary` with the last bytes. Two `UpdateBinary` changes keep the first `before` and the last `after`.
- `render` shows `update <path> (binary, <n> bytes to <m> bytes)`.
- `apply` writes `after` with `write_bytes`, and `apply_to` puts `after` into the set.

The export gives `CreateBinary` for a new file and `UpdateBinary` for a file that exists. The import does the same for a picture.

Alternative: `CreateBinary` for a file that exists. It already writes over the file. But the dry run then says `create` for a file that the plan destroys, and a plan cannot see that the bytes are equal, so each export writes the file again.

Alternative: `Delete` and then `CreateBinary`. The constructor keeps one change for each path, so the two become one `CreateBinary`. The pair cannot be in a plan.

Alternative: a digest of the old bytes in place of the bytes. The document set already holds the bytes, and `Update` holds the old text.

`FileChange` is `pub(all)`, so the new alternative breaks a `match` without a wildcard in the code of a user. In this repository, the matches are in `pkgs/okf/edit/plan.mbt` and `pkgs/okf/provider/provider.mbt`.

### LOSS-1. Losses are a value

A loss has a kind and a count. The kinds are one union with the cases of the two tables above, and one case that carries a message of the reader. The list has a fixed order, so that equal input gives an equal list.

The losses are a part of the result, not a log and not a finding of a rule. A caller decides what to do with them: show them, refuse an export that is not portable, or continue.

### RT-1. The round trip is exact for portable content

A document is portable when the import or the export records no loss for it. The specification gives the list of portable content.

Three laws, in `tests/okf-docx-laws/`, with a generator of portable Markdown documents:

- `import(export(m))` to a new path, then a second `export` of that result, gives the bytes of the first export.
- For a document `c` that the import wrote, `import(export(c))` gives the text of `c`.
- For each generated Markdown document, also with content that is not portable, the export gives a plan and does not fail, and the text of the Word tree has each word of the Markdown text that the export keeps. The export leaves out raw HTML, thematic breaks and the frontmatter (the requirements of `okf/docx`), so the law does not look for their words.

A round trip of content that is not portable is not exact. A code block comes back as a paragraph. A Word file that came from a person comes back without its styles. The losses tell the person before the file is written.

The canonical form of IMP-1 is thus a format on disk. A change to it changes the text of each imported document at the next import.

### CMT-1. Comments stay with the Markdown document

A comment of Mission Control is on the Markdown document, not on the Word file. In the example, Bao selects the sentence in `Source` mode. His comment is on `guides/handbook.md` and has the quote `Deploy on **Tuesday**`, which is Markdown source text, with a little text before and after.

- A new import updates the file at the same path. The binding of the document stays, so each comment on the full document stays.
- A comment on a range finds its quote in the new text when the sentence did not change. The Markdown writer is deterministic, so unchanged text of the Word file gives unchanged Markdown text. `Source` mode then marks the range. `Structured` and `Preview` mode highlight `Deploy on Tuesday` in its paragraph, because the plain text of the quote occurs one time in that block.
- A new import can put the same words a second time into that paragraph. The comment stays anchored, and `Structured` and `Preview` mode then show a pin in the margin of the paragraph in place of the highlight.
- When the sentence changed in the Word file, the comment is orphaned. The `Comments` tab shows its quote with a notice that the text changed, and no mode marks it. This is the same as after an edit by hand.
- The anchor reads the source text, not the rendered text. A quote that includes `**` or a backslash thus depends on the canonical form. A change to the form orphans such a comment and removes its mark in each mode, also when the rendered words are the same. This is one more reason to keep that form stable.
- The import and the export read and write no comment log. The export writes no comment of Mission Control into the Word file, and the import makes no comment of Mission Control from a comment of the Word file.

### SEC-1. A Word file is input that is not trusted

A `.docx` file is a ZIP archive of XML files, and it can come from a person outside the team.

- The adapter refuses a source of more than 16 MiB before it reads the archive.
- The adapter first reads the archive with `read_all` and the limits of 256 MiB in total and 4096 entries. `docx2html` alone uses the default limits of 2 GiB. The archive is thus read two times, which is acceptable for 16 MiB.
- The adapter never sets `external_file_access`. A picture that is a link to a file or to an address becomes a message of the reader, and thus a loss.
- The adapter writes only below the folder of the target: the Markdown document and the files `image-<n>` of the media folder. The names come from the adapter, not from the Word file.

The adapter package must permit the experimental package `moonbitlang/core/archive/zip` in its `moon.pkg`.

### TEST-1. The worked example is the acceptance test

- Acceptance, in `tests/okf-docx-acceptance/`, through an in-memory store: import `handbook.docx`, apply, add frontmatter, import a new version, export, apply, and read the Word file again. Each step of the example is one scenario.
- Acceptance: a Word file with a link to an external picture, a file of plain text with the name `handbook.docx`, and an archive that is larger than the limits after decompression.
- Fixtures, in `tests/okf-docx-fixtures/`: the files of the example. A test helper makes them with the authoring functions of `docx2html`, so that each one has known content. Three more files have the same content and come from Microsoft Word, LibreOffice Writer and an export of Google Docs. An agent cannot make these three.
- Laws: the three laws of RT-1, the escape of text (`text(parse(write(t)))` is `t`), and equal results for equal input. All run on four targets.
- Unit tests for each row of the two tables.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A later version of `docx2html` breaks a target or changes the bytes of `write_docx` | The version is pinned. The laws run on four targets. The module of its own (MOD-1) keeps the problem away from `moonrockz/okf`. |
| A Word file from a real program has content that the reader gives in a form that the tables do not name | Each message of the reader is a loss. The three fixtures from real programs show the common cases. |
| The archive lies about its sizes | `read_all` with limits refuses an exceeded limit before it accepts the data, by its documentation. Task 3.4 proves it with a test file. |
| A change to the canonical form moves each imported document and can orphan range comments (CMT-1) | The form is a format on disk (RT-1). A change to it needs an adversarial review. |
| The `Structured` and `Preview` modes of the web UI show an imported document in a different form: a backslash before an escaped character, `~~` around struck text, `!` and a link for a picture, and a nested list as one level | `Source` mode shows the exact text, and `@mdc` reads the full form for the rules and the export. This change does not change the web UI. An open question asks for the decision. |
| A person edits the Markdown document, and a new import replaces the body | The dry run shows the update with its lines. Git has the old text. The import does not merge. |
| An export destroys a Word file that a person edited | The dry run shows `update` with the two sizes. The proposal states the level. |
| `Courier New` is not on the machine of the reader | Word then uses a different font. The text is complete. |
| An imported Markdown document is larger than 2 MiB | Comments are then not available for it, as for each document of that size: `add_comment` refuses the file for a comment on the document and for a comment on a range. Pictures are files, so the text stays small. |
| The new alternative of `FileChange` breaks the code of a user | The proposal marks it. The module is below version 1. |

## Open Questions

- Who supplies the three fixtures from Microsoft Word, LibreOffice Writer and Google Docs? Without them, the acceptance suite reads only files that `docx2html` wrote.
- Is 16 MiB the correct limit for the source? The value is one constant.
- Does a later change give the export real Word footnotes? It needs an inline for a footnote reference in `@mdc`.
