# Spec Delta

## MODIFIED Requirements

### Requirement: Project of the current folder
WHEN a user opens Mission Control and gives no folder, the system SHALL open the listed project whose plain folder or registered checkout root is the deepest ancestor of the current folder. IF no listed project contains it, THEN the system SHALL open the project that the user opened last.

#### Scenario: Folder in a project
- **WHEN** the list has plain folders `/code/research` and `/code/research/papers`, and the user runs `mission-control web` in `/code/research/papers/2026`
- **THEN** the system opens `/code/research/papers`

#### Scenario: Folder inside a linked Git worktree
- **WHEN** the list has Git repository `/code/payments` and the user runs `mission-control web` inside its registered linked worktree `/worktrees/payments-billing/src`
- **THEN** the system opens project `payments` focused on the `/worktrees/payments-billing` workspace

#### Scenario: Folder inside a listed Git submodule
- **WHEN** the list has both `/code/payments` and its Git submodule `/code/payments/vendor/shared-lib`, and the user runs `mission-control web` in `/code/payments/vendor/shared-lib/src`
- **THEN** the system opens the `shared-lib` project

#### Scenario: Other folder
- **WHEN** no listed project contains the current folder and the user opened `/code/research` last
- **THEN** the system opens `/code/research`

## ADDED Requirements

### Requirement: Explicit checkout admission
WHEN a user adds a Git folder or a subfolder of a checkout, the server SHALL register only its canonical checkout root under the project for the common store. WHEN the user launches without a path, the system SHALL resolve the current folder against local registrations without enumerating repository worktrees or registering the current directory.

#### Scenario: Unregistered sibling
- **WHEN** only checkout A is registered and the user starts the app from sibling B without a path
- **THEN** B stays unregistered and the last-project fallback applies if no registered ancestor matches

#### Scenario: Add a sibling twice
- **WHEN** the user adds B and then a subfolder of B
- **THEN** the existing project has exactly A and B and one registration for B

### Requirement: Review old workspace paths
WHEN the instance reads a version 1 project file, the server SHALL preserve each repository path and opening time as a candidate until the user selects it, SHALL leave plain folders usable and SHALL NOT infer consent from an opening time or position in the list. WHEN the user confirms a selection, the server SHALL save only confirmed memberships atomically and keep unselected history available for later binding.

#### Scenario: Defer selection
- **WHEN** a project has three old checkouts and the user dismisses the choice or saves a different project
- **THEN** all three choices and times survive restart and none enters the active set

#### Scenario: Confirm a subset
- **WHEN** the user confirms only B and restarts
- **THEN** only B is registered with its prior identifier and opening time, the prompt stays closed and A is available to bind

#### Scenario: Save fails
- **WHEN** the instance cannot persist the selection
- **THEN** it reports the failure and keeps the prior file and visible registration set unchanged
