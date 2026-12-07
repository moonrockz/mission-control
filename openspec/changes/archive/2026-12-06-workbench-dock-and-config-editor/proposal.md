# Proposal

## Why

The workspace shell currently combines perspective navigation (`Specs`, `Packet`, `Documents`, `Dictionary`) and the shell `Project` panel into one sidebar, renders companion panels with inconsistent chrome and floating canvas buttons, and nests the configuration editor inside the full-page Settings overlay instead of opening it on the main canvas. Moving to a 4-slot dockable workbench (`Primary Sidebar`, `Navigation Pane`, `Inspector`, `Secondary Sidebar`), icon-first panel chrome, a main-canvas multi-scope configuration editor, and a VS Code-style command palette with category and mode prefixes gives users predictable layout control and direct keyboard access to every panel and configuration scope.

## What Changes

- Split the workbench shell around the center `Main Canvas` into four independent dock slots: `Primary Sidebar` (outer left), `Navigation Pane` (inner left), `Inspector` (inner right), and `Secondary Sidebar` (outer right).
- Assign each dockable panel a default home slot (`Packet` / `Specs` / `Docs` / `Dictionary` to `Navigation Pane`; companion panels `Metadata` / `Links` / `Audit` / `Review` to `Inspector`; shell `Project` panel to `Secondary Sidebar`) and make panel-to-slot docking configurable under `[ui.panels]` via `moon-lander-config` across `Local Override`, `Project`, `User`, and `Global` scopes.
- Require every dockable panel to declare an icon, a short label (1-2 words), and a full accessible title. Render uniform panel headers, automatic icon tabs only when multiple panels share one slot, independent resize splitters, quiet top-bar dock toggle icons, and quiet borderless back-navigation controls. Remove floating canvas companion buttons and rotated vertical companion text rails.
- Move the multi-scope TOML/YAML `Config Editor` out of the Settings overlay so it opens directly on the `Main Canvas` inside the workbench shell, preserving the surrounding dock slots, syntax validation via `moon-lander-config`, and live refresh of layout and workspace sources on save.
- Upgrade the Command Palette to support VS Code-style category prefixes (`Preferences:`, `View:`, `Navigation:`, `Workspace:`, `Diagnostics:`, `App:`) and input mode/filter prefixes (`>` commands, `@` workspace symbols and concepts, `#` specifications and documents, plus category prefixes), with direct commands to open each configuration scope editor (`Project`, `Local Override`, `User`, `Global`) on the `Main Canvas` and to toggle each dock slot.
- Add a live Workspace Knowledge Base projection (`list_workspace_knowledge` RPC, symlink-confined OKF/Markdown projection with trust tiers and bidirectional link graphs, landing browser, and reader with `Docs` and `Links` dock panels), a dedicated Review landing page (`All reviews` back navigation, active change picker, and domain filters), and an adapter-agnostic `Intents` catalog view in `Plan` (`Board | Intents | Specifications | State Machine | BPMN 2.0`) linked directly from the Board summary bar's active-changes count.

### Out of Scope

- Drag-and-drop reparenting of panels between slots directly in the browser (slot assignment is changed through Settings or `[ui.panels]` in TOML/YAML).
- Arbitrary multi-tab split editor groups on the `Main Canvas` (the `Main Canvas` displays either the active perspective view or the active `Config Editor` scope).
- Changing non-UI `moon-lander-config` discovery rules, trust tiers, or CLI commands.

## Capabilities

### New Capabilities

- `app/config-editor`: Main-canvas multi-scope TOML/YAML configuration editor backed by `moon-lander-config` resolution, syntax validation, and safe persistence across `Local Override`, `Project`, `User`, and `Global` scopes.
- `app/knowledge-base`: Live workspace Knowledge Base projection and RPC (`list_workspace_knowledge`) with OKF document classification, trust tiers, bidirectional link graphs, symlink containment, landing browser, and document reader.

### Modified Capabilities

- `app/workspace-shell`: Replace the single fused secondary sidebar and floating companion controls with the 4-slot dockable workbench (`Primary Sidebar`, `Navigation Pane`, `Inspector`, `Secondary Sidebar`), icon-first panel headers and tabs, `[ui.panels]` configuration persistence, quiet navigation controls, top-bar dock toggles, a dedicated Review landing page, and an adapter-agnostic Plan `Intents` catalog linked from the Board summary bar.
- `app/command-palette`: Add VS Code-style category prefixes, input mode and category filter prefixes (`>`, `@`, `#`, and `<Category>:`), direct commands to open each configuration scope editor on the `Main Canvas`, and dock-slot toggle commands.

## Tracking

Work is tracked in this OpenSpec change and its `tasks.md` checklist.

## Impact

- Published modules affected:
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/app`): panel dock slot types (`DockSlot`, `DockPanelId`, `PanelDockConfig`), `WorkspaceUiConfig` / `SaveUiConfigRequest`, `list_config_files` / `save_config_file` commands, and `WorkspaceKnowledge` / `list_workspace_knowledge` contracts.
  - `moonrockz/mission-control-server` (`pkgs/server/core`, `pkgs/server`): `[ui.panels]` `moon-lander-config` resolution and TOML updater, multi-scope config file reader/validator/writer, live Knowledge Base projection, and embedded `pkgs/server/ui/bundle.mbt`.
  - `moonrockz/mission-control-web` (`apps/web`): 4-slot workbench shell, `DockPanel` component model, main-canvas CodeMirror `Config Editor`, VS Code-style command palette with prefixes, live Knowledge Base landing/reader, Review landing page, Plan `Intents` catalog view, and Settings layout/config integration.
  - `moonrockz/mission-control-cli` (`apps/cli`): bundles the updated server and web UI without changing CLI subcommands.
- No new external dependencies are required (`moon-lander-config` and `bobzhang/codemirror` are already in the workspace).
