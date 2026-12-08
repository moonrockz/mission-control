# Spec Delta

## Purpose

Lets a person bring a Word document into a knowledge base as a Markdown document, and write a Word document from a Markdown document. Each direction gives an edit plan and a list of losses, and writes nothing until a caller applies the plan.

The two formats share only a part of their content. The portable content is:

- headings of level 1 to 6, paragraphs, strong emphasis, emphasis, strikethrough and hard line breaks
- links that have an address
- ordered lists and bullet lists of at most 9 levels, in which each item is one paragraph
- tables in which each cell is one paragraph and no cell spans a row or a column
- PNG, JPEG and GIF images

Content outside this set is a loss in one direction or in the two directions. A loss is a kind of content of the source that the result does not have, or has in a different form.

Running example: Ana imports `handbook.docx` to `guides/handbook.md`. The Word file has the title `Team handbook`, a list of two steps, a table, the picture `logo.png` and one comment of a reviewer. The plan creates `guides/handbook.md` and `guides/handbook-media/image-1.png`, and the losses name the comment. Ana adds `type: Guide` to the frontmatter. A later import of a new version of the Word file updates the body and keeps the frontmatter.

## ADDED Requirements

### Requirement: Word import plan
WHEN a caller imports a Word file of a document set to a target path, the library SHALL return an edit plan that writes one Markdown document at the target path, and SHALL write nothing. IF the target path does not have a Markdown file name, THEN the library SHALL return a typed error and no plan.

#### Scenario: Import of the handbook
- **WHEN** a caller imports `handbook.docx` to `guides/handbook.md` in a document set that has no file at that path
- **THEN** the plan creates `guides/handbook.md`, and the document set has no new file before the caller applies the plan

#### Scenario: Target that is not Markdown
- **WHEN** a caller imports `handbook.docx` to `guides/handbook.txt`
- **THEN** the library returns a typed error that names the target path, and no plan

### Requirement: Word headings, paragraphs and emphasis in Markdown
The library SHALL write a Word paragraph that has a heading style of level 1 to 6 as a Markdown heading of the same level, and each other paragraph that has content as a Markdown paragraph. The library SHALL write bold text as strong emphasis, italic text as emphasis, struck text as strikethrough, and a line break of Word as a hard line break.

#### Scenario: Heading by style identifier
- **WHEN** a Word paragraph has the style identifier `Heading2` and the text `Releases`
- **THEN** the Markdown document has the line `## Releases`

#### Scenario: Heading by style name
- **WHEN** a Word paragraph has no heading style identifier and has the style name `heading 1`
- **THEN** the Markdown document has a heading of level 1

#### Scenario: Bold word
- **WHEN** a Word paragraph has the text `Deploy on Tuesday` and the word `Tuesday` is bold
- **THEN** the Markdown paragraph is `Deploy on **Tuesday**`

#### Scenario: Empty paragraph
- **WHEN** a Word file has an empty paragraph between two paragraphs
- **THEN** the Markdown document has the two paragraphs and no third block

### Requirement: Word lists in Markdown
The library SHALL write each Word paragraph that has list numbering as one list item, ordered or bullet as the numbering says. The library SHALL nest each item by the level of the numbering.

#### Scenario: Ordered steps
- **WHEN** a Word file has two paragraphs with ordered numbering of level 1
- **THEN** the Markdown document has one ordered list with two items

#### Scenario: Nested bullet
- **WHEN** a Word paragraph with bullet numbering of level 2 follows a paragraph with bullet numbering of level 1
- **THEN** the second item is a nested item of the first item

### Requirement: Word links in Markdown
The library SHALL write a Word hyperlink that has an address as a Markdown link with the same text and the same address. The library SHALL write a hyperlink that has no address as its text, and SHALL record a loss.

#### Scenario: Link with an address
- **WHEN** a Word hyperlink has the text `the wiki` and the address `https://example.org/wiki`
- **THEN** the Markdown document has `[the wiki](https://example.org/wiki)`

#### Scenario: Link to a bookmark
- **WHEN** a Word hyperlink points only to a bookmark of the same file
- **THEN** the Markdown document has the text of the hyperlink without a link, and the losses name the hyperlink

### Requirement: Word tables in Markdown
The library SHALL write a Word table as a Markdown table in which the first row is the header row and each cell is one line. WHEN a cell has more than one paragraph or spans more than one row or column, the library SHALL write the text of the cell in one cell and SHALL record a loss.

#### Scenario: Plain table
- **WHEN** a Word table has two rows of two cells, and each cell has one paragraph
- **THEN** the Markdown table has a header row with the text of the first row and one body row with the text of the second row

#### Scenario: Merged cell
- **WHEN** a cell of a Word table spans two columns
- **THEN** the Markdown table has the text of the cell in the first of the two columns and an empty cell in the second column, and the losses name the span

### Requirement: Word images as files
The library SHALL write each PNG, JPEG and GIF image of a Word file as a file `image-<n>` with the extension of its type, in the folder next to the target that has the stem of the target and the suffix `-media`. The library SHALL write a Markdown image with the alternative text and the relative path of that file. The library SHALL write an image of a different type as its alternative text, and SHALL record a loss.

#### Scenario: Picture of the handbook
- **WHEN** a caller imports `handbook.docx`, which has one PNG image with the alternative text `Logo`, to `guides/handbook.md`
- **THEN** the plan creates `guides/handbook-media/image-1.png` with the bytes of the image, and the Markdown document has `![Logo](handbook-media/image-1.png)`

#### Scenario: Image of a different type
- **WHEN** a Word file has an EMF image with the alternative text `Chart`
- **THEN** the Markdown document has the text `Chart`, the plan has no file for the image, and the losses name the image type

### Requirement: Stale image files of an import
WHEN the document set has a file `image-<n>` in the media folder of the target and the import does not write that file, the library SHALL add the deletion of that file to the plan.

#### Scenario: New version with fewer pictures
- **WHEN** the document set has `guides/handbook-media/image-1.png` and `guides/handbook-media/image-2.png`, and the new version of `handbook.docx` has one image
- **THEN** the plan deletes `guides/handbook-media/image-2.png`

#### Scenario: Other file in the media folder
- **WHEN** the media folder of the target has the file `notes.txt`
- **THEN** the plan has no change for `notes.txt`

### Requirement: Word notes as Markdown footnotes
The library SHALL write each footnote and each endnote of a Word file as a Markdown footnote: a reference at the place of the note, and a definition with the text of the note after the last block of the document.

#### Scenario: One footnote
- **WHEN** a Word paragraph has a footnote with the text `See the release guide.`
- **THEN** the Markdown paragraph has the reference `[^1]`, and the document ends with the definition `[^1]: See the release guide.`

### Requirement: Word text without Markdown meaning
The library SHALL escape each character of the text of a Word file that Markdown reads as markup, so that a Markdown parser gives the same text as the Word file.

#### Scenario: Asterisks and underscores
- **WHEN** a Word paragraph has the text `2 * 3 * 4 and a_b_c`
- **THEN** a Markdown parser reads the paragraph of the result as the same text, with no emphasis

#### Scenario: Text that looks like a heading
- **WHEN** a Word paragraph without a heading style starts with `# `
- **THEN** a Markdown parser reads the block of the result as a paragraph that starts with `# `

### Requirement: Frontmatter of the import target
WHEN the target of an import is a Markdown document with frontmatter in the document set, the library SHALL keep the frontmatter and SHALL replace only the body. WHEN the target is not in the document set, the library SHALL write a document without frontmatter.

#### Scenario: New version of the Word file
- **WHEN** `guides/handbook.md` has the frontmatter `type: Guide`, and a caller imports a new version of `handbook.docx` to that path
- **THEN** the plan updates `guides/handbook.md`, and the new text starts with the same frontmatter

#### Scenario: First import
- **WHEN** a caller imports `handbook.docx` to a path that has no file
- **THEN** the new document starts with its first block and has no frontmatter

### Requirement: Losses of an import
The library SHALL return with the plan of an import the losses: each kind of content of the Word file that the Markdown document does not have, with the number of its occurrences. The losses SHALL include each warning of the Word reader.

#### Scenario: Comment and underline
- **WHEN** a caller imports a Word file that has one comment and two underlined words
- **THEN** the losses have the comment with the number 1 and the underline with the number 2, and the plan writes the Markdown document

#### Scenario: Portable document
- **WHEN** a caller imports a Word file that has only portable content
- **THEN** the losses are empty

### Requirement: Limits and refusals of an import
IF the source of an import is not a binary file of the document set, is larger than 16 MiB, or is not a Word package that the reader accepts, THEN the library SHALL return a typed error with the reason and SHALL return no plan. The library SHALL read no file and no address outside the bytes of the Word file.

#### Scenario: File that is too large
- **WHEN** a caller imports a Word file of 17 MiB
- **THEN** the library returns a typed error that names the limit, and no plan

#### Scenario: File that is not a Word package
- **WHEN** a caller imports a file `handbook.docx` whose bytes are plain text
- **THEN** the library returns a typed error with the reason of the reader, and no plan

#### Scenario: Linked picture
- **WHEN** a Word file has a picture that is a link to a file on a disk or to an address on a network
- **THEN** the library reads neither the file nor the address, and the losses name the picture

### Requirement: Decompression limits of an import
IF the parts of a Word file have more than 256 MiB in total after decompression, or the Word file has more than 4096 parts, THEN the library SHALL return a typed error that names the limit and SHALL return no plan.

#### Scenario: Small file that expands
- **WHEN** a caller imports a Word file of 1 MiB whose parts have 1 GiB after decompression
- **THEN** the library returns a typed error that names the limit of 256 MiB, and no plan

### Requirement: Word export plan
WHEN a caller exports a Markdown document of a document set to a target path with the extension `.docx`, the library SHALL return an edit plan that creates the Word file, or that replaces all the bytes of a file that exists at the target, and SHALL write nothing. IF the source is not a Markdown document of the document set, or the target has a different extension, THEN the library SHALL return a typed error and no plan.

#### Scenario: New Word file
- **WHEN** a caller exports `guides/handbook.md` to `out/handbook.docx` in a document set that has no file at that path
- **THEN** the plan creates `out/handbook.docx` as a binary file

#### Scenario: Word file that exists
- **WHEN** `out/handbook.docx` exists and has a comment and a header, and a caller exports `guides/handbook.md` to that path
- **THEN** the plan replaces the bytes of `out/handbook.docx`, and the new file has the content of the Markdown document and neither the comment nor the header

#### Scenario: Target with a different extension
- **WHEN** a caller exports `guides/handbook.md` to `out/handbook.doc`
- **THEN** the library returns a typed error that names the target path, and no plan

### Requirement: Markdown headings, paragraphs and emphasis in Word
The library SHALL write a Markdown heading as a Word paragraph with the heading style of the same level, and a Markdown paragraph as a Word paragraph. The library SHALL write strong emphasis as bold text, emphasis as italic text, strikethrough as struck text, a hard line break as a line break of Word, and a link as a hyperlink with the same text and the same address.

#### Scenario: Heading of level 2
- **WHEN** a Markdown document has the line `## Releases`
- **THEN** the Word file has a paragraph with the style identifier `Heading2` and the text `Releases`

#### Scenario: Link
- **WHEN** a Markdown paragraph has `[the wiki](https://example.org/wiki)`
- **THEN** the Word paragraph has a hyperlink with the text `the wiki` and the address `https://example.org/wiki`

### Requirement: Markdown lists and tables in Word
The library SHALL write each item of an ordered list or a bullet list as a Word paragraph with list numbering of the same kind and of the level of the item. WHEN an item is deeper than level 9, the library SHALL write the item at level 9 and SHALL record a loss. The library SHALL write a Markdown table as a Word table whose first row is a header row.

#### Scenario: Ordered list
- **WHEN** a Markdown document has an ordered list with two items
- **THEN** the Word file has two paragraphs with ordered numbering of level 1

#### Scenario: Table
- **WHEN** a Markdown table has a header row and one body row of two cells each
- **THEN** the Word table has two rows of two cells, and the first row is a header row

#### Scenario: Row with fewer cells
- **WHEN** a body row of a Markdown table has fewer cells than the header row
- **THEN** the Word table has empty cells at the end of that row

### Requirement: Markdown images in Word
WHEN a Markdown image has a relative path to a PNG, JPEG or GIF file of the document set, the library SHALL put the bytes of that file into the Word file with the alternative text of the image. WHEN a Markdown image has a different target, the library SHALL write the alternative text of the image as text and SHALL record a loss.

#### Scenario: Picture from the media folder
- **WHEN** `guides/handbook.md` has `![Logo](handbook-media/image-1.png)` and the document set has that file
- **THEN** the Word file has the image with the same bytes and the alternative text `Logo`

#### Scenario: Picture at a network address
- **WHEN** a Markdown image has the target `https://example.org/logo.png`
- **THEN** the Word file has the text `Logo` at the place of the image, the library reads no address, and the losses name the image

### Requirement: Markdown content without a Word form
The library SHALL write a code block and a code span as text in a fixed-width font, a block quote as its paragraphs, and a footnote and a formula as their source text. The library SHALL leave out raw HTML and thematic breaks. The library SHALL record a loss for each of these kinds, and SHALL return a plan for each Markdown document that the Markdown parser accepts.

#### Scenario: Code block
- **WHEN** a Markdown document has a fenced code block of two lines with the language `shell`
- **THEN** the Word file has the two lines in a fixed-width font, and the losses name the code block

#### Scenario: HTML comment
- **WHEN** a Markdown document has an HTML comment between two paragraphs
- **THEN** the Word file has the two paragraphs and no text of the comment, and the losses name the raw HTML

### Requirement: Frontmatter in an export
The library SHALL leave the frontmatter of a Markdown document out of the Word file, and SHALL record no loss for the frontmatter.

#### Scenario: Document with frontmatter
- **WHEN** a caller exports a Markdown document that has the frontmatter `type: Guide` and one paragraph
- **THEN** the Word file has the paragraph and no text of the frontmatter, and the losses are empty

### Requirement: Losses of an export
The library SHALL return with the plan of an export the losses: each kind of content of the Markdown document that the Word file does not have or has in a different form, with the number of its occurrences.

#### Scenario: Portable document
- **WHEN** a caller exports a Markdown document that has only portable content
- **THEN** the losses are empty

### Requirement: Equal results for equal input
The library SHALL give an equal plan and equal losses for an equal document set and equal paths, on the `wasm`, `wasm-gc`, `js` and `native` targets. WHEN the target of an import or of an export already holds the result, the library SHALL return an empty plan.

#### Scenario: Second export without a change
- **WHEN** a caller exports `guides/handbook.md` to `out/handbook.docx`, applies the plan, and exports the same document again
- **THEN** the second plan is empty

#### Scenario: Second import without a change
- **WHEN** a caller imports `handbook.docx` to `guides/handbook.md`, applies the plan, and imports the same file again
- **THEN** the second plan is empty

### Requirement: Round trip of portable content
WHEN an export of a Markdown document that an import wrote records no loss, and a caller imports the result of the export to the path of that document, the library SHALL return an empty plan. WHEN an export records no loss, and a caller imports the result and exports the new document to the same target, the library SHALL return an empty plan.

#### Scenario: Handbook to Word and back
- **WHEN** a caller exports `guides/handbook.md`, whose body an import wrote from portable content and whose frontmatter is `type: Guide`, and imports the new Word file to `guides/handbook.md`
- **THEN** the plan is empty

#### Scenario: Markdown to Word and back
- **WHEN** a caller exports a Markdown document with portable content, imports the Word file to a new path, and exports the new document to the path of the Word file
- **THEN** the last plan is empty
