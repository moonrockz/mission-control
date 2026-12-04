# Proposal

## Why

The web UI now shows only a project name and path when a user opens a project. Backend modules for workspaces, intent, dictionaries, scorecards, and workflows are not built yet. Users need to try the shell layout before those modules exist. Adding the unified adaptive shell over the live project list lets users add real projects and test the Plan, Build, Review, and Settings flows now. A status bar chip shows that preview surfaces use local mockup data.

## What Changes

- Replace the placeholder main project canvas in `apps/web` with the **Unified Adaptive Shell**. Keep the live project connection, project add/remove/open flows, primary sidebar toggle (`Ctrl+B` / `Cmd+B`), command palette (`Ctrl+K` / `Cmd+K`), and stop flow.
- Add three activity perspectives to the top bar and command palette: **Plan** (workflow board and diagram preview with an on-demand gate inspector), **Build** (grouped delivery pipeline list with gate inspector), and **Review** (reading packet with inline concept peek, EARS spec diff blocks, scorecard breakdown, and review sign-off).
- Add immutable Back and Forward navigation history (`Alt+Left`, `Alt+Right`, top-bar arrows, and command palette actions) across opened projects, perspectives, and preview items.
- Add selectable color schemes (**Moonrockz**, **Minimal**, and **Warm Editorial**) and appearance overrides (**System**, **Light**, and **Dark**) stored in browser local storage, with **Moonrockz** and **System** as defaults.
- Add a full-page **Settings** overlay (`Back to Workspace` / `Esc`) scoped by active project and application, including canned SDLC workflow presets, project gate threshold preview, an interactive **Workflow Studio** preview, and appearance controls.
- Add a visible **Mockup** chip to the status bar to show that SDLC workflow, intent, knowledge, dictionary, and scorecard panels render local preview data over the live project list.
- Keep all mockup preview data isolated behind a dedicated pure module in `apps/web` so later changes can replace it with live server contracts without rewriting the shell layout.
- Rebuild and commit `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

### Out of Scope

- Backend persistence or server RPC commands for peer workspaces, Git worktrees, composed mounts, project config files, canonical intent, knowledge base search, RDF data dictionaries, `DocumentScorer` backends, or `moonrockz/diagrams.mbt` execution. Later OpenSpec changes (`workspace-model`, `canonical-intent`, `openspec-adapter`, `rdf-core`, `data-dictionary`, `scorecards-and-sdlc`, and `workspace-lifecycle`) add those modules and replace the mockup provider step by step.
- Desktop-only native window features beyond the shared UI served by `pkgs/server`.

## Capabilities

### New Capabilities
- `app/workspace-shell`: Unified adaptive shell with Plan, Build, and Review perspectives, Back/Forward navigation history, full-page Settings and Workflow Studio preview, selectable color schemes, and a status bar mockup indicator over live projects.

### Modified Capabilities
- `app/ui`: Extend the status bar requirement with the mockup indicator chip, and extend the light and dark theme requirement to support selectable color schemes and appearance choices while preserving operating system default behavior.
- `app/command-palette`: Add perspective switching (`Plan`, `Build`, `Review`), Back/Forward navigation, and opening Settings to the palette action list.

## Tracking

Implementation tasks are grouped in `tasks.md`. Beads issue IDs will be added when implementation starts.

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-web` (`apps/web`): shell state, pure navigation history, perspective/theme/settings types, mockup workspace fixture provider, Rabbita views, unit tests, and `pkg.generated.mbti`.
  - `moonrockz/mission-control-server` (`pkgs/server`): regenerated `pkgs/server/ui/bundle.mbt` produced by `mise run web:bundle`.
- **Unpublished test suites affected:**
  - `tests/launch-browser/launch.spec.cjs`: add browser checks for the mockup chip, perspective switching, Back/Forward navigation, color scheme switching, and full-page Settings while preserving all existing project and sidebar checks.
- **No changes to:** `pkgs/contracts`, `pkgs/server/core`, `apps/cli`, `apps/desktop`, `pkgs/okf`, `pkgs/mdc`, `pkgs/ears`, `pkgs/rego`, or `apps/tools`.
