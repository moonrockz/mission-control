# Proposal

## Why

Opening one checkout can make the server inspect every worktree repeatedly while the UI requests data for hidden views. Before Studio Form Assist adds more analysis, make the work depend on the checkouts the user selected and the view they opened.

## What Changes

- **BREAKING** Register only Git workspaces that a user creates or explicitly adds. Offer a one-time choice for old records that mix selected and automatically discovered paths. Keep all files and opening history.
- Bind an existing checkout or select a branch and create its checkout. Separate forgetting the local registration from deleting a Git worktree.
- **BREAKING** Show activity associated with registered workspaces by default in Home and Delivery. Offer **Discover repository activity** on demand. Preserve the existing full project query.
- Resolve registered paths directly. Load only the visible view and its dependencies. Share equivalent pending reads and reject stale replies.
- Measure cold and warm journeys, Git work, analysis and rendering before and after the change. Use the results to decide whether further indexing is warranted.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/projects` — local migration, project admission and launch from a current folder.
- `app/workspaces` — explicit membership, readiness and direct resolution.
- `app/workspace-lifecycle` — bind, create, forget and delete safely.
- `cli/workspace` — list registered workspaces, add and forget from the CLI.
- `contracts/commands` — typed membership, discovery and scoped activity commands.
- `app/runs` — derive activity from selected checkouts without a full branch scan.
- `app/home` — scope the Today view and its refresh.
- `app/workspace-shell` — Delivery, navigation, demand loading and reconnect.
- `app/command-palette` — expose membership and discovery actions.
- `app/problems` — defer detailed findings until requested.
- `app/analysis-workers` — share equivalent work and measure complete journeys.

## Tracking

This is the performance landing wave of `moonbase-lyt`, after Wave A (#176) and before Wave B. Work items are `moonbase-lyt.10` through `moonbase-lyt.14`.

## Impact

Published modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli` and `moonrockz/mission-control-web`. The desktop shell uses the same UI. Update the per-instance project file, web bundle, tests, CLI help, guides and screenshots together.

Out of scope are Studio Form Assist, a new database or file watcher, larger worker pools, changes to Git history, automatic branch checkout and changes to live run storage. A persistent index requires separate evidence and a design decision.
