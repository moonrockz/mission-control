# Spec Delta

## ADDED Requirements

### Requirement: Incremental bundle update
WHEN a caller updates an existing bundle from a new `DocumentSet` with the same root, label, options, and profiles, the library SHALL reuse each unchanged `Document` whose store path and content text match the prior bundle, SHALL parse only added or modified documents, and SHALL return an immutable bundle equal to the result of a full `load_bundle` call on the new `DocumentSet`.

#### Scenario: One modified document in a multi-document bundle
- **WHEN** a bundle has four Markdown documents, a caller modifies one document in a new `DocumentSet`, and updates the bundle incrementally
- **THEN** the library parses only the modified document, reuses the other three `Document` values, and returns a bundle equal to `load_bundle` on the new `DocumentSet`

#### Scenario: Added and removed documents
- **WHEN** a new `DocumentSet` adds one Markdown file, removes one Markdown file, and keeps two unchanged files
- **THEN** the updated bundle omits the removed file, parses the added file, reuses the two unchanged files, and matches `load_bundle` on the new `DocumentSet`
