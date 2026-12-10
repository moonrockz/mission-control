# Spec Delta

## ADDED Requirements

### Requirement: Product record type
WHEN `mission-control product list` writes a declared product, product suite, or standalone component in JSONL format, the command SHALL write one `product` record at version `0.1.0` conforming to `product/0.1` JSON Schema, naming the project ID, workspace ID, kind (`product`, `suite`, or `component`), title, version, versioning strategy, lifecycle, owner, suite and member products, custom attributes, charter summary, requirements, connections, declared components, and problem count.

#### Scenario: Product record matches schema
- **WHEN** `mission-control product list --format jsonl` writes a `product` record with `kind` `product`, `suite`, or `component`
- **THEN** the record has top-level key `product`, version `0.1.0`, no reserved key conflict, and matches `apps/cli/schemas/product/0.1.json`
