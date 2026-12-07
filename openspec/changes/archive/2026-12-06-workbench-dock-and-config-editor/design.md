# Design

## Context

See [proposal.md](proposal.md) for motivation and scope. Mission Control's web UI is a pure 7-layer MoonBit/Rabbita architecture (`apps/web/`) served as one embedded JS bundle by `pkgs/server/`, sharing wire contracts in `pkgs/contracts/app/` and configuration resolution through `moon-lander-config` in `pkgs/server/core/`.

Currently:
- `apps/web/chrome/secondary_sidebar.mbt` fuses the perspective panel (`SidePanel`) and the shell `Project` panel into one container (`mc-secondary-sidebar`).
- `apps/web/ui/components.mbt` renders companion panels separately with a collapsed vertical text rail (`.mc-pane-rail.right`).
- The newly added CodeMirror `Config Editor` lives inside `SettingsTab::ConfigEditor` inside the full-page Settings overlay rather than on the `Main Canvas`.
- `apps/web/state/actions.mbt` and `apps/web/state/palette.mbt` search flat action titles without category prefixes (`Preferences:`, `View:`, etc.) or quick-open mode prefixes (`>`, `@`, `#`).

## Goals / Non-Goals

**Goals:**
- Separate workbench chrome into four independent dock slots (`Primary Sidebar`, `Navigation Pane`, `Inspector`, `Secondary Sidebar`) around `Main Canvas`.
- Unify every dockable panel behind one icon-first `DockPanel` record (`id`, `icon`, `label`, `title`, `count`, `content`) with automatic multi-panel tabs only when two or more panels share a slot.
- Persist per-panel slot assignments under `[ui.panels]` using `moon-lander-config` conventions while staying backwards-compatible with `[ui] nav_panel`.
- Promote the CodeMirror multi-scope `Config Editor` to a first-class `Main Canvas` surface reachable from the Command Palette and Settings.
- Upgrade the Command Palette with VS Code-style category prefixes (`Preferences:`, `View:`, `Navigation:`, `Workspace:`, `Diagnostics:`, `App:`) and input mode prefixes (`>`, `@`, `#`, `<category>:`).

**Non-Goals:**
- Drag-and-drop reparenting of dock panels across slots in the DOM.
- Split multi-editor tab groups on `Main Canvas`.
- New external editor or config libraries.

## Decisions

### Workbench Shell & Dock Architecture

```mermaid
flowchart LR
  P["1. Primary Sidebar\n(Projects & Worktrees)"] --- N["2. Navigation Pane\n(default: Specs / Packet / Docs / Dict)"]
  N --- C["Main Canvas\n(Perspective View OR Config Editor)"]
  C --- I["3. Inspector\n(default: Metadata / Links / Audit)"]
  I --- S["4. Secondary Sidebar\n(default: Project Details & Gates)"]
```

### UI-1. Four Independent Dock Slots and Uniform `DockPanel` Model

Define a closed enum `DockSlot` (`Navigation`, `Inspector`, `Secondary`) for the three workbench dock slots beside `Primary Sidebar` (which remains fixed on the outer left for global project/worktree navigation), and a closed `DockPanelRole` (`NavigationRole`, `InspectorRole`, `ProjectRole`).

Each perspective returns `PerspectiveView { navigation : DockPanel?, canvas : @html.Html, inspector : DockPanel? }`, where:
- `DockPanel` carries `{ id : String, icon : @assets.Icon, label : String, title : String, count : String, content : Array[@html.Html] }`.
- Short labels stay 1-2 words (`Specs`, `Packet`, `Docs`, `Dictionary`, `Metadata`, `Links`, `Audit`, `Review`, `Project`); full descriptive names live in `title` (`title` attribute and `aria-label`).
- `apps/web/chrome/shell.mbt` collects the available panels (`navigation`, `inspector`, `project`), assigns each to its configured `DockSlot` from `model.panel_docks`, and renders each slot independently:
  - 0 assigned panels -> renders `@html.nothing` (`0px`).
  - 1 assigned panel -> uniform `.mc-dock-head` showing `[Icon] label [count]` and quiet collapse button.
  - 2+ assigned panels -> compact icon-first tab bar in `.mc-dock-head` + quiet collapse button, tracking active panel ID per slot.
- Each slot has independent visibility (`NavigationShown/Hidden`, `InspectorShown/Hidden`, `SecondaryShown/Hidden`) toggled from 4 quiet icon-only controls in the top shell bar (left pair: Primary + Navigation Pane; right pair: Inspector + Secondary Sidebar) and independent drag splitters (`mc-nav-splitter`, `mc-inspector-splitter`, `mc-secondary-splitter`).

*Alternatives considered:* Keeping `Project` fused with `Navigation` in one sidebar and moving that box left/right. Rejected because users expect `Packet`/`Specs` on the inner left, `Metadata`/`Links`/`Audit` on the inner right, and `Project` independently on the outer right.

### CFG-1. `[ui.panels]` Configuration Schema with `moon-lander-config` Precedence

Persist per-panel docking in `[ui.panels]` inside `mission-control.toml` / `mission-control.local.toml`:

```toml
[ui.panels]
navigation = "navigation"  # "navigation" | "inspector" | "secondary"
inspector  = "inspector"   # "navigation" | "inspector" | "secondary"
project    = "secondary"   # "navigation" | "inspector" | "secondary"
```

- `pkgs/contracts/app/ui_config.mbt` defines `DockSlot` (`Navigation`, `Inspector`, `Secondary`) and `PanelDockConfig { navigation : DockSlot, inspector : DockSlot, project : DockSlot }` with defaults `{ navigation: Navigation, inspector: Inspector, project: Secondary }`.
- `pkgs/server/core/ui_config.mbt` resolves `[ui.panels]` through `moon-lander-config` in exact precedence order: `Default < Global < User < Project < Local Override < Environment` (`MISSION_CONTROL__UI__PANELS__NAVIGATION`, etc.).
- For backwards compatibility with existing `[ui] nav_panel`, if `[ui.panels]` is absent in a layer and `[ui] nav_panel` is present, map `"left-nav"` -> `navigation = Navigation`, `"right-nav"` -> `navigation = Inspector`, `"right-secondary"` -> `navigation = Secondary`.
- `upsert_ui_panels_toml` updates `[ui.panels]` in place while preserving all other TOML tables and comments.

### UI-2. Config Editor as a First-Class `Main Canvas` Surface

Promote the multi-scope CodeMirror `Config Editor` out of `SettingsTab` onto a typed `MainCanvasSurface` enum in `apps/web/state/`:

```moonbit
pub(all) enum MainCanvasSurface {
  PerspectiveSurface
  ConfigEditorSurface(@app.ConfigFileScope)
}
```

```mermaid
sequenceDiagram
  actor User
  participant Palette as Command Palette
  participant Model as @state.Model
  participant Canvas as Main Canvas
  participant Server as App RPC
  User->>Palette: > Preferences: Open User Config (TOML)
  Palette->>Model: ActionChosen(OpenConfigEditor(User))
  Model->>Canvas: MainCanvasSurface = ConfigEditorSurface(User)
  Model->>Server: list_config_files(workspace)
  Server-->>Model: WorkspaceConfigFiles (4 scopes + effective_ui)
  Canvas-->>User: CodeMirror TOML/YAML editor inside 4-slot shell
  User->>Canvas: Edit + Ctrl/Cmd+S
  Canvas->>Server: save_config_file(scope, content)
  Server-->>Model: Validated & saved snapshot + refreshed [ui.panels]
  Model-->>Canvas: Immediate dock layout & status update
```

- Opening any config scope (`Project`, `LocalOverride`, `User`, `Global`) from the Command Palette or from a quiet link in Settings closes Settings (if open) and renders the CodeMirror Config Editor directly on `Main Canvas` while keeping `Primary Sidebar`, `Navigation Pane`, `Inspector`, and `Secondary Sidebar` functional around it.
- Switching perspective tabs (`Plan`, `Build`, `Review`, `Knowledge`) or clicking the quiet close control returns `Main Canvas` to `PerspectiveSurface`, preserving unsaved per-scope drafts in `config_editor_drafts`.
- Settings retains the visual **Workbench Layout** card (choosing default slots for `Navigation`, `Inspector`, and `Project` + Save Scope) and links directly to `"Open in Config Editor"` on `Main Canvas` instead of embedding CodeMirror inside the Settings overlay.

### PAL-1. VS Code-Style Command Palette with Category and Mode Prefixes

Refactor the Command Palette query parser (`apps/web/state/palette.mbt`) around a pure typed `PaletteQuery`:

```moonbit
pub(all) enum PaletteMode {
  Unified              // no prefix: projects, workspaces, commands, config editors
  CommandsOnly         // leading ">"
  CategoryFilter(ActionCategory) // leading "Preferences:", "View:", etc.
  SymbolsMode          // leading "@" (live Data Dictionary concepts)
  DocumentsMode        // leading "#" (live OpenSpec specs, changes, KB docs)
}
```

- Every command `Action` carries an `ActionCategory` (`Preferences`, `View`, `Navigation`, `Workspace`, `Diagnostics`, `App`) rendered as a styled muted prefix (`Preferences: Open User Config (TOML)`, `View: Toggle Inspector`, `Navigation: Switch to Review`, etc.).
- Existing plain-word searches (`"settings"`, `"review"`, `"project add"`, `"stop"`) continue to work in `Unified` mode so all existing keyboard workflows and tests stay compatible.
- `SymbolsMode` (`@`) projects live dictionary concepts into selectable palette jump entries (`OpenConceptInDictionary`), and `DocumentsMode` (`#`) projects live OpenSpec specs and KB documents into selectable jump entries so users can navigate directly from the keyboard.
- Subtle clickable prefix hint chips (`> Commands`, `@ Symbols`, `# Docs`, `Preferences:`) sit in the palette footer so prefix discovery is effortless without cluttering the input.

### KB-1. Live Knowledge Base Projection, Review Landing, and Plan Intents Catalog

- **Live Knowledge Base (`pkgs/contracts/app/knowledge.mbt`, `pkgs/server/core/knowledge.mbt`, `apps/web/knowledge/kb_live.mbt`):** Walk each available discovered knowledge bundle (in-tree or mounted) via pure `Inquiry` steps with canonical symlink containment, bounded depth (`16`), file count (`512`), and byte size (`2 MiB`), parse OKF frontmatter and Markdown/wiki links into outbound links and inbound backlinks, and serve `WorkspaceKnowledge` over `list_workspace_knowledge`. The UI opens on a `KbLanding` catalog (bundle/kind filters + search) and transitions to `KbReader` with `Docs` in the navigation slot, `Links` in the inspector slot, and a quiet `All bundles & entries` back link.
- **Review Landing (`apps/web/review/landing.mbt`):** Default `Review` entry surface for live workspaces showing active change packets, a resume control, specification domain filters, and search, collapsing empty navigation/inspector slots until a user enters the reader and providing a quiet `All reviews` back link.
- **Plan Intents Catalog (`apps/web/plan/view.mbt`, `PlanView::Intents`):** Add an adapter-agnostic `Intents` sub-view in `Plan` (`Board | Intents | Specifications | State Machine | BPMN 2.0`) reusing the `Cards`, `Grid`, and `Panels (1|2|3)` catalog patterns with live filtering, gate inspection, and direct Review packet jump, linked directly from the Board summary bar's active-changes count (`PlanViewChosen(Intents)`).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Four open sidebars could squeeze the main canvas on medium-width windows (900-1200 px) | Default `Secondary Sidebar` (`Project`) to collapsed until toggled, collapse empty slots to `0px`, enforce minimum canvas width, and stack slots cleanly under `@container (max-width: 52rem)` |
| Existing browser and whitebox tests expect `"Hide secondary sidebar"` / `"Show secondary sidebar"` and current palette query behavior | Keep `secondary-sidebar-control` ID and accessible labels for `Secondary Sidebar`, keep unified mode as the default empty-prefix palette search, and update affected chrome/palette tests in the same change |
| Typing rapidly in CodeMirror while Rabbita runs `after_render` can overwrite editor state | Use monotonic `config_editor_version` incremented only on programmatic changes (`load`, `save`, `scope switch`, `revert`, `template insert`), never on user keystrokes |
| Global system config path (`/etc/mission-control/mission-control.toml`) may not be writable by non-root users | Return a clear server `Refusal` naming the target path and OS permission reason without losing the user's editor buffer |

## Migration Plan

1. Add `DockSlot` and `PanelDockConfig` contracts alongside legacy `NavPanelPlacement` fallback in `pkgs/contracts/app` and `pkgs/server/core`.
2. Refactor `apps/web` to the 4-slot `DockPanel` shell, promote `Config Editor` to `MainCanvasSurface`, and upgrade the Command Palette with category and mode prefixes.
3. Rebuild embedded web assets (`mise run web:assets`), UI bundle (`mise run web:bundle`), and native CLI, and verify with unit, law, and Playwright checks.
