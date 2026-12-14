## MODIFIED Requirements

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
