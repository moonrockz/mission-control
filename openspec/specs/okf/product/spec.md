# okf/product Specification

## Purpose

Define the built-in OKF `ProductProfile` (profile name `product`) so knowledge bundles can declare products, product suites, components, charters, versioned requirements documents, and component/product connections as first-class OKF resources, using either explicit `PathRef` links or whole-bundle and subfolder scoping.

```markdown
---
type: Product Suite
title: Microsoft Office
version: "365"
versioning_strategy: custom
lifecycle: active
owner: workplace-it
products: [/word.md, /excel.md]
x-subscription: Office 365
x-license-tier: enterprise
---

# Microsoft Office

## Charter

Provides integrated productivity applications for enterprise and personal users.
```

## Requirements

### Requirement: Product profile vocabulary
The `ProductProfile` SHALL declare the recognized frontmatter keys `lifecycle`, `owner`, `version`, `versioning_strategy`, `charter`, `product`, `products`, `suite`, `component`, `kind`, `depends_on`, `connections`, `requirements`, `date`, `repository`, `archived`, `archived_at`, and `archived_note` in the profile vocabulary so OKF validation does not report them as unknown keys.

#### Scenario: Product suite and product keys are known
- **WHEN** a bundle contains a `type: Product Suite` document with `version`, `versioning_strategy`, `lifecycle`, `owner`, `products`, `connections`, `requirements`, and `x-license-tier` and OKF validates the bundle with `ProductProfile`
- **THEN** validation reports no `frontmatter-unknown-key` finding for those keys

#### Scenario: Component and requirements keys are known
- **WHEN** a bundle contains a `type: Component` document with `product`, `kind`, `version`, `depends_on`, `connections`, and `requirements` and a `type: Requirements` document with `component`, `version`, `versioning_strategy`, and `date`
- **THEN** validation reports no `frontmatter-unknown-key` finding for those keys

#### Scenario: Archive metadata keys are known
- **WHEN** a bundle contains a `type: Product` or `type: Component` document with `archived: true`, `archived_at: "2026-12-11"`, and `archived_note: "Retired"` and OKF validates the bundle with `ProductProfile`
- **THEN** validation reports no `frontmatter-unknown-key` finding for `archived`, `archived_at`, or `archived_note`

### Requirement: Folder and bundle containment scoping
WHEN a bundle root or subfolder contains exactly one active (non-archived) `type: Product`, `type: Product Suite`, or `type: Component` document (and no sibling active document of the other owner kind in that same folder), the `ProductProfile` SHALL treat it as the enclosing owner for nested resources that omit explicit links. The profile SHALL let explicit frontmatter links override folder containment.

#### Scenario: Whole bundle scoped to one product
- **WHEN** a bundle has `product.md` (`type: Product`) at its root and `components/server.md` (`type: Component`) and `requirements/2026-12-09.md` (`type: Requirements`) with no `product` key
- **THEN** `ProductProfile` resolves `components/server.md` and `requirements/2026-12-09.md` to `product.md`

#### Scenario: Subfolder scoped to one component
- **WHEN** a bundle has `billing/product.md` (`type: Product`), `billing/ledger/component.md` (`type: Component`), and `billing/ledger/reqs/v1.md` (`type: Requirements`) with no `component` key
- **THEN** `ProductProfile` resolves `billing/ledger/component.md` to `billing/product.md` and `billing/ledger/reqs/v1.md` to `billing/ledger/component.md`

#### Scenario: Nested product attaches to enclosing suite
- **WHEN** a bundle has `suite.md` (`type: Product Suite`) at its root and `word/product.md` (`type: Product`) with no `suite` key
- **THEN** `ProductProfile` resolves `word/product.md` as a member product of `suite.md`

#### Scenario: Mixed product and component in the same folder require explicit links
- **WHEN** a folder contains both `product.md` (`type: Product`) and `server.md` (`type: Component`) at the same level alongside `req.md` (`type: Requirements`) and `charter.md` (`type: Charter`) with no explicit links
- **THEN** `ProductProfile` does not guess ownership for `req.md` or bind `charter.md` implicitly

#### Scenario: Archived product does not claim enclosing ownership
- **WHEN** a bundle has `product.md` (`type: Product`, `archived: true`) at its root and active `components/server.md` (`type: Component`) with no `product` key
- **THEN** `ProductProfile` does not bind `components/server.md` to the archived `product.md`

### Requirement: Portable path links across folders and bundles
WHEN `ProductProfile` resolves `charter`, `product`, `products`, `suite`, `component`, `depends_on`, `requirements`, or `connections[].target`, the profile SHALL accept bundle-root paths (`/path.md`) and relative paths (`../other.md`, including relative links across sibling bundles in the workspace), and SHALL NOT depend on server-assigned synthetic bundle labels.

#### Scenario: Relative component link resolves cleanly
- **WHEN** `billing/api/component.md` connects to `../ledger/component.md`
- **THEN** `ProductProfile` resolves the target to `billing/ledger/component.md` with zero broken-link warnings

#### Scenario: Cross-bundle relative link resolves cleanly
- **WHEN** bundle `kb/payments` has `component.md` linking `product: ../platform/product.md` to bundle `kb/platform`
- **THEN** `ProductProfile` resolves the target to `product.md` in `kb/platform`

### Requirement: Product and component charter rule
WHEN OKF validates a `type: Product`, `type: Product Suite`, or `type: Component` document with `ProductProfile`, the profile SHALL require a charter from a non-empty `## Charter` section, an explicit `charter` link to a `type: Charter` document, or a sole sibling `type: Charter` document in a single-owner folder, and SHALL report `product-missing-charter` or `component-missing-charter` at error severity otherwise.

#### Scenario: Product with inline Charter section passes
- **WHEN** a `type: Product` or `type: Product Suite` document contains a non-empty `## Charter` section and no `charter` frontmatter key
- **THEN** validation reports no `product-missing-charter` finding

#### Scenario: Component with inline Charter section passes
- **WHEN** a `type: Component` document contains a non-empty `## Charter` section and resolves to a product
- **THEN** validation reports no `component-missing-charter` finding

#### Scenario: Explicit broken charter link fails
- **WHEN** a `type: Product` document sets `charter` to a missing file or a `type: Design Note` document
- **THEN** validation reports a `product-missing-charter` error naming the target path

#### Scenario: Sole sibling Charter file passes
- **WHEN** a bundle root has one `type: Product` document with no `## Charter` section and one `type: Charter` document in the same folder with non-empty content
- **THEN** validation binds that charter to the product and reports no `product-missing-charter` finding

#### Scenario: Component without any charter fails
- **WHEN** a `type: Component` document has no `## Charter` section, no `charter` link, and no sole sibling `type: Charter` document
- **THEN** validation reports a `component-missing-charter` error on that component document

### Requirement: Component product ownership rule
WHEN OKF validates a `type: Component` document with `ProductProfile`, the profile SHALL check product ownership via either an explicit `product` link targeting a `type: Product` or `type: Product Suite` document or a single enclosing product scope, and SHALL report a `component-missing-product` warning otherwise so standalone component bundles remain valid without `--strict`.

#### Scenario: Component with explicit product link passes
- **WHEN** a `type: Component` document sets `product` to a `type: Product` document
- **THEN** validation reports no `component-missing-product` finding

#### Scenario: Standalone component bundle emits warning only
- **WHEN** a bundle contains only a `type: Component` document with a valid charter and no enclosing or linked `type: Product`
- **THEN** `ProductProfile` reports `component-missing-product` at warning severity and zero errors

### Requirement: Charter recommended sections advisory
WHEN OKF validates a charter (inline `## Charter` section or standalone `type: Charter` document) with `ProductProfile`, the profile SHALL require non-empty content (`charter-empty` error for an empty standalone `type: Charter`), and SHALL report an informational `charter-recommended-section` finding for each omitted sub-section among `Why it exists`, `Who it serves`, and `What it does not do`.

#### Scenario: Concise Charter section passes without errors
- **WHEN** a `type: Product` document has a non-empty paragraph under `## Charter` without sub-headings
- **THEN** validation reports zero errors and emits informational `charter-recommended-section` notices

#### Scenario: Complete Charter reports no advisory findings
- **WHEN** a `## Charter` section contains non-empty `### Why it exists`, `### Who it serves`, and `### What it does not do` sub-sections
- **THEN** validation reports no `charter-recommended-section` finding

### Requirement: Versioning strategy validation
WHEN a resource declares `versioning_strategy` (`semver`, `calver`, or `date`) and specifies `version`, the `ProductProfile` SHALL report a `version-strategy-mismatch` warning IF `version` does not match that strategy. The profile SHALL treat `version` and `versioning_strategy` as optional.

#### Scenario: SemVer product and requirements pass
- **WHEN** a `type: Product` sets `versioning_strategy: semver` and `version: "2.1.0"` and a `type: Requirements` document sets `version: "2.1.0-rc.1"` and `date: "2026-12-09"`
- **THEN** validation reports no `version-strategy-mismatch` finding

#### Scenario: Version mismatch against semver strategy warns
- **WHEN** a `type: Product` sets `versioning_strategy: semver` and `version: "spring-release"`
- **THEN** validation reports a `version-strategy-mismatch` warning naming `spring-release`

### Requirement: Requirements documents metadata and links
WHEN a `type: Product`, `type: Product Suite`, or `type: Component` lists `requirements` links, the `ProductProfile` SHALL report a `product-invalid-requirement` warning for any unresolved target. WHEN a `type: Requirements` document sets `date`, the profile SHALL report `requirements-invalid-date` IF `date` is not a valid `YYYY-MM-DD` or `YYYY-MM` ISO date. The profile SHALL treat `date` as optional.

#### Scenario: Requirements versioned by date alone or version alone pass
- **WHEN** a bundle has one `type: Requirements` document with `date: "2026-12-09"` and another with `version: "365"` and no `versioning_strategy`
- **THEN** validation reports no version or date warning

#### Scenario: Broken requirements link warns
- **WHEN** a `type: Product` or `type: Component` document lists `requirements: [/missing.md]`
- **THEN** validation reports a `product-invalid-requirement` warning naming `/missing.md`

### Requirement: Product suite relationship rule
WHEN a `type: Product` or `type: Product Suite` declares `suite` or `products` links, the `ProductProfile` SHALL verify that each target resolves to a `type: Product` or `type: Product Suite` document and that suite membership has no cycles, and SHALL report a `product-invalid-suite` warning otherwise.

#### Scenario: Suite linking member products passes
- **WHEN** `office.md` (`type: Product Suite`) lists `products: [/word.md, /excel.md]` where both targets are `type: Product`
- **THEN** validation reports no `product-invalid-suite` finding

#### Scenario: Cyclic suite membership warns
- **WHEN** `a.md` sets `suite: /b.md` and `b.md` sets `suite: /a.md`
- **THEN** validation reports a `product-invalid-suite` warning noting the cycle

### Requirement: Product and component connections rule
WHEN a `type: Product`, `type: Product Suite`, or `type: Component` lists `depends_on` or structured `connections` (`target`, optional `relation`, `protocol`, `description`), the `ProductProfile` SHALL verify that each target resolves to a `type: Product`, `type: Product Suite`, or `type: Component` document, and SHALL report a `connection-invalid-target` warning otherwise.

#### Scenario: Structured component interaction passes
- **WHEN** component `web-ui` lists a connection with `target: /components/server.md`, `relation: calls`, `protocol: SignalR`, and `description: Streams workspace updates`
- **THEN** validation reports no `connection-invalid-target` finding

#### Scenario: Broken connection or dependency target warns
- **WHEN** component `web-ui` lists `depends_on` or `connections` targeting a missing file or a `type: Charter` document
- **THEN** validation reports a `connection-invalid-target` warning naming the target

### Requirement: Product profile relations
WHEN OKF builds the link graph with `ProductProfile`, the profile SHALL emit typed relations for `charter`, `product`, `products`, `suite`, `component`, `depends_on`, `connections`, and `requirements` frontmatter links so graph queries and backlinks follow the full product and component graph.

#### Scenario: Backlinks follow suite, charter, requirements, and connections
- **WHEN** a `type: Product Suite` links `products: [/word.md]` and a component links `connections: [{ target: /server.md, relation: calls }]`
- **THEN** the link graph contains edges from the suite to `/word.md` and from the component to `/server.md`

### Requirement: Archived resource exclusion
WHEN a `type: Product`, `type: Product Suite`, or `type: Component` document sets `archived: true`, the `ProductProfile` SHALL skip active validation rules for that document and SHALL treat it as an inactive target when referenced by active documents. WHEN `archived_at` is present and not a valid ISO date, the `ProductProfile` SHALL emit a `product-invalid-archive-date` warning.

#### Scenario: Archived component without charter reports no active errors
- **WHEN** a `type: Component` document sets `archived: true` and has no charter and no owning product
- **THEN** `ProductProfile` reports neither `component-missing-charter` nor `component-missing-product` on that document

#### Scenario: Active connection to archived target warns
- **WHEN** an active `type: Component` declares a connection targeting a `type: Component` with `archived: true`
- **THEN** `ProductProfile` reports a `connection-invalid-target` warning on the active component

#### Scenario: Invalid archive date warns
- **WHEN** an archived product sets `archived_at: "yesterday"`
- **THEN** `ProductProfile` reports a `product-invalid-archive-date` warning naming `yesterday`

### Requirement: Lossless product document authoring and patching
The `moonrockz/okf/product` package SHALL build new and losslessly patched `Product`, `Product Suite`, `Component`, `Charter`, and `Requirements` Markdown documents using portable bundle-root or relative `PathRef` links, while preserving untouched frontmatter keys, YAML comments, line endings, and custom Markdown sections outside `## Charter`.

#### Scenario: Patch preserves unrelated frontmatter keys and body sections
- **WHEN** a caller applies a sparse update to `version` on an existing `type: Product` document that also contains `x-editions: [E3, E5]`, `aliases: [bill]`, `depends_on: [/auth.md]`, a YAML comment, an inline `## Charter` with `### Why it exists`, and a `## Architecture Notes` section
- **THEN** the patched text updates only `version` and keeps `x-editions`, `aliases`, `depends_on`, the YAML comment, `## Charter` subsections without duplication, and `## Architecture Notes` byte-identical

#### Scenario: Cross-bundle references use portable relative paths
- **WHEN** a caller computes a connection target from `kb/mission-control/components/cli.md` to `kb/okf/product.md`
- **THEN** the generated target path is `../../okf/product.md` and contains no synthetic bundle label

#### Scenario: Requirements links emit portable path strings
- **WHEN** a product draft links `/requirements/v1.md` and scaffolds `requirements/v2.md`
- **THEN** the product frontmatter writes `requirements: [/requirements/v1.md, /requirements/v2.md]` and scaffolds a `type: Requirements` document at `requirements/v2.md`

### Requirement: Custom attribute reserved key guard
WHEN a caller supplies custom attributes for a product, suite, or component document, the `moonrockz/okf/product` package SHALL reject any key that is not a valid `@okf.FieldKey` or that collides case-insensitively with any built-in OKF concept, bundle, or `ProductProfile` vocabulary key.

#### Scenario: Reserved key collision is rejected
- **WHEN** a caller supplies a custom attribute with key `owner` or `Type` or `archived`
- **THEN** validation fails with a typed error naming the colliding key

#### Scenario: Valid x-prefixed attribute is accepted
- **WHEN** a caller supplies custom attribute `x-runtime` with value `native+wasm`
- **THEN** validation accepts the attribute and writes `x-runtime: native+wasm` in frontmatter
