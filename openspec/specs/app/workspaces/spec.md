# app/workspaces Specification

## Purpose

Represent each repository project as zero or more peer workspaces and each plain-folder project as exactly one workspace, discovered through open-closed VCS backends with deterministic URN identities and live switching.

```text
Project (Folder anchor -> 1 workspace | Repository anchor -> 0..N peer workspaces)
  +-- Workspace (urn:mc:ws:<slug>-<fnv1a32hex>, Position, FolderState)
```

## Requirements

### Requirement: Peer workspaces under a project
Each repository project SHALL expose only explicitly added or created workspaces, including zero, and each plain-folder project SHALL expose exactly one workspace. WHEN a project has one or more workspaces, the system SHALL derive one deterministic default workspace from the present workspaces (most recently opened present workspace, else the first present workspace, or the first registered one if all are missing).

#### Scenario: Plain folder project
- **WHEN** a user adds a folder `/code/notes` that is not a Git repository
- **THEN** the project exposes exactly one workspace with the `folder` backend at `/code/notes`

#### Scenario: Git repository with two worktrees
- **WHEN** a Git repository has checkouts at `/code/payments` and `/worktrees/payments-billing` and the user adds only the latter
- **THEN** the project exposes only `/worktrees/payments-billing` with the `git` backend

#### Scenario: Bare Git repository with zero worktrees
- **WHEN** a user adds a bare Git repository `/code/payments.git` that has no checked-out worktrees
- **THEN** the project reports an empty workspace set with zero workspaces

#### Scenario: Repository store is unavailable
- **WHEN** the repository store of a listed project cannot be read or its backend is unavailable
- **THEN** the system reports an unavailable state with the reason and its registered workspaces

### Requirement: Stable URN workspace identity
The system SHALL assign each workspace a deterministic RFC 8141 URN of the form `urn:mc:ws:<slug>-<fnv1a32hex>` derived solely from the canonical root path of that workspace. The identifier SHALL remain unchanged when the checked-out branch changes or when workspaces appear in another order.

#### Scenario: Branch switch preserves identity
- **WHEN** a user runs `git switch feat/billing` inside checkout `/worktrees/payments-billing`
- **THEN** the workspace keeps the exact same `urn:mc:ws:` identifier

#### Scenario: Reordered worktree output preserves identity
- **WHEN** the VCS backend lists the same two checkout paths in reverse order
- **THEN** each checkout keeps the same URN identifier

### Requirement: Workspace checkout position
Each workspace SHALL report its exact checkout state as unversioned, on an unborn branch, on a branch with a full hexadecimal revision ID, or detached at a full hexadecimal revision ID.

#### Scenario: Detached Git worktree
- **WHEN** a Git worktree is detached at commit `0123456789abcdef0123456789abcdef01234567`
- **THEN** the workspace reports a detached position at `0123456789abcdef0123456789abcdef01234567` with no branch name

#### Scenario: Unborn Git branch
- **WHEN** a newly initialized Git repository is on branch `main` with no commits yet
- **THEN** the workspace reports an unborn position on line `main`

#### Scenario: Missing worktree folder
- **WHEN** a registered Git worktree folder no longer exists on disk
- **THEN** the workspace remains listed with folder state `Missing`

### Requirement: Open and switch workspaces
WHEN a client opens a workspace of a project, the server SHALL record the last-opened time on both that workspace and its project and SHALL publish updated workspace details to connected views without modifying files in the working tree.

#### Scenario: Open a peer workspace
- **WHEN** a user switches to a peer workspace of project 1
- **THEN** the server returns the updated workspace with its last-opened time and connected views receive the workspace update event

#### Scenario: Open a workspace whose folder is missing
- **WHEN** a client opens a remembered workspace whose folder no longer exists on disk
- **THEN** the server records the last-opened time, returns the workspace with folder state `Missing`, and does not fail the call

#### Scenario: Unknown workspace identifier
- **WHEN** a client requests to open a workspace URN that does not belong to the project
- **THEN** the server refuses the call with a message that names the workspace identifier

### Requirement: Direct workspace resolution
WHEN a client lists or opens registered workspaces, or reads a workspace resource, the server SHALL resolve membership from instance data without listing Git worktrees or branches. IF a checkout is missing, belongs to another repository or resolves to a different root, THEN the server SHALL keep its registration unavailable for content reads and checkout changes. WHEN a user opens a missing registration, the server SHALL still save its opening time in the instance.

#### Scenario: Read one of many
- **WHEN** a user reads a document in A with 22 unrelated linked worktrees
- **THEN** the server checks A and reads no other checkout to locate that document

#### Scenario: Record a missing workspace
- **WHEN** a user opens a missing registered checkout, restarts and lists workspaces
- **THEN** the registration has the new opening time and stays missing without recreating the folder

#### Scenario: Same path, different repository
- **WHEN** another repository replaces the folder of A
- **THEN** the old project cannot use A to read or change that repository

#### Scenario: Unknown identifier
- **WHEN** a caller supplies a workspace identifier for an unregistered sibling to any workspace operation
- **THEN** the server refuses it without probing that sibling or registering it
