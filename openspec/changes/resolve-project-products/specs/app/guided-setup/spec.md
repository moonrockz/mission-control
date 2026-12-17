## MODIFIED Requirements

### Requirement: Accessible setup

WHILE setup is open, the UI SHALL provide a checklist and keyboard access to each applicable step, visible focus, theme colors and a review of saved relationships. WHEN a step replaces the checklist, the UI SHALL offer a way back to its originating row.

#### Scenario: Keyboard skip

- **WHEN** a person activates Skip for now with the keyboard
- **THEN** the next step has focus and the skipped step remains available

#### Scenario: Return to the checklist

- **WHEN** a person leaves the association chooser with Back on a wide or narrow screen
- **THEN** the Product association row has keyboard focus and the draft stays with the selected Project

## ADDED Requirements

### Requirement: Required Product association

WHEN a person opens or saves Project setup, the system SHALL show completion only for a registered Project with at least one resolved Product, independently of optional progress, in Home and the CLI.

#### Scenario: Defer

- **WHEN** a person registers a project, finishes later or skips every optional step without a resolved Product
- **THEN** registration, browsing, partial saves and resume remain available and Project setup stays incomplete

#### Scenario: Reopen after a change

- **WHEN** the last member leaves the linked Suite
- **THEN** reopening shows the explicit link, no inherited Product and the required step open again

### Requirement: Review Project links

WHEN a person edits associations, the system SHALL support selection and creation of Products, Product Suites and Components through Studio, show all explicit links and inherited Products before confirmation and after save, and require explicit confirmation and applicable permissions for changes.

#### Scenario: Edit several links

- **WHEN** a person selects more than one kind and reviews the draft
- **THEN** the person can inspect each path, revise or cancel without a write and confirm only the selected links for that Project

#### Scenario: Create with a preview

- **WHEN** a person proposes a new Component
- **THEN** the person can choose a Product or Suite, see the files and confirm creation separately from saving links

#### Scenario: Changed or denied

- **WHEN** permissions or reviewed inputs change or a write fails
- **THEN** setup refuses stale changes, identifies any saved files, preserves existing data and offers recovery without an automatic retry

### Requirement: Assisted associations

WHEN a person requests suggestions, the system SHALL use the configured Assist account and provider safeguards, require evidence review and explicit acceptance into a draft, and keep manual entry available.

#### Scenario: A name matches

- **WHEN** a suggested Suite has the same name as the Organization
- **THEN** setup shows the evidence without selecting or saving the link by name

#### Scenario: No eligible provider

- **WHEN** no eligible provider is available
- **THEN** no request is sent and manual selection and creation remain available

#### Scenario: A reviewed path changes

- **WHEN** a Component changes owner after inspection but the Product count stays the same
- **THEN** manual and assisted confirmation require a fresh review of the changed paths without a write or provider retry
