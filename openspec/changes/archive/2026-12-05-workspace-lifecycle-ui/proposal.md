# Proposal

## Why

Mission Control already implements server-side Git worktree lifecycle RPCs (`create_workspace`, `rename_workspace`, `reset_workspace`, and `delete_workspace`) and CLI commands, yet users cannot create, rename, reset, or delete peer workspaces from the browser or desktop UI. Leaving worktree management exclusively in the CLI breaks the workflow when a user is reviewing projects and switching workspaces inside the adaptive shell.

## What Changes

- Add workspace lifecycle actions to the web UI (`apps/web`) when an open project uses the Git backend (`BackendId::git()`):
  - **Create worktree workspace dialog** (`create_workspace`): accepts folder path, branch name, and optional start point, validates inputs before submit, shows server refusals inline, and switches to the newly created workspace on success.
  - **Rename workspace branch dialog** (`rename_workspace`): pre-fills the active workspace's current branch, submits the new branch name, and updates the workspace list via `WorkspaceMutation` / `workspaces_changed`.
  - **Reset workspace dialog** (`reset_workspace`): accepts an optional target ref (defaulting to `HEAD`) and an explicit `Hard reset (discard uncommitted changes)` checkbox matching the server's dirty-tree guard.
  - **Delete workspace confirmation dialog** (`delete_workspace`): available only for non-default Git worktrees, with an optional force checkbox when uncommitted files exist, and falls back cleanly to the default workspace on removal.
- Add a hover and keyboard-focus **detail popover** and **quick-action overlay** to primary sidebar project and workspace cards:
  - **Detail popover:** Appears cleanly outside the right edge of the primary sidebar (positioned in viewport coordinates so sidebar scrolling never clips it), displaying the full title, full monospace path, Git branch and revision (or plain-folder status), workspace grade, active change/spec counts, open findings, and available mounted sources without cluttering the compact 3-row card.
  - **Quick-action overlay:** Sibling overlay container with a subtle gradient scrim (zero nested `<button>` elements, zero idle layout shift), offering `Create worktree workspace…` (Git projects) and `Remove project from list` on project cards, and `Rename workspace branch…`, `Reset workspace…`, and `Delete workspace…` (non-default Git worktrees only) on workspace cards.
- Also surface those actions in the command palette (`Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, `Delete workspace…`).
- Keep plain-folder projects clean by hiding or disabling Git worktree mutations when the active project uses the `folder` backend.
- Rebuild and commit `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

### Out of Scope

- Changing the existing server RPC contracts (`pkgs/contracts/app/lifecycle.mbt`) or Git execution logic (`pkgs/server/operations.mbt`).
- Supporting non-Git VCS backends (such as `jj`) or remote Git push/fetch operations.
- Reorganizing `apps/web/` into sub-packages (handled separately by `modularize-web-ui`).

## Capabilities

### New Capabilities

<!-- Extends existing workspace-lifecycle and command-palette capabilities. -->

### Modified Capabilities

- `app/workspace-lifecycle`: Add UI dialog and guard requirements for creating, renaming, resetting, and deleting Git worktrees from the web and desktop UI.
- `app/command-palette`: Add workspace lifecycle actions (`Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, `Delete workspace…`) when a Git workspace is open.

## Tracking

Tracked by Beads feature **`moonbase-wry.1`** under epic **`moonbase-wry`** (*Live workspace UX, change navigation, and diagnostics monitor*).

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-web` (`apps/web`): pure workspace lifecycle dialog state machine, `ServerCall` variants, command palette actions, Rabbita dialog views, and unit tests.
  - `moonrockz/mission-control-server` (`pkgs/server/ui/bundle.mbt`): regenerated UI bundle.
- **Unpublished test suites affected:**
  - `tests/launch-browser/launch.spec.cjs`: end-to-end Playwright coverage for creating, renaming, resetting, and deleting a Git worktree from the web UI.
