# Spec Delta

## Purpose

Give each resource an outline: an ordered tree of its parts, which a structure provider for the media type of the resource finds. Classifiers, rules and the web UI refer to a part by its key and find its text by its selector, so they do not find the parts a second time.

Example, for a Markdown text with the lines `## ADDED Requirements`, `### Requirement: Score floor`, one paragraph and `#### Scenario: Low score`:

| Key | Kind | Title |
| --- | --- | --- |
| `0` | section, level 2 | `ADDED Requirements` |
| `0.0` | section, level 3 | `Requirement: Score floor` |
| `0.0.0` | paragraph | |
| `0.0.1` | section, level 4 | `Scenario: Low score` |

## ADDED Requirements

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
A structure provider SHALL name the file extensions of its media type. WHEN a caller asks the provider registry for the provider of a path, the provider registry SHALL compare the extension of the path, in ASCII lower case, with the extensions of each provider.

#### Scenario: Extension in upper case
- **WHEN** a caller asks for the provider of `docs/Guide.MD` and the Markdown provider names the extension `md`
- **THEN** the registry gives the Markdown provider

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
Each part SHALL have one part kind. The part kind SHALL be a section with a level, a paragraph, a list, a list item, a table, a code block, a quote, or a custom kind with a name.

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

### Requirement: Section titles
A part of the kind section SHALL have a title. A part of each other kind SHALL have no title.

#### Scenario: Paragraph
- **WHEN** a caller reads the title of a paragraph part
- **THEN** the part gives no title

### Requirement: Same text, same outline
A structure provider SHALL give equal outlines for equal texts.

#### Scenario: Two calls
- **WHEN** a caller gives the same text to the Markdown provider two times
- **THEN** the two outlines are equal, with equal keys, kinds, titles and selectors

### Requirement: Markdown sections
The Markdown provider SHALL make a section for each heading of the text. The section SHALL start at its heading and SHALL end before the next heading with the same number of `#` marks or with fewer `#` marks, or at the end of the text. A section that starts inside a different section SHALL be a part of that section.

#### Scenario: Three headings
- **WHEN** a text has the headings `## A`, `### B` and `## C` in this order
- **THEN** the outline has the sections `A` and `C` at the root, and the section `B` is a part of `A`

### Requirement: Markdown section titles
The Markdown provider SHALL give, as the title of a section, the source text of its heading after the `#` marks, without white space at the start and at the end.

#### Scenario: Backticks in a heading
- **WHEN** a text has the heading ``### Requirement: `Score` floor``
- **THEN** the title of the section is ``Requirement: `Score` floor``, with the backticks

### Requirement: Markdown blocks
The Markdown provider SHALL make a part for each paragraph, list, list item, table, code block and block quote of the text. Each of these parts SHALL be a part of the section that contains it, or a part at the root when no section contains it.

#### Scenario: List in a section
- **WHEN** the section `Scenario: Low score` has a list with two items
- **THEN** the section has one list part, and the list part has two list item parts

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
