# app/knowledge-base Specification

## Purpose

Project live Markdown and OKF knowledge bundles from a workspace and its knowledge base mounts into a searchable document catalog with frontmatter metadata, trust tiers, and bidirectional link graphs, surfaced in the server RPC and the Knowledge Base UI.

## Requirements

### Requirement: Live workspace knowledge base projection
WHEN the server projects the knowledge base of a workspace, the server SHALL walk each available in-tree and mounted bundle through pure `Inquiry` steps with symlink containment and bounded depth, file, and byte limits. The server SHALL classify each Markdown document, SHALL derive its OKF trust tier, and SHALL compute outbound links and inbound backlinks.

#### Scenario: Project an OKF knowledge bundle with linked concepts
- **WHEN** a workspace contains an available OKF bundle with `index.md`, `concepts/settlement.md`, and `concepts/clearing.md` linking to each other
- **THEN** the projection returns the bundle summary, classifies each document with its OKF kind and trust tier, and populates outbound links and inbound backlinks between the documents

#### Scenario: Skip symlinked files that escape the bundle container
- **WHEN** a Markdown entry inside a knowledge bundle resolves through a symbolic link outside its containment root
- **THEN** the server refuses to read the escaped file and records a diagnostic problem without failing the rest of the bundle projection

### Requirement: Live workspace knowledge RPC
WHEN a client invokes `list_workspace_knowledge` with a valid `WorkspaceRef`, the server SHALL return a `WorkspaceKnowledge` reply containing its projected bundles, documents, and diagnostic problems. IF the project or workspace identifier is unknown, THEN the server SHALL refuse the request with a human-readable error message.

#### Scenario: Query live knowledge for an open workspace
- **WHEN** a client calls `list_workspace_knowledge` for a registered workspace that has knowledge bundles
- **THEN** the server returns the workspace's projected bundles, documents, and any non-fatal scan problems

#### Scenario: Refuse unknown workspace identifier
- **WHEN** a client calls `list_workspace_knowledge` with a workspace identifier that does not belong to the project
- **THEN** the server rejects the call with a clear error message

### Requirement: Knowledge Base landing browser and document reader
WHILE the user views `Knowledge` in `Knowledge Base` mode for a live workspace, the UI SHALL show a landing browser with bundle filters, document kind filters, and search before opening the reader. WHILE the reader is active, the UI SHALL render the `Docs` dock panel and the `Links` and `Comments` inspector tabs, SHALL follow clickable cross-document links, and SHALL show a quiet `All bundles & entries` back link.

#### Scenario: Filter bundles on the landing browser and open a document
- **WHEN** a user opens `Knowledge` → `Knowledge Base`, filters by bundle or search text, and activates a document card
- **THEN** the UI transitions from the landing browser into the document reader with `Docs` in the navigation slot and the `Links` and `Comments` tabs in the inspector slot

#### Scenario: Follow a cross-document link and return to the landing browser
- **WHEN** a user clicks a resolved outbound link or backlink in the Knowledge Base reader and later activates `All bundles & entries`
- **THEN** the reader navigates directly to the target document first and returns to the Knowledge Base landing browser when `All bundles & entries` is activated

### Requirement: Knowledge Base reading modes
WHILE the Knowledge Base reader shows a document, the UI SHALL offer the reading modes `Structured`, `Preview`, and `Source` in that order, with `Structured` selected when the page opens. WHILE `Structured` is selected, the UI SHALL show the document body without its frontmatter as section cards with rendered diagrams, the same as the `Structured` mode of Review for a Markdown document.

#### Scenario: Reader opens a document in Structured mode
- **WHEN** a user opens the Knowledge Base for the first time after the page opens and activates the card of `docs/guide.md`, which has frontmatter, two `##` sections, and a fenced `mermaid` block
- **THEN** the reading mode switch shows `Structured`, `Preview`, and `Source` with `Structured` selected, and the reader shows one card for each section with the diagram as an image and no frontmatter

#### Scenario: Selected mode stays for the next document
- **WHEN** a user selects `Preview` while reading `docs/guide.md` and then follows a link to `docs/setup.md`
- **THEN** the reader shows `docs/setup.md` in `Preview` mode
