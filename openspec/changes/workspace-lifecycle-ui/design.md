# Design

## Context

See [proposal.md](proposal.md) for motivation. The server already exposes `create_workspace`, `rename_workspace`, `reset_workspace`, and `delete_workspace` (`pkgs/contracts/app/lifecycle.mbt`, `pkgs/server/operations.mbt`) and publishes `workspaces_changed` after every mutation. `apps/web` currently renders nested peer workspace rows in the primary sidebar (`project_rows`) and supports opening them (`OpenWorkspace`), but has no UI dialogs or `ServerCall` variants for the four mutation commands.

## Goals / Non-Goals

**Goals:**
- Model all four workspace lifecycle dialogs as pure, type-safe state machines inside `apps/web`'s existing `Dialog` discriminated union.
- Prevent invalid client states by construction: hide Git mutations on plain-folder projects, disallow `DeleteWorkspace` on the default workspace, and default destructive flags (`hard`, `force`) to `false`.
- Apply returned `WorkspaceMutation.workspaces` immediately while remaining idempotent with the broadcast `workspaces_changed` event.

**Non-Goals:**
- Changing server-side Git validation or error messages.
- Introducing inline editing in sidebar rows (all mutations use accessible modal dialogs matching `AddDialog` and `ConfirmStop`).

## Decisions

The dialog lifecycle below illustrates how each workspace mutation transitions across [UI-1](#ui-1-discriminated-workspace-dialog-state-machine), [UI-2](#ui-2-idempotent-workspace-reconciliation-and-route-updates), and [UI-3](#ui-3-context-aware-triggers-in-workspace-bar-and-command-palette).

### Workspace Mutation Dialog Lifecycle

```mermaid
stateDiagram-v2
  [*] --> Editing : Open dialog
  Editing --> Submitting : Submit valid form
  Editing --> Refused : Missing required input
  Refused --> Editing : User edits field
  Submitting --> [*] : WorkspaceMutation ok
  Submitting --> Refused : Server Refusal
  Editing --> [*] : Cancel or Escape
  Refused --> [*] : Cancel or Escape
```

### UI-1. Discriminated workspace dialog state machine

Extend `Dialog` with a dedicated `WorkspaceLifecycleDialog(WorkspaceDialogState)` variant backed by a single `DialogElement::WorkspaceLifecycleElement` (`id="workspace-lifecycle-dialog"`):
- `WorkspaceDialogKind`:
  - `CreateWorktree(project~ : @app.Project, path~ : String, branch~ : String, start_point~ : String)`
  - `RenameBranch(project~ : @app.Project, workspace~ : @app.Workspace, new_branch~ : String)`
  - `ResetWorktree(project~ : @app.Project, workspace~ : @app.Workspace, target~ : String, hard~ : Bool)`
  - `DeleteWorktree(project~ : @app.Project, workspace~ : @app.Workspace, force~ : Bool)`
- `WorkspaceDialogPhase`: `Editing | Submitting | Refused(String)` (matching `AddState`).
- All field updates reject edits while `Submitting`, clear `Refused(_)` back to `Editing`, and keep `hard` / `force` explicitly unchecked on dialog open.
- **Alternatives considered:** Adding four separate `<dialog>` elements was rejected to keep DOM dialog focus management and `DialogElement` routing simple and uniform.

### UI-2. Idempotent workspace reconciliation and route updates

Add four `ServerCall` variants (`CreateWorkspace`, `RenameWorkspace`, `ResetWorkspace`, `DeleteWorkspace`) returning `WorkspaceMutated(@app.WorkspaceMutation)` or `WorkspaceMutationFailed(@proton_client.ClientFailure)`:
- On `WorkspaceMutated(mutation)`: close the dialog, apply `model.apply_workspaces(mutation.project, mutation.workspaces)`, and when `mutation.action == "create"` and `mutation.workspace` is `Some(ws_id)`, navigate to `WorkspaceRoute(mutation.project, ws_id)` and load its sources/intent/dictionary/SDLC.
- When the server's `workspaces_changed` broadcast arrives right after, `apply_workspaces` reconciles idempotently without duplicate navigation or flicker.
- On `WorkspaceMutationFailed(failure)`: transition the open dialog to `Refused(failure_text(failure))` while preserving all user inputs so the user can fix a branch name or opt into `hard` / `force`.

### UI-3. Primary sidebar hover popover, quick-action overlay, and command palette triggers

- Expose four `Action` variants (`CreateWorkspaceAction`, `RenameWorkspaceAction`, `ResetWorkspaceAction`, `DeleteWorkspaceAction`) with `Action::enabled(model)` enforcing `Connected`, open Git project/workspace (`ws.backend == @app.BackendId::git()`), and `!ws.is_default` for deletion.
- **Hover detail popover (`SidebarHoverPopover`):**
  - Track the hovered/focused sidebar target (`HoveredProject(@app.ProjectId, top_px : Int32, left_px : Int32)` or `HoveredWorkspace(@app.ProjectId, @app.WorkspaceId, top_px : Int32, left_px : Int32)`) in `Model` (or `None` when dismissed on mouse leave, blur, scroll, Escape, or dialog open).
  - Measure the card's viewport bounding rect at the thin JS boundary so the popover renders in `.mc-shell-root` with `position: fixed; left: <sidebar_right + 8>px; top: <clamped_y>px; z-index: 40` and `pointer-events: none` (never clipped by the sidebar's `overflow: auto` scroll container and never blocking clicks).
  - Displays the full title, workspace grade badge, full monospace path, Git branch + short commit revision (or `Plain folder` / `Folder missing`), active OpenSpec change count + active slug, main spec count, open warnings, and available mounted sources.
- **Hover quick-action overlay:**
  - Wrap each primary sidebar `project_row` and `workspace_row` inside a `position: relative` container (`.mc-card-wrap`) whose sibling `.mc-card-hover-actions` overlay sits anchored on the top-right with a subtle background fade scrim:
    - Hidden at rest (`opacity: 0; pointer-events: none`) so the 3-row card stays calm and grade badges remain vertically aligned.
    - Revealed on `.mc-card-wrap:hover` and `.mc-card-wrap:focus-within` (`opacity: 1; pointer-events: auto`), and rendered as sibling `<button>` elements rather than nested `<button>` elements for valid accessible HTML.
    - Project cards expose `+` (`Create worktree workspace…`, Git only) and `×` (`Remove project from list`); workspace cards expose Rename, Reset, and Delete (non-default Git worktrees only).
- Register matching Command Palette entries with search keywords (`worktree`, `branch`, `reset`, `delete`).
- On `Desktop` surface, `CreateWorktree` can also offer the existing `ChooseFolder` bridge when picking a parent directory, while `Browser` uses text path input directly.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| User accidentally discards uncommitted work via Reset or Delete. | `hard` and `force` always default to `false`; the server refuses dirty worktrees unless the user explicitly checks the confirmation box and resubmits. |
| Active `modularize-web-ui` refactor on another branch touches `apps/web/` files. | Keep `workspace-lifecycle-ui` state types and dialog views isolated in a dedicated `workspace_lifecycle.mbt` file (or land after `modularize-web-ui` merges) to minimize merge friction. |
