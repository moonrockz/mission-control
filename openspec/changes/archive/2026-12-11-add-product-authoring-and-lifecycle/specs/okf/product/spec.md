# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
