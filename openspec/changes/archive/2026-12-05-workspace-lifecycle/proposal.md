# Change Proposal: Git Worktree Workspace Lifecycle (`workspace-lifecycle`)

## Why

Mission Control observes and switches between Git worktree workspaces, yet creating, renaming, resetting, and deleting worktrees still requires dropping out to raw `git worktree` commands outside the server and CLI.

## What Changes

1. **Shared Contracts (`pkgs/contracts`)**:
   - Add `Create`, `Rename`, `Reset`, and `Delete` verbs to `WorkspaceCommand` (`workspace create`, `workspace rename`, `workspace reset`, `workspace delete`).
   - Add `pkgs/contracts/app/lifecycle.mbt` defining `CreateWorkspace`, `RenameWorkspace`, `ResetWorkspace`, `DeleteWorkspace`, and `WorkspaceMutation`, and register `create_workspace`, `rename_workspace`, `reset_workspace`, and `delete_workspace` in `pkgs/contracts/app/commands.mbt`.
2. **Pure Git Worktree Lifecycle (`pkgs/server/core` + `pkgs/server`)**:
   - Implement pure `Inquiry`-based Git worktree lifecycle helpers (`git_create_worktree`, `git_rename_worktree`, `git_reset_worktree`, `git_delete_worktree`) enforcing safety refusals (non-Git projects, invalid branch names, dirty worktree reset without `--hard`, deleting the default/main worktree).
   - Wire `create_workspace`, `rename_workspace`, `reset_workspace`, and `delete_workspace` in `pkgs/server/operations.mbt`, reconciling remembered workspaces and publishing `workspaces_changed` after each mutation.
3. **CLI Commands (`apps/cli`)**:
   - Wire `mission-control workspace create|rename|reset|delete` in `apps/cli/command/workspace.mbt`, `execute.mbt`, and `usage.mbt` supporting both text and JSONL output through the instance server.

## Capabilities

### New Capabilities
- `app/workspace-lifecycle`: Server RPCs and pure Git worktree lifecycle operations (`create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace`) with safety checks and live `workspaces_changed` publishing.

### Modified Capabilities
- `contracts/commands`: Add `workspace create`, `workspace rename`, `workspace reset`, `workspace delete`, and their four app RPCs.
- `cli/workspace`: Add `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete` CLI commands.

## Impact

- `pkgs/contracts/`: Updated `contract.mbt`, `contract_wbtest.mbt`, new `app/lifecycle.mbt`, updated `app/commands.mbt`, `app/app_test.mbt`.
- `pkgs/server/`: New `core/lifecycle.mbt` + `core/lifecycle_test.mbt`, updated `operations.mbt` + `operations_wbtest.mbt`.
- `apps/cli/`: Updated `command/workspace.mbt`, `command/execute.mbt`, `command/usage.mbt`, `command/workspace_test.mbt`.
