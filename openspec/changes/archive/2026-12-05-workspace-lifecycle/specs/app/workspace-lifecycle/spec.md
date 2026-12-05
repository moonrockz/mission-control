# app/workspace-lifecycle Specification

## Purpose
Provide safe, server-orchestrated creation, branch renaming, resetting, and deletion of Git worktree peer workspaces with live workspace event updates.

## ADDED Requirements

### Requirement: Create Git worktree workspace
WHEN a client invokes `create_workspace` for a Git project with a valid target path and branch name, the server SHALL add the Git worktree, SHALL reconcile the project workspace set, SHALL publish `workspaces_changed`, and SHALL return the `WorkspaceMutation` result.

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
WHEN a client invokes `delete_workspace` for a non-default Git worktree, the server SHALL remove the worktree, SHALL publish `workspaces_changed`, and SHALL return the updated `WorkspaceMutation`. WHERE the target is the default workspace, the server SHALL refuse deletion.

#### Scenario: Default workspace deletion refused
- **WHEN** a client calls `delete_workspace` targeting the project's default workspace
- **THEN** the server refuses the call and keeps the workspace intact
