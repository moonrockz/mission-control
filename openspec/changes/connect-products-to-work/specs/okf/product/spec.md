# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
