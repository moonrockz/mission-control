# Tasks

## 1. Workspace lifecycle state machine and RPC wiring (`moonbase-wry.1`, `UI-1`, `UI-2`)

- [x] 1.1 Define pure `WorkspaceDialogKind`, `WorkspaceDialogPhase`, `WorkspaceDialogState`, and validation/submission helpers in `apps/web/state/workspace_lifecycle.mbt`, wire `Dialog::WorkspaceLifecycleDialog`, `ServerCall` variants (`CreateWorkspace`, `RenameWorkspace`, `ResetWorkspace`, `DeleteWorkspace`) across `apps/web/state/model.mbt` and `apps/web/connection/rpc.mbt`, align the primary-checkout delete guard in `pkgs/server/operations.mbt`, and verify state transitions, default-workspace delete guard, and refusal preservation with unit tests in `apps/web/state/workspace_lifecycle_wbtest.mbt`.

## 2. Dialog views, sidebar hover popover & action overlay, and command palette (`moonbase-wry.1`, `UI-3`)

- [x] 2.1 Add modal dialog views (`create`, `rename`, `reset`, `delete`) using `@rui.dialog` in `apps/web/chrome/workspace_lifecycle.mbt`, add the fixed viewport-positioned primary sidebar card hover detail popover (measured in `apps/web/browser/dom.mbt`, rendered in `apps/web/chrome/workspace_lifecycle.mbt`) plus the sibling `.mc-card-hover-actions` hover/focus overlay with gradient scrim in `apps/web/chrome/chrome.mbt` and `apps/web/theme/styles/page.css`, wire Command Palette actions (`Create worktree workspace…`, `Rename workspace branch…`, `Reset workspace…`, `Delete workspace…`) in `apps/web/state/actions.mbt`, rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify palette availability, popover state transitions, and disabled states with unit tests in `apps/web/state/workspace_lifecycle_wbtest.mbt` and `apps/web/chrome/chrome_wbtest.mbt`.

## 3. End-to-end browser verification (`moonbase-wry.1`)

- [x] 3.1 Add a Playwright browser scenario in `tests/launch-browser/launch.spec.cjs` exercising the primary sidebar card hover detail popover and quick-action overlay along with create, rename, dirty-tree reset refusal + hard reset, and non-default worktree deletion (plus verifying the default workspace cannot be deleted), and verify with `mise run check` and `mise run test:browser`.

## Workflow follow-up

- Run `code-review` against `CODING_STANDARDS.md` and `AGENTS.md`, open PR, sync and archive `workspace-lifecycle-ui`, and close `moonbase-wry.1`.
