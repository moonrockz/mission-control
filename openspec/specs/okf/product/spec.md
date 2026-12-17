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
The `ProductProfile` SHALL declare the recognized frontmatter keys `lifecycle`, `owner`, `version`, `versioning_strategy`, `charter`, `product`, `products`, `suite`, `component`, `components`, `availability`, `source_paths`, `risk_policy`, `risk_classification`, `kind`, `depends_on`, `connections`, `requirements`, `date`, `repository`, `archived`, `archived_at`, and `archived_note` in the profile vocabulary so OKF validation does not report them as unknown keys.

#### Scenario: Product suite and product keys are known
- **WHEN** a bundle contains a `type: Product Suite` document with `version`, `versioning_strategy`, `lifecycle`, `owner`, `products`, `connections`, `requirements`, `risk_policy`, and `x-license-tier` and OKF validates the bundle with `ProductProfile`
- **THEN** validation reports no `frontmatter-unknown-key` finding for those keys

#### Scenario: Component and requirements keys are known
- **WHEN** a bundle contains a `type: Component` document with `product`, `kind`, `version`, `source_paths`, `risk_classification`, `depends_on`, `connections`, and `requirements` and a `type: Requirements` document with `component`, `version`, `versioning_strategy`, and `date`
- **THEN** validation reports no `frontmatter-unknown-key` finding for those keys

#### Scenario: Capability keys are known
- **WHEN** a bundle contains a `type: Capability` document with `availability` and `components`
- **THEN** validation reports no `frontmatter-unknown-key` finding for `availability` or `components`

#### Scenario: Archive metadata keys are known
- **WHEN** a bundle contains a `type: Product`, `type: Component`, or `type: Capability` document with `archived: true`, `archived_at: "2026-12-11"`, and `archived_note: "Retired"` and OKF validates the bundle with `ProductProfile`
- **THEN** validation reports no `frontmatter-unknown-key` finding for `archived`, `archived_at`, or `archived_note`

#### Scenario: Promoted vocabulary key is guarded as reserved
- **WHEN** a caller attempts to author a custom attribute named `availability` or `source_paths`
- **THEN** the reserved-key guard rejects it as colliding with a `ProductProfile` vocabulary key while accepting `x-availability` and `x-source`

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
The `moonrockz/mission-control-knowledge/product` package SHALL build new and losslessly patched `Product`, `Product Suite`, `Component`, `Charter`, and `Requirements` Markdown documents using portable bundle-root or relative `PathRef` links, while preserving untouched frontmatter keys, YAML comments, line endings, and custom Markdown sections outside `## Charter`.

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
WHEN a caller supplies custom attributes for a product, suite, or component document, the `moonrockz/mission-control-knowledge/product` package SHALL reject any key that is not a valid `@okf.FieldKey` or that collides case-insensitively with any built-in OKF concept, bundle, or `ProductProfile` vocabulary key.

#### Scenario: Reserved key collision is rejected
- **WHEN** a caller supplies a custom attribute with key `owner` or `Type` or `archived`
- **THEN** validation fails with a typed error naming the colliding key

#### Scenario: Valid x-prefixed attribute is accepted
- **WHEN** a caller supplies custom attribute `x-runtime` with value `native+wasm`
- **THEN** validation accepts the attribute and writes `x-runtime: native+wasm` in frontmatter

### Requirement: Product capability concept and links
WHEN OKF validates an active `type: Capability` document with `ProductProfile`, the profile SHALL recognize capability links from `components` or `x-components` and availability from `availability` or `x-availability`, SHALL emit link-graph relations to each resolved component, and SHALL report a `capability-invalid-component` warning for any unresolved, archived, or non-component target. WHEN a `type: Capability` document sets `archived: true`, the profile SHALL skip active capability checks.

#### Scenario: Capability with contributing components passes
- **WHEN** a bundle contains an active `type: Capability` document with `x-availability: available` and `x-components: [/mission-control/web.md, /shared/resources.md]` where both targets are active `type: Component` documents
- **THEN** `ProductProfile` resolves both component links, emits capability-to-component graph relations, and reports zero `capability-invalid-component` warnings

#### Scenario: Broken or archived capability component target warns
- **WHEN** an active `type: Capability` document lists a missing path, a `type: Charter` document, or an `archived: true` component in `components` or `x-components`
- **THEN** `ProductProfile` reports a `capability-invalid-component` warning naming the invalid target

#### Scenario: Archived capability skips active component checks
- **WHEN** a `type: Capability` document sets `archived: true` and links an archived component
- **THEN** `ProductProfile` reports zero `capability-invalid-component` warnings for that document

### Requirement: Trial catalog field migration adapter
WHEN `ProductProfile` reads catalog metadata for capabilities, source paths, and risk rules, the profile SHALL accept both canonical keys (`components`, `availability`, `source_paths`, `risk_policy`, `risk_classification`) and trial `x-*` keys (`x-components`, `x-availability`, `x-source`, `x-risk-policy`, `x-risk-classification`), with canonical keys taking precedence, SHALL ignore OKF provenance `sources` for source ownership, and SHALL preserve untouched fields byte-identically on edits.

#### Scenario: Trial catalog attributes project without mutating files
- **WHEN** a `type: Component` document declares `x-source: [pkgs/rego]` and `x-risk-classification` alongside an unknown `x-trial-note` attribute
- **THEN** the adapter projects `pkgs/rego` and the risk classification while leaving `x-source`, `x-risk-classification`, and `x-trial-note` intact on an unrelated patch

#### Scenario: Migrated trial document passes strict validation
- **WHEN** a trial component migrates `x-source: [pkgs/rego]` to `source_paths: [pkgs/rego]` and another document uses OKF provenance `sources`
- **THEN** `kb validate --use product --strict` reports zero new findings and the provenance `sources` document declares zero `source_paths`

#### Scenario: Canonical key takes precedence over trial x-key
- **WHEN** a `type: Capability` document declares both `availability: available` and `x-availability: proposed`
- **THEN** the adapter reads `available` and preserves both frontmatter keys unchanged during unrelated updates

### Requirement: Policy inheritance and applicability evaluation
WHEN the policy engine evaluates rules for affected suites, products, components, capabilities, source paths, and workflow activities, the engine SHALL separate authority from category and scope selectors, SHALL distinguish `Active` and `Proposed` policies, SHALL retain the strongest minimum and all mandatory obligations, and SHALL flag weakening attempts, contradictions, and missing required risk classifications.

#### Scenario: Trial suite policy maps shared category to tier 2 proposed
- **WHEN** a suite declares `x-risk-policy` with `status: proposed`, `scheme: mission-control-impact-v1`, and `minimum-assurance: {local: 1, shared: 2, critical: 3}` and a shared component declares `category: shared` under that scheme
- **THEN** evaluation computes tier 2 (`IndependentReview`) with status `Proposed` attributed to the suite authority without elevating the active floor

#### Scenario: Narrower component rule cannot weaken suite floor
- **WHEN** an active suite policy sets minimum assurance `IndependentReview` for shared components and a child component or installed bundle declares `SeparateActors` for an overlapping scope
- **THEN** evaluation retains `IndependentReview` as the effective minimum and emits `WeakeningAttempted` naming both authorities

#### Scenario: Contradictory obligations or categories are flagged
- **WHEN** two matching active rules specify `Require(quorum)` and `Prohibit(quorum)` or assign different categories for the same scheme on one resource
- **THEN** evaluation retains the strictest assurance floor and emits `Contradiction` naming both authorities

#### Scenario: Catalog-free repository uses configured baseline and flags unknown risk
- **WHEN** a repository has no product catalog and `[policy.baseline]` in `mission-control.toml` sets `requires_classification = true` with minimum assurance `IndependentReview`
- **THEN** evaluation applies `IndependentReview` as the baseline floor and reports the missing classification as `Unknown` rather than low risk

### Requirement: Declared subtypes in the product profile
WHERE the caller gives the declared types of a workspace, the `ProductProfile` SHALL treat a document of a declared subtype of Product, Product Suite, Component, Charter, Requirements or Capability as a document of that built-in type in containment, links, member lists, charters, connections and rules.

#### Scenario: Subtype of a suite owns a product
- **WHEN** a bundle has `suite.md` (`type: Enterprise Suite`, a declared subclass of `mc:ProductSuite`) at its root and `word/product.md` (`type: Product`) with no `suite` key
- **THEN** `ProductProfile` resolves `word/product.md` as a member product of `suite.md`

#### Scenario: Subtype of a component as a connection target
- **WHEN** a component connects to a document with the type `Data Pipeline`, a declared subclass of `mc:Component`
- **THEN** the target resolves as a component with no broken-link finding

#### Scenario: No declared types
- **WHEN** a caller validates a bundle without declared types
- **THEN** the results are the same as before this change
