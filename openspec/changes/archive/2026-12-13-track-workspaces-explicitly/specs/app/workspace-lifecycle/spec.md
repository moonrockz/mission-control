# Spec Delta

## MODIFIED Requirements

### Requirement: Create Git worktree workspace
WHEN a client invokes `create_workspace` for a Git project with a valid target path and branch name, the server SHALL add the Git worktree, SHALL register exactly the created checkout, SHALL publish `workspaces_changed`, and SHALL return the `WorkspaceMutation` result.

#### Scenario: Create linked worktree on a new branch
- **WHEN** a client calls `create_workspace` on a Git project with a new folder path and branch `feat/billing`
- **THEN** the server creates the Git worktree, returns the populated `WorkspaceMutation` containing the new workspace, and publishes `workspaces_changed`

#### Scenario: Create refused on plain folder project
- **WHEN** a client calls `create_workspace` on a non-Git plain folder project
- **THEN** the server refuses the call with a clear message explaining that Git is required

### Requirement: Delete non-default Git worktree
WHEN a client invokes `delete_workspace` for a registered linked Git worktree other than the default, the server SHALL remove the worktree, SHALL publish `workspaces_changed`, and SHALL return the updated `WorkspaceMutation`. WHERE the target is the default workspace or Git primary worktree, the server SHALL refuse deletion.

#### Scenario: Default workspace deletion refused
- **WHEN** a client calls `delete_workspace` targeting the project's default workspace
- **THEN** the server refuses the call and keeps the workspace intact

### Requirement: Delete non-default workspace from the UI
WHEN a user selects `Delete workspace…` on the card of an available non-default linked checkout, the UI SHALL ask for confirmation with an optional force flag for dirty worktrees and call `delete_workspace` without first opening the target. WHERE the target is the default or Git primary worktree, the UI SHALL disable deletion. WHEN the deleted workspace was open in another view, that view SHALL select the remaining default.

#### Scenario: Delete a peer worktree from the UI
- **WHEN** a user keeps A open, activates `Delete workspace…` on the inactive linked checkout B, and confirms deletion
- **THEN** the UI calls `delete_workspace`, removes the peer worktree from the sidebar, and keeps A open

#### Scenario: Default workspace cannot be deleted
- **WHEN** opening B has made it the project's default workspace
- **THEN** `Delete workspace…` is unavailable for B in the UI and command palette and the server refuses even a stale request to delete it

### Requirement: Primary sidebar card hover action overlay
WHEN a user hovers over or focuses inside a primary sidebar project or workspace card, the UI SHALL reveal a right-aligned action overlay without shifting row height or badge alignment. WHERE the card is a Git project card, the overlay SHALL offer Add workspace, worktree creation and project removal. WHERE the card is a Git workspace card, the overlay SHALL offer Forget workspace and, for available checkouts, branch rename, reset and deletion of eligible linked worktrees.

#### Scenario: Hover over a Git project card reveals quick actions
- **WHEN** a user hovers over a Git project card in the primary sidebar while connected
- **THEN** the card reveals a hover overlay containing `Create worktree workspace…` and `Remove project from list` without shifting the card's idle layout

#### Scenario: Hover over a non-default Git worktree card reveals lifecycle actions
- **WHEN** a user hovers over a non-default linked worktree card in the primary sidebar while connected
- **THEN** the card reveals a hover overlay containing `Rename workspace branch…`, `Reset workspace…`, and `Delete workspace…`

#### Scenario: Keyboard focus reveals sidebar card actions
- **WHEN** a user tabs into a primary sidebar project or workspace card's action controls
- **THEN** the action overlay becomes visible and interactive via keyboard activation

## ADDED Requirements

### Requirement: Add a workspace
WHEN the user opens Add workspace for a Git project, the UI SHALL accept a checkout path and offer discovery of worktrees and local branches on request. WHEN the user selects a branch, the UI SHALL offer its checkout or request a destination and confirmation to create one. IF the selected checkout belongs to another project, THEN the server SHALL refuse the binding.

#### Scenario: Select a checked-out branch
- **WHEN** a user selects billing and confirms the existing checkout B
- **THEN** B becomes available without a Git checkout, reset or change of branch

#### Scenario: Select a branch without a checkout
- **WHEN** the user confirms a new destination for the existing local branch billing
- **THEN** the server creates a linked worktree at that branch and registers only the result

#### Scenario: Registration fails after Git succeeds
- **WHEN** Git creates B and the instance cannot save the registration
- **THEN** the user sees the partial result and a way to bind B without recreating or removing it

### Requirement: Bind only an existing branch
WHEN the user confirms an existing branch without a checkout, the server SHALL require that exact local branch and selected tip and SHALL NOT create, reset or substitute a branch. IF the selection is stale at confirmation, THEN the server SHALL refuse the operation before creating a destination or saving membership.

#### Scenario: Branch disappears before confirmation
- **WHEN** the user selects billing, another process removes the local branch and the user confirms
- **THEN** the local branch and destination remain absent even if origin still has billing and the dialog offers refresh

### Requirement: Forget a Git workspace
WHEN a user confirms Forget workspace, the server SHALL remove only that registration, preserve the project, Git state, files and history, and publish the saved membership to connected views. WHEN the open registration disappears, the UI SHALL clear its route and data and select the remaining default or the empty project.

#### Scenario: Forget the last dirty checkout
- **WHEN** the user forgets the only registered checkout with uncommitted changes
- **THEN** the project remains with zero registrations, the changes stay on disk and a refresh does not re-add the checkout

#### Scenario: Protect the primary checkout
- **WHEN** a linked worktree becomes the default and the primary checkout is registered second
- **THEN** the primary checkout can be forgotten but cannot be deleted through the app
