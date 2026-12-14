# Spec Delta

## ADDED Requirements

### Requirement: One product in setup and Studio

WHEN a user chooses a product in setup, the system SHALL support searching and inspecting existing products, reviewing the repository and whole product or component link, revising the choice and skipping without a checkout write.

#### Scenario: Create with Studio

- **WHEN** a user reviews a new product and confirms the files to write
- **THEN** Studio and Config DB use the same saved workspace document and the user can open it in Studio

#### Scenario: Link only

- **WHEN** a user selects an existing product after inspecting products with equal titles
- **THEN** the saved link identifies the selected source and the checkout stays unchanged

#### Scenario: Legacy links

- **WHEN** setup reads a previous local product
- **THEN** its links and ownership remain available without an automatic conversion or a duplicate product
