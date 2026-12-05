# Design: Git Worktree Workspace Lifecycle (`workspace-lifecycle`)

## Architecture

```mermaid
flowchart LR
  CLI["CLI: workspace create|rename|reset|delete"] --> RPC["Server RPCs:\ncreate_workspace / rename_workspace\nreset_workspace / delete_workspace"]
  RPC --> CORE["Pure Inquiry helpers\n(pkgs/server/core/lifecycle.mbt)"]
  CORE --> GIT["RealMachine -> git worktree / branch / reset"]
  GIT --> RECON["Reconcile + save projects.toml\n+ publish workspaces_changed"]
```

## Key Design Decisions

1. **Pure `Inquiry[T]` Git Operations**:
   - Every lifecycle command runs through `Inquiry` `ToolCall`s to `@core.ToolName::git()` so all safety refusals and argument assembly are unit-tested deterministically across targets without spawning processes.
   - `git_create_worktree` checks `git show-ref --verify --quiet refs/heads/<branch>` first: if the branch exists, runs `git worktree add <path> <branch>`; otherwise creates the branch with `git worktree add -b <branch> <path> [<start_point>]`.
   - `git_rename_worktree` validates `@app.LineName(new_branch)` and runs `git -C <ws_root> branch -m <new_branch>`.
   - `git_reset_worktree` inspects `git -C <ws_root> status --porcelain`; if dirty and `hard == false`, refuses cleanly without discarding edits; otherwise runs `git -C <ws_root> reset --hard <target|HEAD>`.
   - `git_delete_worktree` refuses removing the project's default/main workspace, then runs `git -C <store> worktree remove [--force] <ws_root>`.

2. **Consistent Re-Observation & Event Publishing**:
   - After any mutation succeeds, `App` re-observes `entry.anchor`, reconciles `projects.toml`, and publishes `workspaces_changed` with `force=true` so all connected web/desktop views update immediately.
