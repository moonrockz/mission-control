# okf/relationships Specification

## Purpose
Find the links between OKF documents, resolve them to their targets, and give a navigable link graph with outbound links, backlinks, orphans and broken links.

## Requirements

### Requirement: Link extraction
The library SHALL extract each CommonMark link in a document body, including inline, reference and autolinks, with its text, its destination and its line number in the file. It SHALL ignore images and text inside code.

#### Scenario: Links and code
- **WHEN** a body has the link `[Customers](/tables/customers.md)` on file line 9 and the same text inside a code fence
- **THEN** extraction returns one link with the text `Customers`, the destination `/tables/customers.md` and the line 9

#### Scenario: Image
- **WHEN** a body has `![Diagram](/assets/flow.png)`
- **THEN** extraction returns no link for it

### Requirement: Link classification
The library SHALL classify each link destination as external (a URI with a scheme such as `http`, `https` or `mailto`), anchor (starts with `#`), bundle-rooted (starts with `/`) or relative.

#### Scenario: Four kinds
- **WHEN** a body links to `https://example.com`, `#schema`, `/tables/customers.md` and `../metrics/revenue.md`
- **THEN** the kinds are external, anchor, bundle-rooted and relative

### Requirement: Link resolution
WHEN the library resolves a link, the library SHALL remove the fragment and query, percent-decode the path, resolve a bundle-rooted link from the bundle root, and resolve a relative link from the base that the options select. The default base SHALL be the directory of the file.

#### Scenario: Relative link from the file
- **WHEN** `/tables/orders.md` links to `customers.md` with the default options
- **THEN** the target is `/tables/customers.md`

#### Scenario: Relative link from the bundle root
- **WHEN** `/computations/revenue.md` links to `skills/run-on-bq.md` and the options select the bundle root as the base
- **THEN** the target is `/skills/run-on-bq.md`

#### Scenario: Fragment
- **WHEN** a link is `/tables/customers.md#schema`
- **THEN** the target is `/tables/customers.md` and the fragment is `schema`

### Requirement: URI percent-decoding
WHEN the library resolves a link target or a path field value, the library SHALL strip any query and fragment component and SHALL percent-decode RFC 3986 escape sequences before matching a bundle path or store path, while keeping the raw destination text on the link.

#### Scenario: Percent-encoded space in link
- **WHEN** a bundle contains `/notes/my concept.md` and another concept links to `my%20concept.md`
- **THEN** the link resolves to `/notes/my concept.md` and keeps the destination `my%20concept.md`

### Requirement: Path field resolution fallback
WHEN a bundle declares `okf_version` 0.2 or earlier, or declares no version, and a bare path field without a leading `/` does not resolve from the directory of its file, the library SHALL try to resolve that path from the bundle root and SHALL record that the v0.2 fallback was used. WHEN a bundle declares `okf_version` 0.3 or later, the library SHALL NOT apply the bundle-root fallback.

#### Scenario: v0.2 bundle bare path field fallback
- **WHEN** a bundle with `okf_version: "0.2"` has `/computations/revenue.md` with `executor: { resource: skills/run-on-bq.md }` and `/skills/run-on-bq.md` exists
- **THEN** the path field resolves to `/skills/run-on-bq.md` through the v0.2 fallback

#### Scenario: v0.3 bundle rejects bare bundle-root path field
- **WHEN** a bundle with `okf_version: "0.3"` has `/computations/revenue.md` with `executor: { resource: skills/run-on-bq.md }` and only `/skills/run-on-bq.md` exists
- **THEN** the path field does not resolve

### Requirement: Link escape detection
WHEN a bundle-rooted or relative link resolves to a path above the bundle root, the library SHALL keep the escape visible in the result and SHALL not move the path back into the bundle.

#### Scenario: Escape
- **WHEN** `/design/x.md` links to `/../../spec/a.md`
- **THEN** the resolution reports that the link escapes the bundle

### Requirement: Link resolver provider
The library SHALL resolve links through a link resolver provider. The default resolver SHALL test targets against the loaded documents. A caller SHALL be able to supply a resolver that also tests other targets, such as files outside the bundle.

#### Scenario: Target outside the bundle
- **WHEN** a link targets a repository file outside the bundle and the caller supplies a resolver that knows that file
- **THEN** the link resolves and is not broken

### Requirement: Broken links
The library SHALL report a link as broken when its target does not resolve. It SHALL keep broken links in the graph, because OKF allows links to knowledge that does not exist yet.

#### Scenario: Missing target
- **WHEN** a concept links to `/tables/returns.md` and the bundle has no such document
- **THEN** the graph contains the link, marked as broken

### Requirement: Link graph
The library SHALL build a directed link graph for a set of bundles. The graph SHALL include each body link, each profile relation and each OKF path field (`resource`, `sources[].resource`, `computation`, `executor.resource`, `attester.resource` and `superseded_by`) that resolves to a concept in the bundle. For each document, the graph SHALL give its outbound links and its backlinks, including relative, path-field and cross-bundle edges.

#### Scenario: Backlinks
- **WHEN** `/tables/orders.md` and `/metrics/revenue.md` both link to `/tables/customers.md`
- **THEN** the backlinks of `/tables/customers.md` are `/tables/orders.md` and `/metrics/revenue.md`

#### Scenario: Path field edge in graph
- **WHEN** `/metrics/gross-margin-legacy.md` has `superseded_by: /metrics/gross-margin.md`
- **THEN** the graph has a directed edge from `/metrics/gross-margin-legacy.md` to `/metrics/gross-margin.md` with a path-field origin, and `/metrics/gross-margin.md` has that backlink

#### Scenario: Cross-bundle link
- **WHEN** a concept in bundle `morphir/cli` links to a concept in bundle `morphir/ir` and the resolver resolves it
- **THEN** the target in `morphir/ir` has a backlink from the concept in `morphir/cli`

### Requirement: Orphans
The library SHALL report each concept that has no backlink as an orphan. The caller SHALL choose whether links from index documents count as backlinks.

#### Scenario: Linked only from the index
- **WHEN** only `/index.md` links to `/tables/customers.md` and the caller does not count index links
- **THEN** `/tables/customers.md` is an orphan

### Requirement: Typed references
The library SHALL resolve typed references in frontmatter, including all OKF path fields (`resource`, `sources[].resource`, `computation`, `executor.resource`, `attester.resource` and `superseded_by`) and profile-defined reference fields, to documents, assets or external resources. It SHALL treat a free-text `sources[].resource` scope descriptor as free text rather than an unresolved path, and it SHALL report each path reference that does not resolve.

#### Scenario: Source points to a concept
- **WHEN** a source has `resource: /references/ga4-docs.md` and that concept exists
- **THEN** the typed reference resolves to that concept

#### Scenario: Attester asset path resolves
- **WHEN** an `Attested Computation` has `attester: { resource: /attesters/sql_equality.py }` and that asset exists
- **THEN** the typed reference resolves to that asset file

### Requirement: Source URL parts
The library SHALL split a commit-pinned GitHub URL in a source into its organization, repository, commit and path.

#### Scenario: Pinned URL
- **WHEN** a source has `resource: https://github.com/finos/morphir/blob/ab8d5c91/spec/ir.md`
- **THEN** the parts are `finos`, `morphir`, `ab8d5c91` and `spec/ir.md`

### Requirement: Consistent links
The library SHALL derive the kind of a link from its destination, so that no link has a kind that disagrees with its destination. A link SHALL record its origin as a body line, a frontmatter path field or a profile relation.

#### Scenario: Profile link
- **WHEN** a profile adds a link to `/specs/okf/documents/spec.md`
- **THEN** the link has the origin profile and the kind bundle-rooted, and it has no line number

#### Scenario: Path field link
- **WHEN** a concept has `superseded_by: /metrics/gross-margin.md` on line 8
- **THEN** the graph edge has the path-field origin for `superseded_by` with line 8 and the kind bundle-rooted

### Requirement: Typed document references
The library SHALL parse a document reference such as `morphir/ir:/caps/okf.md` once into a bundle label and a bundle path, and SHALL raise a typed error for a reference that has an invalid label or an escaping path.

#### Scenario: Escaping path in a reference
- **WHEN** a caller parses the reference `x:/../a.md`
- **THEN** the parse raises an error that names the escaping path

### Requirement: Typed GitHub sources
The library SHALL parse a commit-pinned GitHub URL into an organization, a repository, a commit and a path that are not empty, with a commit of 7 to 40 hexadecimal characters, and SHALL raise a typed error that names the broken rule.

#### Scenario: Empty organization
- **WHEN** a caller parses `https://github.com//r/blob/abcdef1/x.md`
- **THEN** the parse raises an error for the empty organization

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
