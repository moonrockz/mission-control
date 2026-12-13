# app/projects Specification

## Purpose
Keep the list of the folders that the user works in, so that Mission Control is one tool that lists and opens the projects on the machine.

## Requirements

### Requirement: Add a project
WHEN a user adds a folder that exists, the system SHALL put it at the end of the project list of the instance. The system SHALL accept a folder that is not a Git repository.

#### Scenario: First project
- **WHEN** a user adds the folder `/code/research` to an empty list
- **THEN** the list has one project with the name `research` and the path `/code/research`

### Requirement: Refused folder
IF a user adds a path that does not exist or that is not a folder, THEN the system SHALL keep the list as it is and SHALL give a message that names the path and the problem.

#### Scenario: Path of a file
- **WHEN** a user adds the path `/code/notes.txt`, which is a file
- **THEN** the message says that `/code/notes.txt` is not a folder, and the list does not change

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

### Requirement: Remove a project
WHEN a user removes a project from the list, the system SHALL remove the entry and SHALL NOT change a file in the folder.

#### Scenario: Files stay
- **WHEN** a user removes the project `/code/research`
- **THEN** the list does not have the project, and the folder and its files are the same

### Requirement: Folder that no longer exists
WHILE the folder of a listed project does not exist, the system SHALL keep the project in the list and SHALL show `Folder not found`.

#### Scenario: Folder was moved
- **WHEN** a user moves the folder of a listed project to another place and a view connects
- **THEN** the view lists the project with the text `Folder not found`

### Requirement: Live changes
WHEN the project list changes, the system SHALL show the change in all connected views of the instance without a reload.

#### Scenario: Two views
- **WHEN** a browser and a desktop window are connected and the user adds a project in the browser
- **THEN** the window shows the project

### Requirement: Open project of each view
Each view SHALL have its own open project, and SHALL keep it after a reload.

#### Scenario: Two browsers
- **WHEN** one view opens `research` and another view opens `docs`
- **THEN** each view keeps its own project after a reload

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
