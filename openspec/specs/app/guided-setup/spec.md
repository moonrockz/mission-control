# app/guided-setup Specification

## Purpose

Help a person start with an empty instance or a known repository and resume setup across the terminal and Home.

## Requirements

### Requirement: Home on automatic launch

WHEN an automatic launch selects a current or last project, the UI SHALL open Home with the project available and preserve deliberate project and workspace routes.

#### Scenario: Return with no intent

- **WHEN** the last project has no intent
- **THEN** Home opens and the project remains available

### Requirement: Shared progress

WHEN a person opens setup in Home or runs `mission-control setup`, the system SHALL reuse saved choices, offer optional steps with scope and perspective guidance, and allow skipping, leaving, resuming and editing.

#### Scenario: Resume in another client

- **WHEN** a person saves Architect in Home, skips repository registration and runs `mission-control setup --status`
- **THEN** the command shows Architect and outstanding setup without changing any file in the checkout

#### Scenario: New repository

- **WHEN** a person runs `mission-control setup .` in a different checkout
- **THEN** the command identifies existing records and offers relevant remaining steps without assigning an owner or creating a product automatically

### Requirement: Persona preview and intrinsic terms

WHEN a person selects a persona in setup, the UI SHALL preview Today before saving and use the saved default on return without changing authority. The system SHALL define Perspective and Persona in the intrinsic dictionary and illustrate them in Knowledge.

#### Scenario: Preview only

- **WHEN** a person previews Engineer and leaves without saving
- **THEN** the previous persona stays active

### Requirement: Config DB records

The system SHALL allow creation and reuse of multiple Company, Organization, Foundation, Line of Business, Department, Team, Individual, product and component records without a mandatory hierarchy and support explicit membership, group, ownership and repository links.

#### Scenario: Return to a linked product

- **WHEN** a team owns a product and a repository provides its component
- **THEN** Home and Config DB expose the saved links after setup and existing catalog authoring remains available

#### Scenario: Unknown owner

- **WHEN** a person saves a team alone twice
- **THEN** one team is available for reuse and no ownership is inferred

### Requirement: Accessible setup

WHILE setup is open, the UI SHALL show the checklist beside the active step on wide screens and above it on narrow screens, with keyboard navigation, visible focus, theme colors and a review of saved relationships.

#### Scenario: Keyboard skip

- **WHEN** a person activates Skip for now with the keyboard
- **THEN** the next step has focus and the skipped step remains available
