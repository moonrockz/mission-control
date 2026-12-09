# resource/structure Specification

## Purpose

Give each resource an outline: an ordered tree of its parts, which a structure provider for the media type of the resource finds. Classifiers, rules and the web UI refer to a part by its key and find its text by its selector, so they do not find the parts a second time.

Example, for a Markdown text with the lines `## ADDED Requirements`, `### Requirement: Score floor`, one paragraph and `#### Scenario: Low score`:

| Key | Kind | Title |
| --- | --- | --- |
| `0` | section, level 2 | `ADDED Requirements` |
| `0.0` | section, level 3 | `Requirement: Score floor` |
| `0.0.0` | paragraph | |
| `0.0.1` | section, level 4 | `Scenario: Low score` |

## Requirements

### Requirement: Structure provider contract
The library SHALL define an open structure provider contract. A structure provider SHALL name one media type and SHALL give, for the text of a resource of that media type, the outline of the resource.

#### Scenario: Provider in a different module
- **WHEN** a module outside `moonrockz/resource` implements the contract for the media type `text/markdown`
- **THEN** a caller gets an outline from that provider with no change to `moonrockz/resource`

### Requirement: One provider for each media type
The provider registry SHALL hold at most one structure provider for each media type. IF a caller adds a second provider for a media type, THEN the provider registry SHALL return a typed error that names the media type.

#### Scenario: Second Markdown provider
- **WHEN** a caller adds two providers for `text/markdown` to one registry
- **THEN** the registry returns an error that names `text/markdown`, and it keeps the first provider

### Requirement: Provider for a path
A structure provider SHALL name the file extensions of its media type. WHEN a caller asks the provider registry for the provider of a path, the provider registry SHALL compare the extension of the path, in ASCII lower case, with the extensions of each provider. IF a caller adds a provider that names an extension, in ASCII lower case, that a provider of the registry already names, THEN the provider registry SHALL return a typed error that names the extension and SHALL keep the first provider.

#### Scenario: Extension in upper case
- **WHEN** a caller asks for the provider of `docs/Guide.MD` and the Markdown provider names the extension `md`
- **THEN** the registry gives the Markdown provider

#### Scenario: Two media types with one extension
- **WHEN** a caller adds a provider for `text/markdown` and then a provider for `text/x-team-markdown`, and each names the extension `md`
- **THEN** the registry returns an error that names `md`, and it gives the provider for `text/markdown` for `guide.MD`

### Requirement: Resource without a provider
IF the provider registry has no provider for a resource, THEN the library SHALL give an outline without parts for that resource.

#### Scenario: Image file
- **WHEN** a caller asks for the outline of `docs/diagram.png` and no provider names the extension `png`
- **THEN** the outline has no part and the caller gets no error

### Requirement: Outline order and part keys
The outline SHALL be an ordered tree of parts. Each part SHALL have a part key that gives the place of the part in the tree, as the index of the part at each level from the root with a period between the indexes. The order of the part keys SHALL be the order of the parts in the resource.

#### Scenario: Key of a nested part
- **WHEN** the first part of an outline has three parts
- **THEN** the third of them has the key `0.2`, and `0.2` sorts after `0.1` and before `1`

### Requirement: Part kinds
Each part SHALL have one part kind. The part kind SHALL be a section with a level, a heading with a level, a paragraph, a list, a list item, a table, a code block, a quote, or a custom kind with a name.

#### Scenario: Kind that the list does not have
- **WHEN** a provider for a format with slides gives a part for a slide
- **THEN** the part has a custom kind with the name `slide`

### Requirement: Part selectors
Each part SHALL have one selector that finds the part in the resource. The selector SHALL be a range of the text of the resource, or a value in a named scheme. The library SHALL keep a value in a named scheme unchanged and SHALL NOT read it.

#### Scenario: Selector in a named scheme
- **WHEN** a provider gives a part with the scheme `office.selector/1` and the value `/docx/body/p[1]`
- **THEN** the outline keeps the scheme and the value, and a caller reads the same two texts from the part

### Requirement: Nested ranges
WHEN the selectors of a part and of its parent are ranges of text, the outline SHALL keep the range of the part inside the range of its parent. The outline SHALL keep the ranges of the parts of one parent in order and without overlap. IF a provider gives parts that break one of these rules, THEN the outline SHALL return a typed error that names the part key.

#### Scenario: Part outside its parent
- **WHEN** a provider gives a part with the range 40 to 60 below a parent with the range 10 to 50
- **THEN** the outline returns an error that names the key of the part

### Requirement: Ranges inside the text
The outline SHALL hold the length of the text of the resource in code points. IF a provider gives a part whose range ends after that length, THEN the outline SHALL return a typed error that names the part key.

#### Scenario: Range after the end of the text
- **WHEN** a provider gives one part at the root with the range 0 to 2 for the text `x`
- **THEN** the outline returns an error that names the part `0`

### Requirement: Text in no part
The library SHALL accept an outline that has no part. The library SHALL accept an outline in which a range of the text of the resource is in no part.

#### Scenario: Text between two parts
- **WHEN** a provider gives two parts at the root with the ranges 0 to 10 and 12 to 20, for a text of 30 code points
- **THEN** the outline has the two parts, and the code points from 10 to 12 and from 20 to 30 are in no part

#### Scenario: Outline of an empty text
- **WHEN** a provider gives no part for an empty text
- **THEN** the library makes an outline without parts and returns no error

### Requirement: Section titles
A part of the kind section SHALL have a title. A part of each other kind SHALL have no title.

#### Scenario: Paragraph
- **WHEN** a caller reads the title of a paragraph part
- **THEN** the part gives no title

### Requirement: Same text, same outline
A structure provider of the library SHALL give equal outlines for equal texts. The structure provider of an extension SHALL give the extension equal requests for equal texts, and SHALL give equal outlines for equal replies.

#### Scenario: Two calls
- **WHEN** a caller gives the same text to the Markdown provider two times
- **THEN** the two outlines are equal, with equal keys, kinds, titles and selectors

#### Scenario: Two calls of an extension with one text
- **WHEN** a caller asks the provider of `team-notes` for the outline of the same text two times, and the guest gives the same reply two times
- **THEN** the two requests have equal bytes, and the two outlines are equal, with equal keys, kinds, titles and selectors

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-notes` adds the number of its earlier calls to the title of each section, and a caller asks the provider for the outline of the same text two times through one call port
- **THEN** the two requests have equal bytes, the two outlines have different titles, and the provider returns no error

### Requirement: Markdown sections
The Markdown provider SHALL make a section for each heading that is a direct child of the document. The section SHALL start at its heading and SHALL end before the next such heading with the same level number or a smaller level number, or at the end of the text. A section that starts inside a different section SHALL be a part of that section.

#### Scenario: Three headings
- **WHEN** a text has the headings `## A`, `### B` and `## C` in this order
- **THEN** the outline has the sections `A` and `C` at the root, and the section `B` is a part of `A`

### Requirement: Markdown headings in a quote or a list item
The Markdown provider SHALL make no section for a heading in a block quote or in a list item. The Markdown provider SHALL make, for such a heading, a part of the kind heading with the level of the heading, as a part of that block quote or list item.

#### Scenario: Heading in a block quote
- **WHEN** a text has the lines `> preface`, `>`, `> ## Quoted` and `> body`, then an empty line and the line `outside`
- **THEN** the outline has a quote part and then a paragraph part at the root, the quote part has a paragraph, a heading of level 2 and a paragraph as its parts, and the outline has no section

#### Scenario: Heading in a list item
- **WHEN** a list item has the paragraph `item`, then the heading `## In item` and then the paragraph `text`
- **THEN** the list item part has a paragraph, a heading of level 2 and a paragraph as its parts, and the outline has no section

### Requirement: Markdown section titles
The Markdown provider SHALL give, as the title of a section, the source text of its heading after the `#` marks, without white space at the start and at the end.

#### Scenario: Backticks in a heading
- **WHEN** a text has the heading ``### Requirement: `Score` floor``
- **THEN** the title of the section is ``Requirement: `Score` floor``, with the backticks

### Requirement: Markdown blocks
The Markdown provider SHALL make a part for each paragraph, list, list item, table, code block and block quote of the text. Each of these parts SHALL be a part of the nearest section, list, list item or block quote that contains it, or a part at the root when none contains it.

#### Scenario: List in a section
- **WHEN** the section `Scenario: Low score` has a list with two items
- **THEN** the section has one list part, and the list part has two list item parts

#### Scenario: Paragraph in a list item
- **WHEN** a list has the item `- **WHEN** a score is 80`
- **THEN** the list item part has one paragraph part

### Requirement: Markdown tables
The Markdown provider SHALL make one part of the kind table for a table of the text, and SHALL make no paragraph part for the lines of that table.

#### Scenario: Table in a section
- **WHEN** a section has a table with a header row, a delimiter row and one more row
- **THEN** the section has one table part and no paragraph part for those three lines

### Requirement: Markdown blocks without a part
The Markdown provider SHALL make no part for an HTML block, a thematic break, a link reference definition, a math block or a footnote definition.

#### Scenario: Thematic break between two paragraphs
- **WHEN** a section has a paragraph, an empty line, the line `***`, an empty line and a second paragraph
- **THEN** the section has two paragraph parts and no part of its own for the line `***`, and the range of the section holds that line

### Requirement: Markdown ranges of lists and list items
The Markdown provider SHALL give a list item the range from the start of its first block to the end of its last block, without the list marker. The Markdown provider SHALL give each part that has parts a range that holds the range of each of its parts.

#### Scenario: List item without its marker
- **WHEN** a list has the item `- **WHEN** a score is 80`
- **THEN** the range of the list item part starts at the first `*` mark and ends after `80`

#### Scenario: List item with a later block
- **WHEN** a list has one item with the paragraph `item`, then the heading `## In item` and then the paragraph `text`
- **THEN** the range of the list part and the range of the list item part end at the end of `text`

### Requirement: Heading marks in a code block
The Markdown provider SHALL NOT make a section from a line inside a code block.

#### Scenario: Comment line in a fenced block
- **WHEN** the section `Purpose` has a fenced code block with the line `# METADATA`
- **THEN** the outline has no section with the title `METADATA`, and the code block is one part of the section `Purpose`

### Requirement: Markdown frontmatter
The Markdown provider SHALL make no part for the frontmatter block of a document. The Markdown provider SHALL count the characters of the frontmatter block in each range that it gives.

#### Scenario: Document with frontmatter
- **WHEN** a document has a frontmatter block of 40 code points and then the heading `# Title`
- **THEN** the outline has one section, and its range starts at 40

#### Scenario: Document with only frontmatter
- **WHEN** a document has a frontmatter block and no other line
- **THEN** the outline has no part, and the provider returns no error

### Requirement: Ranges in the text of comments
The Markdown provider SHALL give each range in code points of the text of the document, without a byte order mark at the start and with each `CRLF` as `LF`.

#### Scenario: Same sentence in a comment and in a part
- **WHEN** a comment is on the full text of a paragraph, and the file of the document has `CRLF` line ends
- **THEN** the range of the comment is equal to the range of the paragraph part

### Requirement: Markdown text with an error
IF the Markdown provider cannot read a text, THEN the Markdown provider SHALL return a typed error that names the problem, and SHALL give no outline.

#### Scenario: Frontmatter that is not valid
- **WHEN** a document has a frontmatter block that is not valid YAML
- **THEN** the provider returns an error that names the frontmatter and the position of the problem, and it gives no outline

### Requirement: Structure provider of an extension
The library SHALL give a structure provider for an extension, from the name of the extension, one media type, one or more file extensions and a set of extensions. WHEN a caller asks that provider for the outline of a text, the provider SHALL ask the set for the extension, SHALL call the extension with the outline request of the capability `resource/extensions`, and SHALL give the outline of the reply.

#### Scenario: Outline of a release note
- **WHEN** the extension `team-notes` is loaded, its provider names `text/x-team-notes` and `tnote`, and a caller asks the provider for the outline of the text `Fixes\nNo crash on start.`
- **THEN** the outline has the part `0`, a section with the title `Fixes` and the range 0 to 24, and the part `0.0`, a paragraph with the range 6 to 24

#### Scenario: Provider that no caller asks
- **WHEN** a caller makes the provider of `team-notes` and asks it for no outline
- **THEN** the set of extensions gets no question about `team-notes`

### Requirement: Extension that gives no outline
IF the set of extensions says that the extension of a structure provider is unavailable or that no extension has the name, the call ends with a call error, or the library refuses the reply, THEN the provider SHALL return the typed error of a structure provider that cannot read a text, with the media type and a message that names the extension and the cause, and SHALL give no outline.

#### Scenario: Extension without a permit
- **WHEN** `team-notes` is unavailable because it has no permit, and a caller asks its provider for an outline
- **THEN** the provider returns an error with the media type `text/x-team-notes` and a message that names `team-notes` and the permit

#### Scenario: Error of the guest
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading` for a text
- **THEN** the provider returns an error with a message that names `team-notes` and `line 3: no heading`

#### Scenario: Reply with a range after the end of the text
- **WHEN** the reply of `team-notes` has a part with a range after the end of the text
- **THEN** the provider returns an error with a message that names `team-notes` and the outline rule, and a caller gets no part of that reply

#### Scenario: Call that reaches the time limit
- **WHEN** the call of `team-notes` ends with the cause of the time limit
- **THEN** the provider returns an error with a message that names `team-notes` and the time limit

### Requirement: Provider registry with extensions
The library SHALL make a provider registry from a registry of built-in providers and a list of structure declarations: the built-in providers first, then the provider of each declaration in the order of the extension names. IF a declaration names a media type or a file extension, in ASCII lower case, that an earlier provider names, THEN the library SHALL add no provider for that declaration, and SHALL return a typed problem that names the extension and the media type or the file extension.

#### Scenario: Markdown and one extension
- **WHEN** a caller makes a registry from the default Markdown registry and the declaration of `team-notes` for `text/x-team-notes` and `tnote`
- **THEN** the registry gives the Markdown provider for `docs/guide.md` and the provider of `team-notes` for `releases/1.4.TNOTE`

#### Scenario: Extension that names the extension of Markdown
- **WHEN** the declaration of `team-notes` names the file extension `md`
- **THEN** the registry gives the Markdown provider for `docs/guide.md`, has no provider of `team-notes`, and the caller gets a problem that names `team-notes` and `md`

#### Scenario: Two extensions for one media type
- **WHEN** the declarations of `alpha-notes` and `team-notes` each name the media type `text/x-team-notes`
- **THEN** the registry has the provider of `alpha-notes`, and the caller gets a problem that names `team-notes` and `text/x-team-notes`

### Requirement: Structure declaration of a path
The library SHALL give, for the same built-in providers, the same structure declarations and a path, the extension whose provider the registry has for the file extension of that path, and SHALL ask the set of extensions no question for this. WHEN no provider has that file extension and a refused declaration names it, the library SHALL give the typed problem of that declaration.

#### Scenario: Path of a registered declaration
- **WHEN** the declaration of `team-notes` names `tnote`, and a caller asks for the path `releases/1.4.TNOTE`
- **THEN** the library gives `team-notes`, and the set of extensions gets no question

#### Scenario: Markdown path and a declaration that names the extension of Markdown
- **WHEN** the declaration of `team-notes` names the file extensions `tnote` and `md`, and a caller asks for the path `docs/guide.md`
- **THEN** the library gives no extension and no problem

#### Scenario: Path of a refused declaration
- **WHEN** the declaration of `team-notes` names the file extensions `tnote` and `md`, and a caller asks for the path `releases/1.4.tnote`
- **THEN** the library gives no extension, and gives the problem that names `team-notes` and `md`

#### Scenario: Path that no declaration names
- **WHEN** the declaration of `team-notes` names `tnote`, and a caller asks for the path `data/table.csv`
- **THEN** the library gives no extension and no problem
