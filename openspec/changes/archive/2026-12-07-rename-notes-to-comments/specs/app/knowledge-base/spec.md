# Spec Delta

## MODIFIED Requirements

### Requirement: Knowledge Base landing browser and document reader
WHILE the user views `Knowledge` in `Knowledge Base` mode for a live workspace, the UI SHALL show a landing browser with bundle filters, document kind filters, and search before opening the reader. WHILE the reader is active, the UI SHALL render the `Docs` dock panel and the `Links` and `Comments` inspector tabs, SHALL follow clickable cross-document links, and SHALL show a quiet `All bundles & entries` back link.

#### Scenario: Filter bundles on the landing browser and open a document
- **WHEN** a user opens `Knowledge` → `Knowledge Base`, filters by bundle or search text, and activates a document card
- **THEN** the UI transitions from the landing browser into the document reader with `Docs` in the navigation slot and the `Links` and `Comments` tabs in the inspector slot

#### Scenario: Follow a cross-document link and return to the landing browser
- **WHEN** a user clicks a resolved outbound link or backlink in the Knowledge Base reader and later activates `All bundles & entries`
- **THEN** the reader navigates directly to the target document first and returns to the Knowledge Base landing browser when `All bundles & entries` is activated

## ADDED Requirements

### Requirement: Knowledge Base reading modes
WHILE the Knowledge Base reader shows a document, the UI SHALL offer the reading modes `Structured`, `Preview`, and `Source` in that order, with `Structured` selected when the page opens. WHILE `Structured` is selected, the UI SHALL show the document body without its frontmatter as section cards with rendered diagrams, the same as the `Structured` mode of Review for a Markdown document.

#### Scenario: Reader opens a document in Structured mode
- **WHEN** a user opens the Knowledge Base for the first time after the page opens and activates the card of `docs/guide.md`, which has frontmatter, two `##` sections, and a fenced `mermaid` block
- **THEN** the reading mode switch shows `Structured`, `Preview`, and `Source` with `Structured` selected, and the reader shows one card for each section with the diagram as an image and no frontmatter

#### Scenario: Selected mode stays for the next document
- **WHEN** a user selects `Preview` while reading `docs/guide.md` and then follows a link to `docs/setup.md`
- **THEN** the reader shows `docs/setup.md` in `Preview` mode
