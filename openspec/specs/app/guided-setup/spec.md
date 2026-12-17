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
- **THEN** Home and Linked Data expose the saved links after setup and existing catalog authoring remains available

#### Scenario: Unknown owner

- **WHEN** a person saves a team alone twice
- **THEN** one team is available for reuse and no ownership is inferred

### Requirement: Accessible setup

WHILE setup is open, the UI SHALL provide a checklist and keyboard access to each applicable step, visible focus, theme colors and a review of saved relationships. WHEN a step replaces the checklist, the UI SHALL offer a way back to its originating row.

#### Scenario: Keyboard skip

- **WHEN** a person activates Skip for now with the keyboard
- **THEN** the next step has focus and the skipped step remains available

#### Scenario: Return to the checklist

- **WHEN** a person leaves the association chooser with Back on a wide or narrow screen
- **THEN** the Product association row has keyboard focus and the draft stays with the selected Project

### Requirement: Choose repository setup

WHEN a person opens New repository or Set up existing repository on Today, Set up project for a selected project, or the equivalent setup command, the system SHALL offer repository setup with the intended project and workspace selected and separate local demo and real work choices.

#### Scenario: Registered project

- **WHEN** the person selects Set up project for a project other than the last one opened
- **THEN** setup shows that project and its detected configuration and links, with a choice of guided setup or a separate demo copy

#### Scenario: New starter

- **WHEN** the person confirms a reviewed starter at an unused local destination
- **THEN** setup creates a local Git repository with the selected structure, no sample work and no remote

### Requirement: Review repository changes

WHEN a person chooses a target and optional additions, the system SHALL inspect without writes, prefill known choices, show what stays and the exact proposed additions and conflicts, and require explicit confirmation of the current review before it makes changes.

#### Scenario: Unregistered repository

- **WHEN** a person previews a local checkout and cancels
- **THEN** the files, registration (including moved workspace roots), setup choices and relationships do not change

#### Scenario: Project vocabulary

- **WHEN** a checkout defines a resource subclass in RDF and uses it for existing knowledge
- **THEN** preview and confirmation keep that resource with its exact type and parent behavior without a duplicate or extra authority

#### Scenario: Dirty checkout

- **WHEN** a person confirms additions and repeats setup in a checkout with staged, unstaged and untracked work
- **THEN** the history, index, edits and existing relationships remain intact and setup creates no duplicate file or record

#### Scenario: Target changes or permission fails

- **WHEN** a path conflicts, a review is stale, or trust or write access is missing
- **THEN** setup refuses the unsafe write, identifies the problem and allows a fresh review after correction

#### Scenario: Interrupted setup

- **WHEN** a write fails after an addition
- **THEN** setup reports the failure and a fresh review accounts for completed work without replacing user files, using existing-repository review for a partial starter or a fresh destination for a demo

### Requirement: Local Orbit Calendar demo

WHEN a person confirms a demo or a demo copy, the system SHALL create a separate local repository with deterministic linked sample work for Calendar reminder #42 and identify simulated activity and external-only functions.

#### Scenario: Explore the example

- **WHEN** the person follows the reminder from Today
- **THEN** Home, Intents, Agents, Delivery, Knowledge, Linked Data, Processes and People expose related issue, product, team, roadmap, OpenSpec, review, evidence, knowledge, sample activity and workflow data through the application services

#### Scenario: Copy from an existing project

- **WHEN** a person chooses a demo copy for a project with private files and settings
- **THEN** setup leaves the source unchanged and includes no source files, history, secrets or credentials in the demo

### Requirement: Safe local lifecycle

WHEN a person sets up, explores, resets or exits a demo, the system SHALL keep the operation local, preserve user data and limit reset and exit to the selected demo.

#### Scenario: Repeat or leave

- **WHEN** a person confirms reset and later exits the demo
- **THEN** the original sample is available after reset and exit returns to ordinary work without deleting user changes or other projects

#### Scenario: Unverified target

- **WHEN** a person requests reset or exit for an ordinary project or a substituted target
- **THEN** the system refuses the operation without modifying the project

#### Scenario: Separate activity

- **WHEN** a person reopens a demo on an instance with another demo and private projects
- **THEN** Today and sample sessions show only that demo and the server refuses live provider requests for it

#### Scenario: Offline operation

- **WHEN** a person uses repository setup in the CLI or Home
- **THEN** setup does not push, send notifications, start automation, read credentials or call a cloud service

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
