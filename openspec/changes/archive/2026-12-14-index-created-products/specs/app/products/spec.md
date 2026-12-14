## ADDED Requirements

### Requirement: Index a product on creation

WHEN the server creates a product in a new or existing OKF bundle, the server SHALL include a relative link with the product title and any supplied description in the index, preserve existing index content and avoid duplicate entries.

#### Scenario: First product in a new bundle
- **WHEN** a user creates Moonbase at `/products/moonbase/product.md` with a description and an inline charter in an empty project
- **THEN** the root index has one matching list entry and strict validation with the product profile passes

#### Scenario: Add a product to an existing bundle
- **WHEN** a user creates a product in a bundle with prose and entries for other products
- **THEN** the preview includes the index change and the save keeps the previous content and adds the entry

#### Scenario: Repeat the create request
- **WHEN** the client repeats the same create request
- **THEN** the index still contains one entry for that product

#### Scenario: Review a product without a description
- **WHEN** a user previews and saves a product without a description in guided setup
- **THEN** the saved index matches the reviewed text and contains one link without a description

#### Scenario: The index changes after review
- **WHEN** a different writer edits the index before the user confirms the preview
- **THEN** the server refuses the stale review and keeps the edit
