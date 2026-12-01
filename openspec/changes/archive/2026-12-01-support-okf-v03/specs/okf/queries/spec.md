# Delta for okf/queries

## ADDED Requirements

### Requirement: Supersession lookup
WHEN a deprecated concept declares `superseded_by`, the library SHALL resolve the replacement concept in the bundle and SHALL stop safely without looping when a chain of `superseded_by` fields contains a cycle.

#### Scenario: Direct replacement
- **WHEN** `/metrics/gross-margin-legacy.md` has `status: deprecated` and `superseded_by: /metrics/gross-margin.md`
- **THEN** supersession lookup returns `/metrics/gross-margin.md`

#### Scenario: Cycle in supersession chain
- **WHEN** `/a.md` and `/b.md` are both deprecated and point to each other through `superseded_by`
- **THEN** supersession lookup terminates without looping

## MODIFIED Requirements

### Requirement: Filters and facets
The library SHALL filter concepts by `type`, `status`, current lifecycle status (`stable` or `draft`), tag, bundle and any frontmatter key. Text comparison SHALL ignore letter case. WHEN a caller gives several filters, a concept SHALL match only when it matches all of them.

#### Scenario: Two filters
- **WHEN** a caller filters for type `Metric` and tag `finance`
- **THEN** the result contains only concepts that have both

#### Scenario: Current knowledge filter
- **WHEN** a bundle contains a `stable` concept, a `draft` concept, a `deprecated` concept and a concept with an unknown status `archived`, and a caller applies the current filter
- **THEN** the result contains only the `stable` and `draft` concepts

#### Scenario: Facet counts
- **WHEN** a caller asks for the `type` facet of a bundle
- **THEN** the result gives each type value with its number of concepts

### Requirement: Body section access
The library SHALL give the content under a named heading, such as `# Schema`, `# Examples` or `# Computation`, and the code blocks in that content with their language tags and whether each block is fenced or indented.

#### Scenario: Computation code
- **WHEN** a concept has `# Computation` followed by a fenced `sql` code block
- **THEN** the library returns that code block with the language `sql` and marked as fenced
