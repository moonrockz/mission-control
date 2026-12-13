# Spec Delta

## MODIFIED Requirements

### Requirement: Product record type
WHEN `mission-control product list` writes a declared product, product suite, or standalone component in JSONL format, the command SHALL write one `product` record at version `0.2.0` matching `apps/cli/schemas/product/0.2.json`, including optional `shared_components`, `policy_summary`, and nested component `attributes`, `source_paths`, and `policy_summary` fields, with every union in wrapper form.

#### Scenario: Product record matches schema
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `kind` `"Product"`, `"Suite"` or `"Component"`
- **THEN** the record has top-level key `product`, version `0.2.0`, no reserved key conflict, and matches `apps/cli/schemas/product/0.2.json`

#### Scenario: Kind as a constructor name
- **WHEN** `mission-control product list --format jsonl` writes a declared product, a product suite and a standalone component
- **THEN** the field `kind` of the three `product` objects is `"Product"`, `"Suite"` and `"Component"`

#### Scenario: Inline charter and missing charter
- **WHEN** `mission-control product list --format jsonl` writes the suite `Office` with an inline `## Charter` and a standalone component with no charter
- **THEN** the `product` object of `Office` has `"charter":{"Present":{"source":"InlineSection","title":"Office",...}}`, the object of the component has `"charter":"Missing"`, and no charter has a field `status`

#### Scenario: Linked charter
- **WHEN** `mission-control product list --format jsonl` writes a product whose charter is the linked document `/charter.md` of the bundle `kb/billing`
- **THEN** the `product` object has `"charter":{"Present":{"source":{"LinkedDocument":{"bundle_label":"kb/billing","document_path":"/charter.md"}},...}}`, and the object of `Present` has no field `bundle_label` and no field `document_path`

#### Scenario: Versioning strategy and lifecycle
- **WHEN** `mission-control product list --format jsonl` writes the suite `Office` with the custom versioning strategy `yearly` and the lifecycle `Active`, and its component `Editor` with the lifecycle `Active`
- **THEN** the `product` object has `"versioning_strategy":{"Custom":"yearly"}` and `"lifecycle":"Active"`, and the item of `Editor` in `components` has `"lifecycle":"Active"`

#### Scenario: Each versioning strategy and lifecycle
- **WHEN** `mission-control product list --format jsonl` writes a `product` record
- **THEN** each field `versioning_strategy` in the object and in its `components` is one of `"SemVer"`, `"CalVer"`, `"DateBased"` and `{"Custom":<text>}`, and each field `lifecycle` is one of `"Experimental"`, `"Active"`, `"Deprecated"` and `{"Custom":<text>}`

#### Scenario: Target kind of a connection
- **WHEN** `mission-control product list --format jsonl` writes a product with a connection to a product, a connection to a component and a connection whose target the server cannot find
- **THEN** the field `target_kind` of the three items of `connections` is `"Product"`, `"Component"` and `"Unresolved"`

#### Scenario: Standalone component holds no members
- **WHEN** `mission-control product list --format jsonl` writes a standalone component
- **THEN** the `product` object has `"kind":"Component"`, no field `suite`, `"member_products":[]` and `"components":[]`

#### Scenario: Free text stays text
- **WHEN** `mission-control product list --format jsonl` writes a product whose component has `kind: ui` and whose requirements document has `status: stable`
- **THEN** the item of the component in `components` has `"kind":"ui"`, and the item of the document in `requirements` has `"status":"stable"`

#### Scenario: Product record includes optional shared components, component attributes, and policy summary
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `shared_components`, `policy_summary`, and nested component `attributes` and `source_paths`
- **THEN** the record has top-level key `product`, version `0.2.0`, wrapper-form unions, and matches `apps/cli/schemas/product/0.2.json`

## ADDED Requirements

### Requirement: Product capability and policy baseline record types
WHEN `mission-control product list --format jsonl` writes a declared capability or a workspace policy baseline (`--include-baseline`), the command SHALL write a `product.capability` record at version `0.2.0` matching `apps/cli/schemas/product.capability/0.2.json` or a `product.policy_baseline` record at version `0.2.0` matching `apps/cli/schemas/product.policy_baseline/0.2.json`, with every union in wrapper form.

#### Scenario: Capability record matches schema
- **WHEN** `mission-control product list --format jsonl` emits a `product.capability` record
- **THEN** the record has top-level keys `v` (`"0.2.0"`) and `product.capability`, includes title, bundle label, document path, availability, contributing components, declared source paths, and policy summary, and matches `apps/cli/schemas/product.capability/0.2.json`

#### Scenario: Policy baseline record matches schema
- **WHEN** `mission-control product list --include-baseline --format jsonl` emits a `product.policy_baseline` record
- **THEN** the record has top-level keys `v` (`"0.2.0"`) and `product.policy_baseline`, includes project ID, workspace ID, baseline policy summary, and unknown-classification status, and matches `apps/cli/schemas/product.policy_baseline/0.2.json`
