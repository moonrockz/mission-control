# Design

## Context

See [proposal.md](proposal.md) for why this change exists and which published modules it affects.

`apps/web` (`moonrockz/mission-control-web`) renders the unified adaptive workspace shell (`Plan`, `Build`, `Review`, and full-page `Settings`) in Rabbita on top of `@moonbit-community/rui` and live `@app.Project` / `@app.ProjectWorkspaces` contracts from `pkgs/server`. The pure state machine lives in `apps/web/model.mbt`, preview workflow fixtures live in `apps/web/mockup.mbt`, keyboard dispatch lives in `apps/web/shortcuts.mbt`, and views live in `apps/web/view.mbt`, `apps/web/view_shell.mbt`, `apps/web/view_settings.mbt`, and `apps/web/palette.mbt`.

Two constraints shape every decision below:
1. `@rui.sidebar_menu_button` sets background and border styles inline on the rendered element, so plain CSS class rules lose unless the element overrides `--rui-sidebar-item-*` custom properties.
2. `apps/web/view_wbtest.mbt` enforces that every interactive button in the wide sidebar and command palette maps cleanly to `actions(model)`, while `tests/launch-browser/launch.spec.cjs` queries controls by ARIA role and accessible name across Chromium, WebKit, and Firefox.

## Goals / Non-Goals

**Goals:**
- Align the sidebar with the Minimal Card Tree design using closed typed `Glyph` and `GlyphSize` enums, `--rui-sidebar-item-*` card styling, branch-first labels, rollup grade badges, and a dedicated project tree disclosure transition.
- Eliminate layout overlap, clipping, and overflow across 320 px to 1440 px viewports in the top bar, Plan board, Build pipeline, Review reader, and Workflow Studio.
- Keep Build gate simulation, Review reading packets, and Workflow Studio editing internally consistent per workflow item and per source format.
- Enforce WCAG AA 4.5:1 text contrast on status/grade badges and primary buttons across `Moonrockz`, `Minimal`, and `Warm Editorial` in both `Light` and `Dark` appearances, and complete keyboard, focus, and ARIA semantics.

**Non-Goals:**
- Changing server RPC contracts, `projects.toml` storage, or CLI commands.
- Replacing `apps/web/mockup.mbt` with live server-backed Intent, Knowledge Base, or RDF Data Dictionary queries.
- Adding external icon font or CSS framework dependencies.

## Decisions

Follow one worked example through the shell. A user opens `mission-control` on macOS, where the repository has four peer Git worktrees (`main`, `detached · 50fa9add`, `t3/verify-main-pr63`, and `ci/parallel-binaries`). In the sidebar, the user collapses and expands the project tree without losing the mobile sheet on narrow screens, inspects the `B` rollup grade in both the sidebar card and the top bar, advances `q3-bmad-migration-spike` in `Build` after simulating gate resolution, switches to `Review` for `idempotent-refund-posting` to read its own packet across `Structured`, `Preview`, and `Source`, edits a Mermaid workflow in `Settings -> Workflow Studio` without losing drafts or `Escape` handling, and presses `Back` after a visited worktree is removed.

### UI-1. Minimal Card Tree sidebar with typed glyphs and `--rui-sidebar-item-*` tokens

Plain text rows with full filesystem paths crowd a 256 px sidebar, especially when Git worktree folders have generated names such as `t3-6e30a9f7-a11b64b40a8019fb`. Comparing `backend.to_string() == "folder"` or passing raw SVG path strings and raw `Int32` sizes also weakens domain typing.

**Choice:**
- Define private closed enums `Glyph` (`Folder | Repo | Branch | Commit | Home | ChevronDown | ChevronRight | Warning`) and `GlyphSize` (`Xs | Sm | Md | Lg`) in `apps/web/view.mbt`, and select the project backend glyph by comparing `project.backend == @app.BackendId::folder()`.
- Render multi-workspace projects as an expandable tree header (`chevron + backend glyph + title + workspace count pill`) over indented minimal workspace cards on a subtle left rail. Each workspace card leads on Line 1 with `position_glyph` + branch/detached ref + rollup grade badge + active dot (or warning glyph when missing), and shows the quiet worktree folder name on Line 2 only when it differs from Line 1 (or when missing). Full paths stay in `title` tooltips, the main header strip, and `Find…`.
- Drive card surface, hover, active background, and border colors through `--rui-sidebar-item-*` CSS custom properties on `@rui.sidebar_menu_button` so `rui`'s inline styles render the intended card chrome instead of transparent backgrounds or unbranded active blues.

**Alternative considered:** Replacing `@rui.sidebar_menu_button` with raw `<button>` elements. Rejected because keeping `rui`'s sidebar primitives preserves its keyboard focus behavior, mobile sheet integration, and existing ARIA structure.

### UI-2. Dedicated project tree disclosure and stale-ID pruning

Overloading `OpenProject` inside `Model::choose` to toggle collapse causes two defects: tapping the chevron inside the mobile sheet invokes `leave(...)` and closes the sheet before the user sees the expanded children, and `ProjectsListed` leaves removed `ProjectId`s inside `collapsed_projects`. Because `ProjectId` is a deterministic URN, removing and re-adding the same repository resurrects stale collapsed state.

**Choice:**
- Add a dedicated `Msg::ProjectTreeToggled(@app.ProjectId)` message handled directly in `step_alone` without closing the mobile project sheet (`emit(ProjectTreeToggled(project.id))` instead of `leave(...)`).
- Render a project row's disclosure behavior clearly: when a multi-workspace project is already open, clicking its header dispatches `ProjectTreeToggled(project.id)` (keeping the mobile sheet open and updating `aria-expanded`); when the project is not open, clicking dispatches `ActionChosen(OpenProject(project))`. Because `OpenProject` stays in `actions(model)` for all projects and `OpenWorkspace` stays reachable from `Find…` even when a project tree is collapsed, update `apps/web/view_wbtest.mbt` to verify the exact desktop/sheet button invariant across both expanded and collapsed multi-workspace models.
- Prune `collapsed_projects` inside `ProjectsListed` alongside `history`, `mockups`, and `workspaces`, as shown in [Project tree disclosure and workspace lifecycle](#project-tree-disclosure-and-workspace-lifecycle).

#### Project tree disclosure and workspace lifecycle

```mermaid
stateDiagram-v2
  [*] --> ClosedProject
  ClosedProject --> ExpandedTree: OpenProject (multi-workspace)
  ExpandedTree --> CollapsedTree: ProjectTreeToggled (sheet stays open)
  CollapsedTree --> ExpandedTree: ProjectTreeToggled (sheet stays open)
  ExpandedTree --> ClosedProject: OpenProject (another project)
  CollapsedTree --> ClosedProject: OpenProject (another project)
  ExpandedTree --> [*]: ProjectsListed removes ProjectId (pruned)
  CollapsedTree --> [*]: ProjectsListed removes ProjectId (pruned)
```

**Alternative considered:** Adding `ToggleProjectTree(ProjectId)` to the global `Action` enum and command palette. Rejected because collapsing a sidebar group is a sidebar presentation toggle rather than a navigation command, and listing per-project toggle actions in `Find…` adds noise.

### UI-3. Non-overlapping top bar, full-height Plan board, and container-aware responsive layouts

Chromium testing showed four concrete responsive failures:
- The top bar's non-shrinking `crumb` button overlapped the center perspective tabs at 1000–1440 px and pushed `Settings` offscreen at 320 px.
- `.mc-zen-board` used `align-items: start`, leaving empty vertical space below short lanes.
- Build's fixed 7-column grid overflowed 390 px viewports and its floating gate inspector covered the project strip (`Remove project from list`).
- Review used a viewport-width breakpoint (`64rem`) that squeezed the reading canvas to 314 px at 1100 px when the 256 px sidebar was open, and updated `Concept Peek` below the fold on mobile.

**Choice:**
- **Top bar:** Make `.mc-shell-bar` wrap cleanly into a compact two-row header below `44rem` (row 1: sidebar toggle, Back/Forward, shrinking workspace switcher with `flex: 1 1 auto; min-width: 0`, non-shrinking `.mc-grade`, and right-aligned `Settings`; row 2: centered perspective tabs). On wide screens (`>= 44rem`), use `grid-template-columns: minmax(0, 1fr) auto minmax(0, auto)` with `min-width: 0; overflow: hidden` on the left grid cell and `flex: 0 1 auto; min-width: 0` on both the title and `.mc-ws-pill` so `.mc-grade` never clips or overlaps the tabs.
- **Plan board:** Keep `.mc-zen-board` at `align-items: stretch; flex: 1 1 auto; min-height: 100%` and `.mc-zen-col` at `min-height: 14rem` so lanes fill vertical space on desktop and stay balanced when wrapped.
- **Build & inspector:** Anchor `.mc-float-sheet` inside the perspective body wrapper below `.mc-project-strip` (never over the project header strip). Below `48rem`, switch `.mc-pipe-row` to a clean stacked card layout so stage progress, grade, and readiness stay inside the viewport with zero horizontal overflow.
- **Review:** Enable `container-type: inline-size` on the workspace main canvas so `.mc-review-grid` switches from 3-pane horizontal to stacked layout based on *available workspace width* (`@container (max-width: 60rem)`) rather than full window width. On narrow layouts, clicking an inline dictionary term smoothly scrolls or reveals the Concept Peek panel (or renders an inline peek banner directly in view) so the user sees the definition immediately.
- **Workflow Studio:** Replace `minmax(20rem, 1fr)` with `minmax(min(20rem, 100%), 1fr)` and allow `.mc-seg` stage/format strips to wrap (`flex-wrap: wrap`) so 320 px viewports never overflow horizontally.

**Alternative considered:** Hiding the workspace branch pill on medium viewports. Rejected because branch awareness is central to multi-worktree workflows; shrinking with ellipsis keeps both branch and grade visible.

### UI-4. Single source of truth for per-item Build, Review, and Workflow Studio previews

In the current preview module (`apps/web/mockup.mbt`), `resolve_open_gates` only flips statuses on *existing* artifacts (leaving `q3-bmad-migration-spike` permanently blocked after advancing from `Explore` to `Propose` because it lacks `spec.md` and `tasks.md`). Review also keeps one global `docs` list hardcoded to `mask-card-numbers-in-logs` even when another item is selected, and `Structured`, `Preview`, and `Source` render different requirement texts for `LOG-014`. In Workflow Studio, `parse_studio_draft` only checks substring presence of stage names (marking broken transitions as `"Valid CST"`) and `with_studio_format` discards edits.

**Choice:**
- **Gate simulation:** When `resolve_open_gates(item_id)` runs, inspect the required inputs/outputs of the item's current stage and materialize any missing required artifacts with `Clean` status alongside cleaning existing artifacts, raising the score to at least `max(92, min_scorecard)`, and clearing warnings.
- **Per-item Review packets and unified requirements:** Key reading-packet documents, scores, and `read` flags by `WorkflowItemId` inside `MockupWorkspace` (each seeded item owns its own packet with matching paths, proposal/design/spec/tasks content, and independent read progress). Represent requirement clauses as structured spans (`Text(String) | TermRef(ConceptId, String, deprecated~ : Bool)`) so `Structured`, `Preview`, and `Source` all project from the exact same clause data — ensuring `LOG-014` matches across all three modes and `Preview` renders inline clickable term buttons directly in prose, as shown in [Per-item Review and Build state flow](#per-item-review-and-build-state-flow).
- **Workflow Studio drafts & honest validation:** Store per-format drafts (`mermaid_draft`, `bpmn_draft`, `yaml_draft`) so switching formats or reselecting the active format never discards edits. Parse the supported workflow subset line-by-line (verifying valid `stateDiagram-v2` transitions `A --> B` referencing known states, valid balanced BPMN `<process>` task/sequenceFlow elements, or valid YAML stage blocks), update the status badge to reflect structural validation honestly (`Valid workflow · N states · 0 errors` / `Invalid source · <reason>`), and wire Studio's diagram and stage controls to `StudioStageChosen(stage)` (disabled cleanly when no project is open). In `Plan`, wire diagram stage chips to select the first item in that stage (or render non-interactive status pills for empty stages — never a `<button>` bound to `@cmd.none`).

#### Per-item Review and Build state flow

```mermaid
flowchart LR
  Item["WorkflowItem (by WorkflowItemId)"] --> Gates["evaluate_gates / resolve_open_gates"]
  Item --> Packet["ItemPacket (docs, paths, read flags, scores)"]
  Packet --> Clauses["Structured Requirement Clauses (Text + TermRef)"]
  Clauses --> Structured["Review: Structured Mode"]
  Clauses --> Preview["Review: Preview Mode (inline TermRef links)"]
  Clauses --> Source["Review: Source Mode (matching text)"]
  Gates --> Build["Build Pipeline & Plan Board"]
```

**Alternative considered:** Leaving `q3-bmad-migration-spike` and `idempotent-refund-posting` as read-only non-reviewable cards. Rejected because users expect clicking any card in Plan or Build and switching to Review or resolving gates to behave consistently.

### UI-5. Workspace history reconciliation and empty-state guidance

When a user visits a peer worktree, switches away, and that worktree is later removed while the project's cached `WorkspaceLoad` updates to `Ready(Populated(set))`, `apply_history` currently restores the stale `WorkspaceRoute(proj, removed_ws)` and calls `open_workspace` with a vanished URN. Separately, `empty_workspace_view` hardcodes `git worktree add ../<name>-main main` (failing on repositories whose default branch is `trunk` or unborn) and omits an `Add project…` button.

**Choice:**
- Extract one pure helper `Model::reconcile_route(self, route : Route) -> (Route, Bool)` used by both `HashChanged` and `apply_history`. Whenever `route` is `WorkspaceRoute(proj, ws)` and `self.workspace_load(proj)` is `Some(Ready(Populated(set)))` without `ws`, fall back to `WorkspaceRoute(proj, set.default_id())` and replace the URL hash cleanly before recording `open_workspace`.
- Update `empty_workspace_view` to include an `Add project…` button (opening the existing Add Project dialog to attach an existing checkout) alongside `Remove project from list`, and show a branch-neutral Git hint (`git worktree add ../<name>-worktree <branch>`) without assuming `main`.

**Alternative considered:** Pruning removed workspaces from `NavHistory` on every `WorkspacesChanged`. Rejected as the sole mechanism because a worktree can also vanish while another project is open; reconciling on restore guarantees safety regardless of event order.

### UI-6. Overlay keyboard handling, focus restoration, and ARIA semantics

Currently, `Shortcut::of_key` ignores `Escape` when `typing == true` (so pressing `Escape` inside the Studio textarea fails to close Settings), while intercepting `Alt+ArrowLeft`/`Alt+ArrowRight` even when `typing == true` (breaking macOS `Option+Arrow` word navigation in text fields). Closing the gate inspector via its close button also drops focus to `document.body`, and mode toggles rely solely on CSS `.active` classes.

**Choice:**
- In `Shortcut::of_key` (`apps/web/shortcuts.mbt`):
  - Recognize `Escape` as `Some(DismissOverlay)` regardless of `typing` when no native `<dialog>` is handling it, so pressing `Escape` inside the Studio textarea closes Settings (while `Cmd+K` / Add / Stop native `<dialog>` elements continue closing via browser cancel).
  - Recognize `Alt+ArrowLeft` / `Alt+ArrowRight` (`GoBack` / `GoForward`) only when `!typing`, and call `event.prevent_default()` only when the view actually handles the shortcut (never swallowing `Option+Arrow` inside `<input>` or `<textarea>`).
- Track an explicit inspector trigger element ID (`inspector_return_focus_id`) so closing the gate inspector by button or `Escape` restores focus to the workflow card or pipeline row that opened it.
- Implement full WAI-ARIA tablist navigation (`ArrowLeft`, `ArrowRight`, `Home`, `End`) on the `Plan | Build | Review` perspective switch with `aria-controls` / `role="tabpanel"` / `aria-labelledby`, and expose `aria-pressed` on segmented toggle buttons (`Board`/`State Machine`/`BPMN 2.0`, `Structured`/`Preview`/`Source`, `Mermaid`/`BPMN 2.0`, theme buttons) and `aria-current="page"` / `aria-selected` on reading packet items, companion tabs, and Settings navigation items.

**Alternative considered:** Leaving `Option+Arrow` mapped globally. Rejected because macOS users rely on `Option+Left`/`Option+Right` for word-by-word cursor movement in every text input.

### UI-7. WCAG AA (>= 4.5:1) color tokens across all three schemes

Computed ratios on the current CSS tokens show light-theme success (`#18864b`) and warning (`#b87400`) badges at ~3.0–3.8:1 against their tinted surfaces, and white `#ffffff` text on dark primary buttons in `Moonrockz` (`#f25ca2`) and `Warm Editorial` (`#d97757`) at ~3.1:1.

**Choice:**
- Separate decorative accent tokens (`--mc-good`, `--mc-wait`, `--mc-brand`) from accessible foreground text tokens (`--mc-good-fg`, `--mc-wait-fg`, `--mc-brand-fg`) across `Moonrockz`, `Minimal`, and `Warm Editorial` for both `Light` and `Dark` modes:
  - Light badge text uses deep high-contrast inks (for example `#0f6b3a` on soft emerald tint and `#854d0e` on soft amber tint, both >= 5.2:1).
  - Dark primary buttons in `Moonrockz` (`#f25ca2`) and `Warm Editorial` (`#d97757`) pair with deep ink foregrounds (`#120611` / `#1c0e07`, >= 6.0:1) while preserving the vivid brand fill.
- Add a pure unit test in `apps/web/view_wbtest.mbt` verifying WCAG relative-luminance contrast >= 4.5:1 for every configured badge and primary-button foreground/background pair across all 6 scheme × appearance combinations.

**Alternative considered:** Darkening the Moonrockz rose-magenta brand fill in dark mode. Rejected because switching primary button text to deep ink keeps the exact Moonrockz signature rose-magenta energy while exceeding 6:1 contrast.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Changing `apps/web/view.mbt` selectors or ARIA attributes can break existing Playwright assertions in `tests/launch-browser/launch.spec.cjs`. | Keep existing roles and names (`Primary sidebar`, `Find…`, `Add project…`, `Remove project from list`, `Switch to Plan/Build/Review`, `Open Settings`) intact, update only the sidebar workspace card regex, and run `mise run test:browser` across Chromium, WebKit, and Firefox. |
| `@container` queries require a container wrapper without breaking `flex: 1; min-height: 0` scrolling. | Apply `container-type: inline-size` only (not `size`), which preserves intrinsic height and flex scrolling across Chromium, WebKit, and Firefox. |
| Adding per-item packets in `apps/web/mockup.mbt` increases bundle size slightly. | Keep each seeded item's packet concise and data-driven from shared clause records; verify `pkgs/server/ui/bundle.mbt` remains compact via `mise run web:bundle`. |
| Changing `Model` fields (`collapsed_projects`) alters `apps/web/pkg.generated.mbti`. | Regenerate `apps/web/pkg.generated.mbti` with `moon info apps/web --target js` and cover all new state transitions with unit tests. |

## Migration Plan

1. Implement all changes in `apps/web/` and update unit tests (`model_wbtest.mbt`, `mockup_wbtest.mbt`, `view_wbtest.mbt`, `palette_wbtest.mbt`, `shell_types_wbtest.mbt`).
2. Run `mise run format`, `moon info apps/web --target js`, and `mise run web:bundle` to update `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`.
3. Expand `tests/launch-browser/launch.spec.cjs` and run `mise run lint`, `mise run validate`, `mise run test`, and `mise run test:browser`.
4. Rebuild and inspect the macOS `desk-trial` desktop app. Rollback is a single revert of `apps/web/`, `pkgs/server/ui/bundle.mbt`, and `tests/launch-browser/launch.spec.cjs` because no persistent disk or wire format changes.
