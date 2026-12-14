## ADDED Requirements

### Requirement: Explain how to index a concept

WHEN the library reports `concept-not-indexed`, the library SHALL explain that an entry is a list item that starts with a link and give an example relative to a named index.

#### Scenario: A paragraph links to a product
- **WHEN** the root index links to `products/moonbase/product.md` only in a paragraph
- **THEN** the warning identifies the missing list entry and gives a copyable bullet with the product title, relative path and description

#### Scenario: Apply the suggested entry
- **WHEN** a contributor adds the suggested entry to the indicated index and validates again
- **THEN** the concept has no missing entry or description drift warning
