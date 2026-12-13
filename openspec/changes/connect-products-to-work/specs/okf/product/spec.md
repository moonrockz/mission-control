# Spec Delta

## ADDED Requirements

### Requirement: Product capability concept and links
WHEN OKF validates a `type: Capability` document with `ProductProfile`, the profile SHALL recognize capability links from `components` or `x-components` and availability from `availability` or `x-availability`, SHALL emit link-graph relations to each resolved component, and SHALL report a `capability-invalid-component` warning for any unresolved, archived, or non-component target.

#### Scenario: Capability with contributing components passes
- **WHEN** a bundle contains a `type: Capability` document with `x-availability: available` and `x-components: [/mission-control/web.md, /shared/resources.md]` where both targets are active `type: Component` documents
- **THEN** `ProductProfile` resolves both component links, emits capability-to-component graph relations, and reports zero `capability-invalid-component` warnings

#### Scenario: Broken or archived capability component target warns
- **WHEN** a `type: Capability` document lists a missing path, a `type: Charter` document, or an `archived: true` component in `components` or `x-components`
- **THEN** `ProductProfile` reports a `capability-invalid-component` warning naming the invalid target

### Requirement: Trial catalog field migration adapter
WHEN `ProductProfile` reads catalog metadata for capabilities, source locations, and risk rules, the profile SHALL accept both canonical keys (`components`, `availability`, `sources`, `risk_policy`, `risk_classification`) and trial `x-*` keys (`x-components`, `x-availability`, `x-source`, `x-risk-policy`, `x-risk-classification`), with canonical keys taking precedence when both exist, and SHALL preserve unknown attributes and untouched trial fields byte-identically on round-trip edits.

#### Scenario: Trial catalog attributes project without mutating files
- **WHEN** a `type: Component` document declares `x-source: [pkgs/rego]` and `x-risk-classification` alongside an unknown `x-trial-note` attribute
- **THEN** the adapter projects the source path and risk classification while leaving `x-source`, `x-risk-classification`, and `x-trial-note` intact on an unrelated patch

#### Scenario: Canonical key takes precedence over trial x-key
- **WHEN** a `type: Capability` document declares both `availability: available` and `x-availability: proposed`
- **THEN** the adapter reads `available` and preserves both frontmatter keys unchanged during unrelated updates

### Requirement: Policy inheritance and applicability evaluation
WHEN the catalog policy engine evaluates applicable rules for affected suites, products, components, capabilities, source paths, and workflow activities, the engine SHALL separate organizational authority from applicability selectors, SHALL retain the strongest applicable minimum assurance tier and every mandatory condition from all matching rules, SHALL report contradictory policies explicitly, and SHALL prevent an installed bundle or child declaration from weakening an inherited floor.

#### Scenario: Shared component and workflow combine obligations
- **WHEN** an affected shared component carries a `shared` risk classification requiring independent review and the active workflow activity requires independent human approval with a quorum condition
- **THEN** the evaluation retains independent human approval as the strongest minimum, preserves the quorum condition, and cites both contributing policy authorities

#### Scenario: Child declaration cannot weaken suite floor
- **WHEN** a suite policy sets minimum assurance `independent review` for shared components and an installed bundle or child component declares a weaker minimum `separate actors`
- **THEN** the evaluation retains `independent review` as the effective minimum and flags the attempted weakening explicitly

#### Scenario: Catalog-free repository and missing required classification
- **WHEN** a repository has no product catalog and the configured workflow baseline requires a risk classification for the activity
- **THEN** evaluation applies the configured baseline floor and reports the missing classification as `Unknown` rather than low risk
