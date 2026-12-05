# Proposal

## Why

Inspecting the live macOS desktop app and running a Chromium UI audit after PR #63 exposed visual, layout, interaction, and preview-fidelity gaps across the adaptive workspace shell. The sidebar renders flat path-heavy rows without glyphs or working collapse, the top bar clips or overlaps its workspace grade badge against perspective tabs, Plan board lanes stop short of filling the canvas vertically, mobile layouts overflow in Build, Review, and Workflow Studio, and preview workflows in Build, Review, and Studio lose item isolation or block valid transitions.

This change brings `apps/web` into alignment with the Minimal Card Tree and Moonrockz adaptive shell design, fixes every confirmed P1–P3 UI, layout, keyboard, contrast, and preview-workflow defect, and updates the shell specs so requirements, design, and tests agree.

## What Changes

- **Minimal Card Tree sidebar & glyphs:** Replace plain path-heavy sidebar rows with compact minimal cards styled through `--rui-sidebar-item-*` variables, using closed typed `Glyph` and `GlyphSize` enums (`Repo`, `Folder`, `Branch`, `Commit`, `Home`, `ChevronDown`, `ChevronRight`, `Warning`), leading with the branch or detached revision, showing the workspace rollup grade badge and workspace count pill, and removing full paths from sidebar cards (keeping paths in tooltips, the main header strip, and `Find…`).
- **Dedicated project tree disclosure:** Add a dedicated collapse/expand transition (`ProjectTreeToggled`) for multi-workspace projects that works without closing the mobile project sheet, prunes removed project IDs on `ProjectsListed`, and shows the active branch when collapsed.
- **Top bar, Plan board, and responsive layouts:** Prevent the top-bar workspace switcher from overlapping perspective tabs or clipping the grade badge across 320–1440 px viewports, stretch Plan board lanes to fill vertical canvas height, make Build rows stack cleanly on narrow viewports with the gate inspector anchored below the project strip, adapt Review's three-pane layout to available workspace width with reachable mobile Concept Peek, and wrap Workflow Studio controls cleanly on narrow screens.
- **Preview workflow fidelity (Build, Review, Studio):** Fix `resolve_open_gates` to add missing required stage artifacts, key Review reading packets and read state by active workflow item, render Structured, Preview, and Source from one shared requirement model with inline clickable dictionary terms, preserve Studio source drafts across format switches with honest validation of the supported subset, and wire Plan/Studio diagram chips to real stage/item actions.
- **History, empty state, keyboard, contrast, and ARIA:** Reconcile Back/Forward workspace targets against cached workspaces so stale URNs fall back cleanly, add an `Add project…` control and branch-neutral Git hint to the bare-repository empty state, keep `Escape` working and prevent `Option+Arrow` hijacking inside text fields, restore focus when closing the gate inspector, raise badge and dark-mode primary button contrast to at least 4.5:1 across all three color schemes, and add tablist arrow-key navigation plus explicit pressed/current ARIA states.
- **UI bundle & tests:** Regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, update `apps/web/pkg.generated.mbti`, and expand unit and Playwright browser tests.

### Out of Scope

- New server RPC commands, persistence schemas, or composed workspace mounts (`workspace-sources`).
- Creating, renaming, or deleting Git worktrees (`workspace-lifecycle`).
- Live `moonrockz/diagrams.mbt` execution or replacing the local `Mockup` data provider (`canonical-intent`, `rdf-core`, `scorecards-and-sdlc`).
- Changes to `pkgs/contracts`, `pkgs/server/core`, `apps/cli`, `apps/desktop`, `apps/desktop-host`, `pkgs/mdc`, `pkgs/ears`, `pkgs/okf`, `pkgs/rego`, or `apps/tools`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/workspace-shell`: Specify Minimal Card Tree sidebar cards with glyphs, workspace grade badges, collapsible multi-workspace project disclosure (including mobile sheet behavior), non-overlapping top-bar switcher and full-height Plan board lanes, per-item Review packets with consistent three-mode rendering and inline term links, non-blocking Build gate simulation, responsive Build/Review/Studio layouts, reconciled workspace history, branch-neutral empty-workspace guidance with `Add project…`, overlay keyboard/focus handling, and ARIA tablist/toggle semantics.
- `app/ui`: Require at least 4.5:1 text contrast on small badges and primary buttons across all three color schemes and both light and dark appearances.

## Tracking

Implementation tasks are grouped in `tasks.md`. Beads issue IDs will be added when implementation starts.

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-web` (`apps/web`): sidebar card tree, typed `Glyph`/`GlyphSize` enums, `ProjectTreeToggled` + `collapsed_projects` pruning, responsive CSS tokens and contrast palette, per-item Review packets, gate-simulator artifact creation, Studio draft/parser fixes, overlay keyboard/focus handling, ARIA semantics, unit tests, and `pkg.generated.mbti`.
  - `moonrockz/mission-control-server` (`pkgs/server`): regenerated `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.
- **Unpublished test suites affected:**
  - `tests/launch-browser/launch.spec.cjs`: sidebar card tree, project collapse/expand, mobile sheet disclosure, top-bar non-overlap, and per-item Review packet checks.
