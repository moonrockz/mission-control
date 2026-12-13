# app/workspace-lifecycle Specification

## Purpose
Provide safe, server-orchestrated creation, branch renaming, resetting, and deletion of Git worktree peer workspaces with live workspace event updates.

## Requirements

### Requirement: Create Git worktree workspace
WHEN a client invokes `create_workspace` for a Git project with a valid target path and branch name, the server SHALL add the Git worktree, SHALL register exactly the created checkout, SHALL publish `workspaces_changed`, and SHALL return the `WorkspaceMutation` result.

#### Scenario: Create linked worktree on a new branch
- **WHEN** a client calls `create_workspace` on a Git project with a new folder path and branch `feat/billing`
- **THEN** the server creates the Git worktree, returns the populated `WorkspaceMutation` containing the new workspace, and publishes `workspaces_changed`

#### Scenario: Create refused on plain folder project
- **WHEN** a client calls `create_workspace` on a non-Git plain folder project
- **THEN** the server refuses the call with a clear message explaining that Git is required

### Requirement: Rename workspace branch
WHEN a client invokes `rename_workspace` for a Git workspace with a valid branch name, the server SHALL rename the workspace's active branch, SHALL publish `workspaces_changed`, and SHALL return the updated `WorkspaceMutation`.

#### Scenario: Invalid branch name refused
- **WHEN** a client calls `rename_workspace` with an empty or malformed branch name
- **THEN** the server refuses the call without modifying the Git repository

### Requirement: Reset workspace with dirty-tree guard
WHEN a client invokes `reset_workspace` on a dirty Git worktree without `hard = true`, the server SHALL refuse the call to protect uncommitted changes. WHEN `hard = true` or the worktree is clean, the server SHALL reset the worktree and SHALL publish `workspaces_changed`.

#### Scenario: Dirty worktree refused without hard flag
- **WHEN** a worktree has uncommitted modifications and a client calls `reset_workspace` with `hard = false`
- **THEN** the server refuses the call and leaves uncommitted files untouched

### Requirement: Delete non-default Git worktree
WHEN a client invokes `delete_workspace` for a registered linked Git worktree other than the default, the server SHALL remove the worktree, SHALL publish `workspaces_changed`, and SHALL return the updated `WorkspaceMutation`. WHERE the target is the default workspace or Git primary worktree, the server SHALL refuse deletion.

#### Scenario: Default workspace deletion refused
- **WHEN** a client calls `delete_workspace` targeting the project's default workspace
- **THEN** the server refuses the call and keeps the workspace intact

### Requirement: Create worktree workspace from the UI
WHEN a user opens a Git project and activates `Create worktree workspace…`, the UI SHALL show a modal dialog with fields for target folder path, branch name, and optional start point. WHEN the user submits valid inputs, the UI SHALL call `create_workspace`, SHALL show any server refusal inline without clearing the fields, and SHALL open the new workspace on success. WHERE the active project is a plain folder without Git, the UI SHALL NOT offer worktree creation.

#### Scenario: Create a worktree from the UI dialog
- **WHEN** a user opens a Git project, opens `Create worktree workspace…`, enters a sibling path and branch `feat/ui-worktree`, and submits
- **THEN** the UI calls `create_workspace`, closes the dialog, lists the new peer workspace in the sidebar, and switches to it

#### Scenario: Keep draft fields on server refusal
- **WHEN** the server refuses `create_workspace` because the branch already exists
- **THEN** the dialog stays open, displays the server refusal message inline, and preserves the user's typed path and branch

### Requirement: Rename workspace branch from the UI
WHEN a user activates `Rename workspace branch…` on an open Git workspace, the UI SHALL show a modal dialog pre-filled with the active branch name. WHEN the user submits a new branch name, the UI SHALL call `rename_workspace`, SHALL show any refusal inline, and SHALL close the dialog and display the updated branch name on success.

#### Scenario: Rename active branch in the UI
- **WHEN** a user opens `Rename workspace branch…`, replaces the branch with `feat/renamed`, and submits
- **THEN** the UI calls `rename_workspace`, closes the dialog, and shows `feat/renamed` in the sidebar and workspace header

### Requirement: Reset workspace from the UI with dirty-tree guard
WHEN a user activates `Reset workspace…` on an open Git workspace, the UI SHALL show a modal dialog with an optional target ref field and a `Hard reset (discard uncommitted changes)` checkbox defaulting to unchecked. WHEN the user submits, the UI SHALL call `reset_workspace` with the selected `hard` flag and SHALL display any dirty-tree refusal inline so the user can review before retrying.

#### Scenario: Dirty worktree requires explicit hard-reset opt-in
- **WHEN** a user submits `Reset workspace…` on a dirty worktree with `hard` unchecked
- **THEN** the server refuses the call and the dialog stays open showing the refusal message while leaving the `hard` checkbox available

### Requirement: Delete non-default workspace from the UI
WHEN a user selects `Delete workspace…` on the card of an available non-default linked checkout, the UI SHALL ask for confirmation with an optional force flag for dirty worktrees and call `delete_workspace` without first opening the target. WHERE the target is the default or Git primary worktree, the UI SHALL disable deletion. WHEN the deleted workspace was open in another view, that view SHALL select the remaining default.

#### Scenario: Delete a peer worktree from the UI
- **WHEN** a user keeps A open, activates `Delete workspace…` on the inactive linked checkout B, and confirms deletion
- **THEN** the UI calls `delete_workspace`, removes the peer worktree from the sidebar, and keeps A open

#### Scenario: Default workspace cannot be deleted
- **WHEN** opening B has made it the project's default workspace
- **THEN** `Delete workspace…` is unavailable for B in the UI and command palette and the server refuses even a stale request to delete it

### Requirement: Primary sidebar card hover popover
WHEN a user hovers over or focuses a primary sidebar project or workspace card, the UI SHALL display a floating detail popover aligned to the right edge of the sidebar without clipping inside the sidebar scroll container. The popover SHALL show the full name, full path, Git branch or revision status, and loaded telemetry (grade, active changes, warnings, and mounts). WHEN the pointer leaves and focus exits, the UI SHALL dismiss the popover.

#### Scenario: Hover over a sidebar workspace card shows detail popover
- **WHEN** a user hovers over a project or workspace card in the primary sidebar
- **THEN** a floating popover appears to the right of the sidebar showing the full path, Git branch or revision, and loaded workspace telemetry without clipping

#### Scenario: Leaving the card dismisses the popover
- **WHEN** the user moves the pointer off the sidebar card and presses Escape or moves focus away
- **THEN** the detail popover closes cleanly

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
