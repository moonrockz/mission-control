# Spec Delta

## ADDED Requirements

### Requirement: Related documents
WHEN a caller asks for the documents related to a set of documents with a depth and a direction, the library SHALL return the set and each document that the link graph connects to it in that direction within that number of link steps. The depth SHALL be 1 or more. The direction SHALL be outgoing, incoming or both.

#### Scenario: Both directions at depth 1
- **WHEN** `b.md` links to `a.md`, `a.md` links to `c.md`, and a caller asks for the documents related to `a.md` at depth 1 in both directions
- **THEN** the result is `a.md`, `b.md` and `c.md`

#### Scenario: Outgoing only
- **WHEN** a caller asks for the same documents in the outgoing direction
- **THEN** the result is `a.md` and `c.md`

#### Scenario: Cycle
- **WHEN** `a.md` and `b.md` link to each other and a caller asks for the documents related to `a.md` at depth 5
- **THEN** the result is `a.md` and `b.md`, each one time

### Requirement: Index and log documents in related sets
WHEN the related-documents walk reaches an index document or a log document, the library SHALL add it to the result and SHALL not follow its links further.

#### Scenario: Index is a leaf
- **WHEN** the root `index.md` links to `a.md` and to 50 other concepts, and a caller asks for the documents related to `a.md` at depth 2 in both directions
- **THEN** the result contains `index.md` and does not contain the other concepts that only the index links to

### Requirement: Related documents across bundles
The related-documents walk SHALL follow links to documents of other loaded bundles, and SHALL not add file, URI, fragment or broken targets to the result.

#### Scenario: Cross-bundle link
- **WHEN** a document of the bundle `design` links to a document of the bundle `specs` and both bundles are loaded
- **THEN** the related documents of the first document contain the second document

### Requirement: Broken links by target path
The library SHALL give, for a bundle path that no loaded document has, the documents that have a broken link to that path. WHEN the related-documents walk follows incoming links from a path that no loaded document has, the library SHALL add those documents to the result.

#### Scenario: Deleted document
- **WHEN** `/decisions/0009.md` was deleted and `b.md` still links to it
- **THEN** the documents with a broken link to `/decisions/0009.md` are `b.md`
