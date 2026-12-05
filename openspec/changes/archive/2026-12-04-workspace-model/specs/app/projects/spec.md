# Spec Delta

## MODIFIED Requirements

### Requirement: One entry for each folder
The system SHALL list each plain folder and each repository store one time. WHEN a user adds a folder already in the list, a subfolder of a Git checkout, or a linked Git worktree that shares its Git common directory with a listed project, the system SHALL open that existing project and SHALL NOT add a second project. WHEN a user adds a Git submodule, the system SHALL treat the submodule as its own Git repository.

#### Scenario: Another way to write the path
- **WHEN** the list has `/code/research` and a user adds `/code/research/../research/`
- **THEN** the list has one project, and the system opens it

#### Scenario: Add a sibling Git worktree
- **WHEN** the list has Git repository `/code/payments` and a user adds its linked worktree `/worktrees/payments-billing`
- **THEN** the list still has one project for `payments`, and the reply identifies the existing project and the `payments-billing` workspace

#### Scenario: Add a subfolder of a Git checkout
- **WHEN** the list has Git repository `/code/payments` and a user adds `/code/payments/services/api`
- **THEN** the list still has one project for `payments`, and the reply identifies the `/code/payments` workspace

#### Scenario: Add a Git submodule
- **WHEN** the list has Git repository `/code/payments` and a user adds its Git submodule `/code/payments/vendor/shared-lib`
- **THEN** the list adds a distinct Git project anchored on the submodule repository store

#### Scenario: Add a bare Git repository
- **WHEN** a user adds a bare Git repository `/code/payments.git`
- **THEN** the list has one project named `payments` anchored on `/code/payments.git`

### Requirement: Project of the current folder
WHEN a user opens Mission Control and gives no folder, the system SHALL open the listed project whose plain folder or linked checkout root is the deepest ancestor of the current folder. IF no listed project contains it, THEN the system SHALL open the project that the user opened last.

#### Scenario: Folder in a project
- **WHEN** the list has plain folders `/code/research` and `/code/research/papers`, and the user runs `mission-control web` in `/code/research/papers/2026`
- **THEN** the system opens `/code/research/papers`

#### Scenario: Folder inside a linked Git worktree
- **WHEN** the list has Git repository `/code/payments` and the user runs `mission-control web` inside its linked worktree `/worktrees/payments-billing/src`
- **THEN** the system opens project `payments` focused on the `/worktrees/payments-billing` workspace

#### Scenario: Folder inside a listed Git submodule
- **WHEN** the list has both `/code/payments` and its Git submodule `/code/payments/vendor/shared-lib`, and the user runs `mission-control web` in `/code/payments/vendor/shared-lib/src`
- **THEN** the system opens the `shared-lib` project

#### Scenario: Other folder
- **WHEN** no listed project contains the current folder and the user opened `/code/research` last
- **THEN** the system opens `/code/research`

### Requirement: Project names
The system SHALL derive each project's default single-line display title and optional single-line caption from pluggable metadata derivers (such as Git repository details and the folder path) unless the user supplies explicit values. WHILE two projects in the list share the same display title, the system SHALL also show the parent folder of each.

#### Scenario: Default title from folder name
- **WHEN** a user adds `/code/research` without a custom title or caption
- **THEN** the project has the display title `research` and no caption

#### Scenario: Derived caption from Git remote
- **WHEN** a user adds a Git repository `/code/payments` whose `origin` remote is `git@github.com:acme/payments.git` without an explicit caption
- **THEN** the project has the display title `payments` and the derived caption `acme/payments`

#### Scenario: Custom title and caption
- **WHEN** a user configures `/code/payments` with title `Payments Platform` and caption `Billing and checkout services`
- **THEN** the project details report title `Payments Platform`, caption `Billing and checkout services`, and folder name `payments`

#### Scenario: Same name
- **WHEN** the list has `/work/docs` and `/home/docs` with their default title `docs`
- **THEN** the system shows `docs` with `work`, and `docs` with `home`

### Requirement: Project details
The system SHALL give these details of a project: its ID, its name, its display title, its optional caption, its path, its backend identifier, the state of its folder, the time when the user added it, and the time when the user opened it last, if the user opened it.

#### Scenario: Project that was never opened
- **WHEN** a user adds a project and does not open it
- **THEN** its details have the time when the user added it and no time of the last open

#### Scenario: Git project details
- **WHEN** a user adds a Git repository `/code/payments`
- **THEN** its details report backend identifier `git`

### Requirement: Project ID
The system SHALL give each project a deterministic RFC 8141 URN identifier of the form `urn:mc:proj:<slug>-<fnv1a32hex>`, derived from its canonical folder or repository store anchor. The ID SHALL stay the same across restarts, branch changes, and removing and re-adding the same anchor, and two distinct anchors SHALL have distinct IDs.

#### Scenario: Removed and added again
- **WHEN** a user removes the project for `/code/research` and adds `/code/research` again
- **THEN** the project receives the same `urn:mc:proj:` URN identifier

#### Scenario: Two projects with the same folder name
- **WHEN** a user adds `/work/docs` and `/home/docs`
- **THEN** the two projects receive distinct `urn:mc:proj:docs-` URN identifiers

#### Scenario: Bare repository slug
- **WHEN** a user adds the bare Git repository `/code/payments.git`
- **THEN** its URN identifier begins with `urn:mc:proj:payments-`

### Requirement: Saved list
The system SHALL save the project list in `projects.toml` with a format number, each project's `title` and optional `caption`, and native TOML RFC 3339 offset datetime timestamps for `added` and `opened`. IF the file is damaged or has a newer format, THEN the server SHALL report a failure that names the file, and SHALL NOT change the file.

#### Scenario: Newer format
- **WHEN** `projects.toml` has a format number that the server does not know
- **THEN** the server does not start, the message names `projects.toml`, and the file is the same

#### Scenario: Timestamp without timezone offset
- **WHEN** `projects.toml` stores `added` as a local datetime without a timezone offset (such as `2025-12-03T00:00:00`)
- **THEN** the server treats `projects.toml` as damaged, reports the field and file name, and does not change the file

#### Scenario: Omitted title defaults from anchor
- **WHEN** `projects.toml` omits `title` on a project entry for `/code/payments.git`
- **THEN** the server loads the project with the default display title `payments`
