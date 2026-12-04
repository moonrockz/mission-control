# Tasks

## 1. Pure shell domain types, navigation history, and theme storage

- [x] 1.1 Add immutable domain types in `apps/web` for `Perspective` (`Plan`, `Build`, `Review`), `PlanView` (`Board`, `StateMachine`, `Bpmn`), `ReadMode` (`Structured`, `Preview`, `Source`), `ColorScheme` (`Moonrockz`, `Minimal`, `WarmEditorial`), `Appearance` (`System`, `Light`, `Dark`), `SettingsTab`, and `NavHistory` with private fields and storage parsers; verify unit tests in `apps/web/` cover round-trips, unknown-value fallbacks, history bounds, and deleted-project pruning via `moon test --target js -p moonrockz/mission-control-web`.
- [x] 1.2 Extend `Action`, `ActionId`, `actions()`, `Shortcut`, and `step()` in `apps/web` with perspective switches (`1`/`2`/`3` and palette entries), `Navigate Back` / `Navigate Forward` (`Alt+Left` / `Alt+Right`), `Open Settings`, and theme selection while keeping all existing project, sidebar, and stop actions intact; verify `apps/web/actions_wbtest.mbt`, `apps/web/model_wbtest.mbt`, and `apps/web/palette_wbtest.mbt` pass via `moon test --target js -p moonrockz/mission-control-web`.

## 2. Isolated mockup workspace fixture provider (`apps/web/mockup.mbt`)

- [x] 2.1 Create `apps/web/mockup.mbt` with pure immutable types and deterministic seed state per open `@app.ProjectId` covering SDLC stages, workflow items, artifact checks, transition gate evaluation, canned workflow presets (`OpenSpec SDLC v1`, `Regulated / PCI BPMN 2.0`, `Lightweight RFC -> Ship`, `Custom Project Diagram`), editorial reading packet docs, and RDF concept peek entries; verify pure unit tests cover gate resolution, stage transitions, `CC#` normalization, and Workflow Studio Security Gate toggling via `moon test --target js -p moonrockz/mission-control-web`.

## 3. Unified adaptive shell views, color scheme tokens, and mockup status chip

- [x] 3.1 Update CSS theme tokens in `apps/web/view.mbt` for `Moonrockz`, `Minimal`, and `Warm Editorial` across `System`, `Light`, and `Dark`, add the `Mockup` indicator chip to the `role="status"` bar, and wire the unified top bar (Back/Forward arrows, active project/workspace pill, `Plan | Build | Review` switcher, `Find…`, Settings gear) while preserving the collapsible `Primary sidebar`, `Add a project to start` empty state, open project heading/path, and `Remove project from list`; verify `apps/web/view_wbtest.mbt` passes via `moon test --target js -p moonrockz/mission-control-web`.
- [x] 3.2 Implement `Plan` (Zen 5-stage board, State Machine & BPMN SVG previews, floating gate inspector sheet), `Build` (Linear grouped pipeline list + slide-over gate inspector), and `Review` (Narrative reading packet outline, 68ch reader with `Structured | Preview | Source` + inline dictionary terms, Reading Companion with Concept Peek & Scorecard sign-off) inside `apps/web/view_shell.mbt`; verify rendering and state-handoff unit tests pass via `moon test --target js -p moonrockz/mission-control-web`.

## 4. Full-page Settings and Workflow Creation Studio overlay

- [x] 4.1 Implement the full-page Settings overlay (`apps/web/view_settings.mbt`) with `Back to Workspace` (`Esc`), left Project/Application rail, canned workflow preset selector, Verify Gate scorecard floor control, interactive `Workflow Studio` (live Mermaid/BPMN SVG preview, clickable state contract editor, Security Gate toggle, bidirectional Mermaid/BPMN/YAML source view), and Appearance & Color Scheme controls persisted to browser storage; verify unit tests for settings state transitions and storage hooks pass via `moon test --target js -p moonrockz/mission-control-web`.

## 5. Bundle regeneration, browser acceptance tests, and repository validation

- [x] 5.1 Regenerate `pkgs/server/ui/bundle.mbt` with `mise run web:bundle`, refresh `apps/web/pkg.generated.mbti` with `moon info`, and update `apps/web/README.md` to document the adaptive shell perspectives and isolated mockup provider; verify `mise run lint` and `mise run validate` pass with zero warnings.
- [x] 5.2 Extend `tests/launch-browser/launch.spec.cjs` to cover the `Mockup` status bar chip, `Plan`/`Build`/`Review` perspective switching and live state handoff on a real added project, Back/Forward navigation, color scheme persistence, and the full-page Settings / Workflow Studio overlay while keeping all existing browser scenarios green; verify `mise run test:browser` and `mise run check` pass.

## Workflow follow-up

- Review the implementation against `.agents/skills/code-review/SKILL.md`.
- Archive `workspace-ui-shell` with `openspec-archive-change` after review and tests pass.
