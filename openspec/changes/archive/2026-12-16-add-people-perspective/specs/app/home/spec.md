# Spec Delta

## MODIFIED Requirements

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL offer a keyboard-accessible picker in Account and the Command Palette for `Product owner`, `Director of Engineering`, `Director of Product`, `Architect`, `Engineering Lead`, `Team Lead`, and `Engineer` with distinct questions and priorities. WHEN the persona changes, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new perspective reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

#### Scenario: Change perspective from Account
- **WHEN** the user opens Account and selects Architect with the keyboard
- **THEN** the Home perspective changes to Architect and the active profile stays the same

#### Scenario: Saved leadership choices
- **WHEN** a user saves Team Lead or Director of Product in setup and returns to Today
- **THEN** Team Lead prioritizes blockers and assignments and Director of Product prioritizes work linked to products and delivery risk

#### Scenario: Existing director
- **WHEN** setup loads the saved key `engineering-director`
- **THEN** the picker shows Director of Engineering with the same priority order
