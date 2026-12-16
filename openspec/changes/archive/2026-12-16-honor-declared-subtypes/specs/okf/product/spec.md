# Spec Delta

## ADDED Requirements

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
