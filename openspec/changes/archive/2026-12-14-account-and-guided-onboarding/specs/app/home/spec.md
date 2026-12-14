# Spec Delta

## ADDED Requirements

### Requirement: First use and return

WHEN a new user opens Home for the first time, the UI SHALL open optional setup with a persona preview and retain known repository context.

#### Scenario: Deliberate route

- **WHEN** a user opens a deliberate project or workspace link
- **THEN** the destination stays active without an automatic checklist

#### Scenario: Existing installation

- **WHEN** a user has previous setup data or prior project activity
- **THEN** Home keeps saved choices and offers relevant remaining steps without interrupting the user

#### Scenario: Finish later

- **WHEN** a user skips a step or finishes later and restarts
- **THEN** setup stays closed and the terminal and Home resume from the saved progress

#### Scenario: Other repository

- **WHEN** a user visits a different repository
- **THEN** guidance reuses the personal choices and offers links for that repository

### Requirement: Review directory relationships

WHEN a user edits an Individual or a Team, the system SHALL support selecting existing records, explicit creation, distinct identifiers for equal names, review of membership changes from either end and separate direct ownership.

#### Scenario: Membership changes

- **WHEN** an Individual leaves one of two Teams after review
- **THEN** both views show the remaining membership and preserve direct ownership, group relationships and permissions

#### Scenario: Missing team

- **WHEN** the user searches for an unknown team name
- **THEN** no Team exists until the user explicitly creates it

## MODIFIED Requirements

### Requirement: Home opens on Today

WHEN the page opens with no route or with the route `#/home`, the UI SHALL select Home and show Today with the setup checklist on first use and the saved persona question on return.

#### Scenario: First page

- **WHEN** a returning user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows Today and My reviews tabs, the Today breadcrumb and the current question as the main heading
