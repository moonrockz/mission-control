# Delta for okf/relationships

## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: Typed references
The library SHALL resolve typed references in frontmatter, including all OKF path fields (`resource`, `sources[].resource`, `computation`, `executor.resource`, `attester.resource` and `superseded_by`) and profile-defined reference fields, to documents, assets or external resources. It SHALL treat a free-text `sources[].resource` scope descriptor as free text rather than an unresolved path, and it SHALL report each path reference that does not resolve.

#### Scenario: Source points to a concept
- **WHEN** a source has `resource: /references/ga4-docs.md` and that concept exists
- **THEN** the typed reference resolves to that concept

#### Scenario: Attester asset path resolves
- **WHEN** an `Attested Computation` has `attester: { resource: /attesters/sql_equality.py }` and that asset exists
- **THEN** the typed reference resolves to that asset file

### Requirement: Consistent links
The library SHALL derive the kind of a link from its destination, so that no link has a kind that disagrees with its destination. A link SHALL record its origin as a body line, a frontmatter path field or a profile relation.

#### Scenario: Profile link
- **WHEN** a profile adds a link to `/specs/okf/documents/spec.md`
- **THEN** the link has the origin profile and the kind bundle-rooted, and it has no line number

#### Scenario: Path field link
- **WHEN** a concept has `superseded_by: /metrics/gross-margin.md` on line 8
- **THEN** the graph edge has the path-field origin for `superseded_by` with line 8 and the kind bundle-rooted
