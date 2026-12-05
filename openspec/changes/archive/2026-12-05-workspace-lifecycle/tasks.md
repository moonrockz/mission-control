# Tasks: Git Worktree Workspace Lifecycle (`workspace-lifecycle`)

## 1. Shared Contracts
- [x] 1.1 Add `Create`, `Rename`, `Reset`, `Delete` to `WorkspaceCommand` in `pkgs/contracts/contract.mbt` and update `contract_wbtest.mbt`
- [x] 1.2 Add `pkgs/contracts/app/lifecycle.mbt` and register `create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace` in `pkgs/contracts/app/commands.mbt` + `app_test.mbt`

## 2. Pure Git Lifecycle Core & Server RPCs
- [x] 2.1 Implement pure `Inquiry` Git lifecycle helpers (`git_create_worktree`, `git_rename_worktree`, `git_reset_worktree`, `git_delete_worktree`) in `pkgs/server/core/lifecycle.mbt` with 4-target unit tests in `lifecycle_test.mbt`
- [x] 2.2 Wire `create_workspace`, `rename_workspace`, `reset_workspace`, and `delete_workspace` in `pkgs/server/operations.mbt` with real Git integration tests in `operations_wbtest.mbt`

## 3. CLI Workspace Lifecycle Commands & Verification
- [x] 3.1 Wire `workspace create|rename|reset|delete` in `apps/cli/command/workspace.mbt`, `execute.mbt`, and `usage.mbt` with tests in `workspace_test.mbt`
- [x] 3.2 Run `moon info`, `mise run format`, `mise run web:bundle`, `mise run lint`, `mise run validate`, and `moon test`
