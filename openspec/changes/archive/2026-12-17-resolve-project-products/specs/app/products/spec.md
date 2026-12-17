## ADDED Requirements

### Requirement: Project associations

WHEN a person inspects a Project or a Product, the system SHALL resolve current explicit Project links to Products, Product Suites and Components in either direction, using the open RDF model and the same behavior for subclasses. The system SHALL follow Component ownership to a Product or Suite and Suite membership to all member Products, preserve distinct paths and count each Product identity once.

#### Scenario: More than one path

- **WHEN** a synthetic Project links a Suite with two Products and a Component of that Suite and links one of the Products directly
- **THEN** both Products appear once with all paths, and the reverse view shows the Project and the paths without any extra saved link

#### Scenario: Extension and membership change

- **WHEN** a workspace subclass of Product Suite gains or loses a member and setup reopens
- **THEN** the new membership applies to direct and Component paths and to reverse lookup without a new confirmation of the Suite

#### Scenario: Broken graph

- **WHEN** a target is missing, archived, ambiguous, cyclic, empty or has no owner
- **THEN** traversal terminates, reports unresolved links and counts only reachable active Products, without using a display name to repair a link

#### Scenario: Inspect a Suite or Component

- **WHEN** a person inspects a linked Component or Suite with no reachable Products
- **THEN** Linked Projects includes the explicit association even though it gives no completion, and excludes unrelated Projects

#### Scenario: Another checkout

- **WHEN** two checkouts use the same title and document path and access to the selected source is lost
- **THEN** an unavailable source cannot resolve through the other checkout and reveals no restricted details

#### Scenario: Preserve ownership

- **WHEN** the last Project link changes in legacy version 1, 2 or 3 data with an owned Product and a named Component
- **THEN** reopening preserves independent ownership, prior record identity and unrelated choices without binding a label to a Studio document

#### Scenario: Partial membership

- **WHEN** a Suite declares one active member and one missing member
- **THEN** the result includes both the valid path and a diagnostic for the missing member
