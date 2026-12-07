# Tasks

## 1. Panel Dock & Config File Contracts

- [x] 1.1 Add `DockSlot` (`navigation`, `inspector`, `secondary`), `PanelDockConfig`, and `[ui.panels]` wire DTOs alongside `ConfigFileScope` / `WorkspaceConfigFiles` in `pkgs/contracts/app/` and verify JSON round-trips in `pkgs/contracts/app/app_test.mbt` (`moon test -p moonrockz/mission-control-contracts/app --deny-warn --target native`).
- [x] 1.2 Implement pure `[ui.panels]` resolution (with `[ui] nav_panel` fallback) and `upsert_ui_panels_toml` in `pkgs/server/core/ui_config.mbt`, plus multi-scope config file resolution/validation in `pkgs/server/core/config_files.mbt`; verify full `moon-lander-config` precedence and cross-platform paths in `pkgs/server/core/ui_config_test.mbt` and `pkgs/server/core/config_files_test.mbt`.
- [x] 1.3 Wire `get_ui_config`, `save_ui_config`, `list_config_files`, and `save_config_file` in `pkgs/server/operations.mbt` with atomic writes and workspace symlink containment; verify end-to-end persistence in `pkgs/server/operations_wbtest.mbt` (`moon test -p moonrockz/mission-control-server --deny-warn --target native`).

## 2. Four-Slot Icon-First Workbench Shell

- [x] 2.1 Replace `SidePanel` and raw companion views with uniform `DockPanel { id, icon, label, title, count, content }` on `PerspectiveView { navigation, canvas, inspector }` in `apps/web/ui/components.mbt`, and update Review and Knowledge perspectives (`apps/web/review/`, `apps/web/knowledge/`) to supply concise icon-first panel descriptors (`Specs`, `Packet`, `Docs`, `Dictionary`, `Metadata`, `Links`, `Audit`, `Review`) with zero floating canvas buttons or rotated vertical text rails; verify with `moon test -p moonrockz/mission-control-web/review -p moonrockz/mission-control-web/knowledge --deny-warn --target js`.
- [x] 2.2 Implement the four independent dock slots (`Primary Sidebar`, `Navigation Pane`, `Inspector`, `Secondary Sidebar`) in `apps/web/chrome/shell.mbt`, `apps/web/chrome/secondary_sidebar.mbt`, and `apps/web/state/sidebar.mbt` with independent visibility, per-slot resize splitters, automatic multi-panel icon tabs when multiple panels share one slot, four quiet top-bar icon toggles, and quiet borderless back-navigation controls (`nav_back_link`); verify all slot combinations and tab behavior in `apps/web/chrome/chrome_wbtest.mbt` and `apps/web/state/sidebar_wbtest.mbt`.
- [x] 2.3 Add panel-docking configuration controls (`Navigation`, `Inspector`, `Project` slot selectors + save scope) in Settings -> Appearance & Layout with quiet links to open the Config Editor on the main canvas; verify with `moon test -p moonrockz/mission-control-web/settings --deny-warn --target js`.

## 3. Main-Canvas Multi-Scope Config Editor

- [x] 3.1 Move the CodeMirror multi-scope `Config Editor` out of `SettingsTab` onto `MainCanvasSurface::ConfigEditorSurface(ConfigFileScope)` in `apps/web/state/model.mbt`, `apps/web/chrome/shell.mbt`, and `apps/web/browser/code_editor.mbt` (keeping surrounding dock slots live, preserving per-scope drafts, and applying saved `[ui.panels]` immediately); verify state transitions and versioned CodeMirror sync in `apps/web/state/model_wbtest.mbt`.
- [x] 3.2 Add property laws for 4-slot dock layout invariants and command palette prefix parsing under `tests/web-laws/` and verify with `moon test -p moonrockz/mission-control-web-laws --deny-warn --target js`.

## 4. VS Code-Style Command Palette with Category and Mode Prefixes

- [x] 4.1 Add `ActionCategory` (`Preferences`, `View`, `Navigation`, `Workspace`, `Diagnostics`, `App`), `PaletteMode` (`Unified`, `CommandsOnly` `>`, `CategoryFilter` `<Category>:`, `SymbolsMode` `@`, `DocumentsMode` `#`), direct commands for all four config scope editors (`Preferences: Open Project/Local Override/User/Global Config (TOML)`) and dock toggles (`View: Toggle Navigation Pane / Inspector / Secondary Sidebar`) in `apps/web/state/actions.mbt` and `apps/web/state/palette.mbt`; verify filtering, prefix parsing, and selection in `apps/web/state/palette_wbtest.mbt`.
- [x] 4.2 Render styled category prefixes, live symbol (`@`) and document (`#`) results, and subtle clickable prefix hint chips in `apps/web/chrome/chrome.mbt` and `apps/web/theme/styles/page.css`; verify in `apps/web/chrome/chrome_wbtest.mbt`.

## 5. Bundle, Live Integration, and Validation

- [x] 5.1 Run `mise run format`, `mise run web:assets`, `mise run web:bundle`, and `moon build apps/cli --target native`, and verify `mise run validate:openspec`, `mise run validate:web-assets`, and all native/JS test suites pass with `--deny-warn`.
- [x] 5.2 Verify end-to-end in headless Playwright against the running server: 4-slot default layout (`Primary`, `Navigation Pane`, `Inspector`, `Secondary Sidebar`), shared-slot icon tabs, top-bar dock toggles, Command Palette prefixes (`>`, `@`, `#`, `Preferences:`), opening each config scope directly on the Main Canvas, syntax error refusal, and reload persistence via `moon-lander-config`.

## 6. Live Knowledge Base, Review Landing, and Plan Intents Catalog

- [x] 6.1 Add `WorkspaceKnowledge` contracts (`pkgs/contracts/app/knowledge.mbt`), pure symlink-confined knowledge bundle projection (`pkgs/server/core/knowledge.mbt`, `knowledge_test.mbt`), and `list_workspace_knowledge` RPC (`pkgs/server/operations.mbt`), and render live `KbLanding` and `KbReader` (`Docs` + `Links` dock panels) in `apps/web/knowledge/kb_live.mbt`.
- [x] 6.2 Add the dedicated live `Review` landing page (`apps/web/review/landing.mbt`, `review_test.mbt`) with active change packets, resume control, domain filters, and quiet `All reviews` back-navigation.
- [x] 6.3 Add `PlanView::Intents` (`apps/web/state/shell_types.mbt`, `model.mbt`, `apps/web/plan/view.mbt`, `plan_test.mbt`, `tests/web-laws/laws_wbtest.mbt`) with clickable Board summary links (`N active change(s)` -> `Intents`, `N main spec(s)` -> `Specifications`), `Cards`/`Grid`/`Panels (1|2|3)` layouts, filtering, gate inspection, and Review packet jump; verify live in Playwright.

## Workflow follow-up

- Run code review against `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md` before committing or opening a pull request.
- Archive the change with `openspec-archive-change` once implementation and all verification gates pass.
