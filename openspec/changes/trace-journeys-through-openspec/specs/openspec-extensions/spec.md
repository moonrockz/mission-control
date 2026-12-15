# Spec Delta

## ADDED Requirements

### Requirement: Follow one journey through a change

WHEN an author starts a change with either shared schema, the schema SHALL guide the author to connect a user or system goal in the proposal to design decisions, observable behavior in the specification and a demonstration in the tasks.

#### Scenario: Follow a retry across all four artifacts

- **WHEN** a reviewer reads the installed instructions and templates for both html-design and moonrockz-design
- **THEN** each proposal asks for the goal and path in scope, each design follows a worked example through failure and recovery, each spec connects the behavior to a scenario and each task list asks how to verify that path

#### Scenario: Small change without a diagram

- **WHEN** an author describes a single retry in prose without a diagram, tags or an additional journey file
- **THEN** the existing four artifacts suffice and the schema adds no mandatory heading or new review gate

#### Scenario: Pure refactor without a journey

- **WHEN** a project sets `skip_specs: true` for a pure refactor with no change in behavior
- **THEN** both schemas permit the change without a journey, a specification delta or an invented requirement

### Requirement: Separate a behavior description from its verification

WHEN an author describes behavior before a test exists, the shared guidance SHALL distinguish a requirement or example from a bound check and a result for the revision under review.

#### Scenario: Unbound example

- **WHEN** the author links a Gherkin retry example to an EARS requirement with no implementation
- **THEN** the guidance identifies the example as unverified and directs the author to record the missing check in the tasks

#### Scenario: Direct test of a requirement

- **WHEN** a property test checks that a retry returns the original identity and leaves the matching item count unchanged
- **THEN** the guidance permits linking the requirement to that test and its result without a Gherkin file

#### Scenario: Earlier revision

- **WHEN** a scenario has bindings and the only passing result is from an earlier revision
- **THEN** the guidance distinguishes the historical result from verification of the current revision
