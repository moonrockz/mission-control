# Design

## Context

See [proposal.md](proposal.md) for why this change exists and which published modules it affects.

Today, `apps/web` (`moonrockz/mission-control-web`) is a JavaScript-only Rabbita application served from `pkgs/server/ui/bundle.mbt`. Its pure state machine (`step` in `apps/web/model.mbt`) manages live server connectivity, the `Project` list (`AddProject`, `RemoveProject`, `OpenProject`), `PrimarySidebar`, `Dialog` (`AddDialog`, `ConfirmStop`, `Palette`), and hash routing (`#/projects/<id>`). All current browser tests in `tests/launch-browser/launch.spec.cjs` run against the real `mission-control` command and verify those controls directly by ARIA role and label.

Backend capabilities for peer workspaces, canonical intent, OKF knowledge bases, RDF data dictionaries, `DocumentScorer` rules, and `moonrockz/diagrams.mbt` workflow execution do not exist yet in `pkgs/server`. This design adds the unified adaptive shell to `apps/web` over the live `Project` list. It isolates preview mockup state so later changes can replace it with live server contracts.

## Goals / Non-Goals

**Goals:**
- Deliver the unified adaptive shell (`Plan`, `Build`, and `Review` perspectives, Back/Forward history, selectable color schemes and appearance, full-page Settings with Workflow Studio preview, and the `Mockup` status bar chip) inside `apps/web`.
- Preserve every existing live `Project` workflow (`Add project…`, `Remove project from list`, `Primary sidebar` with `Ctrl+B`/`Cmd+B`, `Find…` command palette with `Ctrl+K`/`Cmd+K`, `#/projects/<id>` hash routing, `Stop Mission Control`, and reconnect recovery).
- Keep all domain UI state immutable, strongly typed, and pure in `apps/web` with zero primitive obsession (enums for `Perspective`, `ColorScheme`, `Appearance`, `PlanView`, `ReadMode`, `WorkflowPreset`, `StageId`, and `SettingsTab`; an immutable `NavHistory` type with private fields).
- Isolate mockup fixtures and preview workflow transitions behind one replaceable boundary module (`apps/web/mockup.mbt`).

**Non-Goals:**
- Persisting project workflow settings, scorecards, or edits to disk or adding new RPC commands to `pkgs/contracts` or `pkgs/server`.
- Pulling `moonrockz/diagrams.mbt` into `apps/web` in this change (the mockup diagram previews render static/derived pure SVG in `apps/web`; live `diagrams-svg` rendering arrives in `scorecards-and-sdlc`).

## Decisions

Follow one user flow to see how the parts work together. A user opens Mission Control and adds `/code/payments-platform` with `Add project…`. Next, the user inspects the preview workflow in `Plan`, switches to `Review` to normalize a deprecated dictionary term, presses Back (`Alt+Left`) to return to `Plan`, and opens `Settings` -> `Workflow Studio` to change presets and color schemes.

```text
+-----------------------------------------------------------------------------------+
| [Primary Sidebar] | [Logo] [<][>] [Project · Grade]  ( Plan | Build | Review )    |
| (collapsible,     |                                      [Find… Ctrl+K] [Gear]    |
|  Ctrl+B / Cmd+B)  +---------------------------------------------------------------+
|                   | Perspective Body (shared live Project + mockup PreviewState): |
|  Real projects    |  * Plan   -> Zen Board / State Machine / BPMN + Float Sheet   |
|  Add project…     |  * Build  -> Linear Grouped Pipeline + Slide-Over Inspector   |
|  Find…            |  * Review -> Narrative Packet + 68ch Reader + Concept Peek    |
|                   |  * Settings (full-page overlay) -> Presets + Workflow Studio  |
+-------------------+---------------------------------------------------------------+
| Connected · Browser · 0.x.y · [Mockup]  (instance name when not stable)           |
+-----------------------------------------------------------------------------------+
```

### UI-1. Keep live project chrome compatible with existing specs and tests

The existing [app/ui](specs/app/ui/spec.md) and [app/command-palette](specs/app/command-palette/spec.md) contracts and `tests/launch-browser/launch.spec.cjs` expect:
- A collapsible `Primary sidebar` (`role="complementary"`, `aria-label="Primary sidebar"`, `Ctrl+B`/`Cmd+B`, persisted in `localStorage`) holding real projects, `Add project…`, and `Find…`.
- A `role="main"` region showing `Add a project to start` when no project exists, or a heading with the open project name, its path, and `Remove project from list`.
- A `role="status"` status bar showing `Connected`/`Reconnecting…`, `Browser`/`Desktop`, version, and non-`stable` instance name.

**Choice:** Keep the collapsible `Primary sidebar` and `role="status"` bar intact while replacing the sparse main area with the unified adaptive shell top bar and perspective body. When the primary sidebar is hidden (`Ctrl+B`), the top bar's Workspace Pill still lets the user switch projects and open `Show primary sidebar`. When the project list is empty, `role="main"` continues to render `Add a project to start` and `Add project…`.

**Alternative considered:** Removing the primary sidebar completely. Rejected because it breaks the existing `app/ui` sidebar requirements, `Ctrl+B` persistence, and desktop/browser parity tests. Keeping it collapsible gives users both the Zen full-bleed canvas (sidebar hidden) and quick project switching (sidebar shown).

### UI-2. Model perspectives, theme, settings, and navigation history as pure types

All new shell state is represented by algebraic data types with smart parsers for browser storage, never raw strings or boolean flag grids:
- `Perspective`: `Plan | Build | Review` (default `Plan`).
- `PlanView`: `Board | StateMachine | Bpmn`.
- `ReadMode`: `Structured | Preview | Source`.
- `ColorScheme`: `Moonrockz | Minimal | WarmEditorial` (default `Moonrockz`, stored in `localStorage` under `mission-control-color-scheme`; unknown values parse to `Moonrockz`).
- `Appearance`: `System | Light | Dark` (default `System`, stored in `localStorage` under `mission-control-appearance`; unknown values parse to `System`).
- `SettingsSurface`: `Closed | Open(SettingsTab)` where `SettingsTab` covers `Workflow | Studio | Adapters | Scorecards | Mounts | Appearance | Perspectives`.
- `NavTarget` + `NavHistory`: immutable struct with private `back : ReadOnlyArray[NavTarget]`, `current : NavTarget`, and `forward : ReadOnlyArray[NavTarget]`. Transitions (`push`, `go_back`, `go_forward`) cap history depth (for example, 64 entries) and prune targets whose project was removed so Back never lands on a deleted project.

**Alternative considered:** Encoding perspective and settings state inside the URL hash alongside `#/projects/<id>`. Rejected for now so `#/projects/<id>` keeps full backward compatibility with `project_of_hash` and `tests/launch-browser/launch.spec.cjs` multi-tab reload checks; `NavHistory` stays pure in-memory per view while project identity continues to sync with the hash.

### UI-3. Isolate preview mockup state behind one replaceable module (`apps/web/mockup.mbt`)

Because real workspace, intent, knowledge, dictionary, scorecard, and workflow APIs do not exist yet, every open `@app.Project` binds to deterministic local preview state (`MockupState` keyed by `@app.ProjectId` in `Model`):
- Selecting a card in `Plan` or a row in `Build` sets `selected_item : WorkflowItemId` and opens the on-demand gate inspector.
- Resolving open gates or normalizing the deprecated `CC#` term in `Review` mutates only the pure `MockupState` snapshot for that project via `step`, so the updated `Grade A · 94` and `Ready -> Verify Gate` state immediately shows across `Plan`, `Build`, and `Review`.
- Switching presets (`OpenSpec SDLC v1`, `Regulated / PCI BPMN 2.0`, `Lightweight RFC -> Ship`, `Custom Project Diagram`) or toggling the Security Gate in `Workflow Studio` updates the project's local `MockupWorkflowConfig` and regenerates the preview SVG and Mermaid/BPMN/YAML source strings purely.
- All preview types, canned presets, and seed fixtures live in `apps/web/mockup.mbt`. When follow-on server RPCs arrive, `apps/web` replaces calls to `mockup.mbt` with server-backed state without altering the shell layout or perspective components.

### UI-4. Explicit `Mockup` indicator chip in the status bar

Users must never mistake preview SDLC cards, scorecards, or Workflow Studio edits for persisted workspace data.

**Choice:** Render a dedicated `Mockup` chip (`Mockup` with tooltip explaining that projects are live while SDLC flow, intent, scorecard, and studio surfaces use local preview data) inside the `role="status"` bar beside `Connected`, `Browser`/`Desktop`, and version. Once live workspace providers replace the mockup module in a future change, removing the chip is a single spec delta on `app/ui`.

### UI-5. Drive color schemes and appearance through CSS custom properties

`apps/web/view.mbt` sets `data-scheme` (`moonrockz`, `minimal`, `warm-editorial`) and `data-appearance` (`system`, `light`, `dark`) attributes on the root shell element. CSS token blocks map semantic variables (`--mc-bg`, `--mc-surface`, `--mc-brand`, `--mc-cobalt`, `--mc-amber`, `--mc-emerald`, `--mc-danger`, `--mc-border`) onto the existing `--rui-*` variables so `System` continues to use `light-dark(...)` with zero script flicker, while explicit `Light` or `Dark` overrides `color-scheme: light` or `color-scheme: dark` cleanly.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Existing Playwright assertions in `tests/launch-browser/launch.spec.cjs` break if ARIA roles or accessible labels change. | Keep `Primary sidebar`, `Find…`, `Add project…`, `Remove project from list`, `main` heading, and `status` bar roles and names unchanged, and run `mise run test:browser` across Chromium, WebKit, and Firefox. |
| Large `apps/web/view.mbt` becomes hard to maintain if all three perspectives and Workflow Studio live in one file. | Split pure view builders into focused files within `apps/web` (`shell_types.mbt`, `mockup.mbt`, `view_shell.mbt`, `view_settings.mbt`) while keeping the package boundary unchanged. |
| Users think Workflow Studio edits save `.config/mission-control/config.yaml` on disk. | Keep the `Mockup` chip visible in the status bar and label Settings save actions clearly as local preview state until `scorecards-and-sdlc` lands persistence. |
| Bundle staleness breaks `mise run validate`. | Run `mise run web:bundle` after every `apps/web` edit and verify with `mise run validate`. |

## Migration Plan

1. Implement the pure types, `NavHistory`, theme persistence, `mockup.mbt`, and adaptive shell views in `apps/web`.
2. Regenerate `pkgs/server/ui/bundle.mbt` with `mise run web:bundle`.
3. Update `apps/web/pkg.generated.mbti` via `moon info` and add unit and browser tests.
4. Rollback is a single revert of `apps/web`, `pkgs/server/ui/bundle.mbt`, and `tests/launch-browser/launch.spec.cjs`, because no persistent server or disk schemas change.
