# Tasks

## 1. Minimal Card Tree sidebar, typed glyphs, and project disclosure (`UI-1`, `UI-2`)

- [x] 1.1 Replace raw SVG path strings, raw `Int32` sizes, and `backend.to_string() == "folder"` in `apps/web/view.mbt` with closed `Glyph` and `GlyphSize` enums and `@app.BackendId::folder()`, style sidebar project and workspace cards through `--rui-sidebar-item-*` variables, hide redundant Line 2 folder names when equal to the primary branch label, and verify with `mise exec -- moon test apps/web --target js`.
- [x] 1.2 Add `Msg::ProjectTreeToggled(@app.ProjectId)` in `apps/web/model.mbt`, keep the mobile project sheet open on disclosure, prune removed project IDs from `collapsed_projects` in `ProjectsListed`, add unit tests in `apps/web/model_wbtest.mbt` and `apps/web/view_wbtest.mbt` covering expanded/collapsed desktop and mobile disclosure plus remove/re-add pruning, and verify with `mise exec -- moon test apps/web --target js`.

## 2. Top bar, Plan board, and responsive shell layouts (`UI-3`)

- [x] 2.1 Fix `.mc-shell-bar` and the workspace switcher in `apps/web/view.mbt` and `apps/web/view_shell.mbt` so long project and branch names never overlap perspective tabs or clip the rollup grade badge across 320–1440 px, keep full-height `.mc-zen-board` lanes, stack Build `.mc-pipe-row` cleanly on narrow screens, anchor `.mc-float-sheet` below `.mc-project-strip`, switch Review to `@container (max-width: 60rem)` with reachable mobile Concept Peek, wrap Workflow Studio grids and segmented controls cleanly at 320 px, and verify with `mise exec -- moon test apps/web --target js`.

## 3. Preview workflow fidelity across Build, Review, and Workflow Studio (`UI-4`)

- [x] 3.1 Update `MockupWorkspace::resolve_open_gates` in `apps/web/mockup.mbt` to create and clean missing required stage artifacts so advancing an exploration item from `Explore` to `Propose` and simulating gate resolution allows advancement to `Implement`, add a unit test in `apps/web/mockup_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.
- [ ] 3.2 Key Review reading packets, paths, scores, and read progress by `WorkflowItemId` in `apps/web/mockup.mbt`, model requirement clauses with shared `Text` and `TermRef` spans so `Structured`, `Preview`, and `Source` agree on every requirement (including `LOG-014`) and `Preview` renders inline clickable dictionary terms, add unit tests in `apps/web/mockup_wbtest.mbt` and `apps/web/model_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.
- [ ] 3.3 Preserve per-format drafts across `Mermaid`, `BPMN 2.0`, and `YAML` in Workflow Studio, validate supported transitions and structure accurately with honest status labels, wire Plan diagram chips to real stage/item actions (making empty stages non-interactive) and Studio diagram/stage chips to `StudioStageChosen` (disabled when no project is open), add unit tests in `apps/web/mockup_wbtest.mbt` and `apps/web/view_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 4. Workspace history reconciliation, empty state, keyboard, contrast, and ARIA (`UI-5`, `UI-6`, `UI-7`)

- [ ] 4.1 Reconcile workspace routes in `Model::apply_history` against cached workspaces via a shared `reconcile_route` helper so Back/Forward falls back to the default workspace instead of restoring removed URNs, add an `Add project…` button and branch-neutral Git hint to `empty_workspace_view`, add unit tests in `apps/web/model_wbtest.mbt` and `apps/web/view_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.
- [ ] 4.2 Update `apps/web/shortcuts.mbt` and `apps/web/model.mbt` so `Escape` closes Settings even from text fields, `Alt+ArrowLeft`/`Alt+ArrowRight` are not intercepted while typing, closing the gate inspector restores focus to its trigger, and the perspective tablist plus shell mode toggles expose full ARIA selection and arrow-key navigation; add unit tests in `apps/web/model_wbtest.mbt` and `apps/web/view_wbtest.mbt` and verify with `mise exec -- moon test apps/web --target js`.
- [ ] 4.3 Separate decorative accent tokens from accessible foreground tokens in `apps/web/view.mbt` so status badges, grade badges, and primary buttons reach at least 4.5:1 WCAG AA contrast across `Moonrockz`, `Minimal`, and `Warm Editorial` in both `Light` and `Dark` appearances, add a pure WCAG luminance-ratio unit test in `apps/web/view_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 5. Integration, UI bundle, browser suite, and macOS desktop verification

- [ ] 5.1 Run `mise run format`, `mise exec -- moon info apps/web --target js`, and `mise run web:bundle` to update `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`, and verify `mise run lint` and `mise run validate` pass.
- [ ] 5.2 Expand `tests/launch-browser/launch.spec.cjs` to cover Minimal Card Tree sidebar cards, desktop and mobile-sheet project collapse/expand, non-overlapping top-bar switcher and visible grade badge, per-item Review packet isolation, and Escape from Workflow Studio, and verify `mise run test` and `mise run test:browser` pass.
- [ ] 5.3 Rebuild and inspect the macOS `desk-trial` desktop app (`MISSION_CONTROL_HOME=/tmp/mc-pr63-trial`), verify sidebar card styling, disclosure, grade badges, and full-height board lanes, and stop/clean up `desk-trial` before opening the PR.

## Workflow follow-up

- Run the repository `code-review` checklist on the final diff before opening the pull request.
- Sync specs and archive `workspace-shell-polish` once implementation and review are complete.
