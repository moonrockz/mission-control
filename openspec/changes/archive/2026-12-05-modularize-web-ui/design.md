# Design

## Context

See [proposal.md](proposal.md) for motivation and [specs/app/ui/spec.md](specs/app/ui/spec.md) and [specs/tooling/ui-design-agent/spec.md](specs/tooling/ui-design-agent/spec.md) for the normative behavior contracts.

Four repository constraints shape this design:

1. **JavaScript-only module with recursive test discovery.** `apps/web/moon.mod` declares `supported_targets = "js"`. `scripts/test.mbtx` recursively finds every `moon.pkg` under each `moon.work` member and checks each package's own `supported_targets` line before invoking `moon test`. Every sub-package under `apps/web/` must therefore declare `supported_targets = "js"` with a comment citing `apps/web/moon.mod`, or `mise run test` will try to run `wasm`, `wasm-gc`, and `native` tests against it.
2. **Single bundled browser script.** `scripts/web-bundle.mbtx` runs `moon build apps/web --target js --release`, minifies `_build/js/release/build/moonrockz/mission-control-web/mission-control-web.js` with Bun, and writes `pkgs/server/ui/bundle.mbt`. Keeping `apps/web` as the root executable package (`pkgtype(kind: "executable")`) preserves this build path and server integration unchanged.
3. **Scattered browser FFI and inline SVG paths.** Eleven `.mbt` files currently declare `extern "js"` functions directly beside pure domain logic and views (`actions.mbt`, `code_viewer.mbt`, `connection.mbt`, `diagram_view.mbt`, `main.mbt`, `model.mbt`, `reconnect.mbt`, `shortcuts.mbt`, `sidebar_resize.mbt`, `view.mbt`, `view_settings.mbt`), and view files duplicate raw `icon("M...")` path strings in more than 25 call sites.
4. **Single-source agent registration.** Root `AGENTS.md` registers `code-reviewer` and `code-review` across nine agent tools by keeping one canonical skill under `.agents/skills/` and thin pointer wrappers in each tool's directory.

## Goals / Non-Goals

**Goals:**

- Enforce Functional Core, Imperative Shell at the MoonBit package boundary so pure sub-packages cannot import browser DOM, storage, CodeMirror, or SignalR APIs.
- Make every UI icon and the fallback Moonrockz brand mark a typed, accessible, theme-aware asset in `apps/web/assets`.
- Give coding agents a progressive-disclosure entry path (`apps/web/AGENTS.md` and `.agents/skills/ui-design/`) that pairs general frontend craft with Mission Control's Rabbita/`rui` conventions.
- Keep zero regressions across unit tests, property laws, `mise run validate:web-bundle`, and `tests/launch-browser` Playwright checks.

**Non-Goals:**

- Changing the visual layout, CSS tokens, or user-facing behavior of existing perspectives beyond replacing the `"MC"` fallback text with the Moonrockz vector emblem.
- Introducing new `moon.work` modules or changing `scripts/publish.mbtx` or `scripts/web-bundle.mbtx` output paths.
- Editing the vendored `.agents/skills/frontend-design/SKILL.md` file.

## Decisions

To keep boundaries concrete, follow one worked example across the decisions below: **a contributor adds a "Copy diagram source" button with a copy icon to the `Review` perspective**. Under this design, the contributor checks `apps/web/AGENTS.md`, adds or reuses `Icon::Copy` in `apps/web/assets`, emits a typed `Msg` from `apps/web/review`, translates it to `Effect::CopyText` inside pure `apps/web/state`, and lets the root shell execute the clipboard write through `apps/web/browser` without adding any `extern "js"` to `review` or `state`.

### WEB-1. Acyclic layered sub-package architecture under `apps/web/`

Split `apps/web/` into 14 focused sub-packages plus a thin root executable package (`apps/web`), organized into seven strict dependency layers as shown in [Web UI package dependency graph](#web-ui-package-dependency-graph).

| Layer | Package | Purity / I/O | Responsibilities |
| --- | --- | --- | --- |
| 0 | `apps/web/theme` | Pure | `ColorScheme`, `Appearance`, `Rgb`, `SchemeTokens`, WCAG contrast calculations, CSS token builder, and embedded base page styles |
| 0 | `apps/web/assets` | Pure | Closed `Icon` and `IconSize` enums, `AccessibleLabel`, decorative and labeled icon constructors backed by embedded `.svg` files, `moonrockz_emblem` SVG, backend/position icon mappers, and shared workflow SVG primitives |
| 1 | `apps/web/diagrams` | Pure | `DiagramFenceKind`, `ZoomPercent`, `DiagramZoom`, `DiagramOverlay`, `DiagramPanAction`, Mermaid/PlantUML/BPMN rendering via `moonrockz/diagrams*`, color diversification, SVG dimension parsing, standalone tab HTML, and diagram views accepting effect callbacks |
| 1 | `apps/web/reconnect` | Pure | `ReconnectMode`, `ReconnectState`, `LocalLaunchUrl`, `ReconnectDraft`, OTP/raw-token transitions, and the Reconnect dialog view accepting callbacks |
| 2 | `apps/web/ui` | Pure | `CodeLanguage`, `WordWrap`, syntax-highlighted `code_viewer`, `markdown_view` (with inline dictionary links and fenced code/diagram delegation to `@diagrams`), badges/pills/grades, empty/loading/error cards, collapsible pane rails and splitter views, shortcut key hints, and `brand_emblem`/`brand_header_button` |
| 3 | `apps/web/state` | Pure | `Model`, `Msg`, `Effect`, `ConnectionStatus`, `Route`, `Dialog`, `DialogElement`, `Action`, `ActionId`, `ActionGroup`, `actions`, `finds`, shell domain types (`Perspective`, `NavHistory`, `BrandConfig`, storage codecs), `MockupWorkspace`, and pure `step(Model, Msg) -> (Model, ReadOnlyArray[Effect])` |
| 4 | `apps/web/plan` | Pure | Live OpenSpec and mockup `Plan` perspective (Kanban board, state-machine and BPMN previews) |
| 4 | `apps/web/build` | Pure | Live and mockup `Build` perspective (grouped delivery pipeline list and gate readiness) |
| 4 | `apps/web/review` | Pure | Live and mockup `Review` perspective (reading packet, `Structured`/`Preview`/`Source` reader, Concept Peek companion, change picker) |
| 4 | `apps/web/knowledge` | Pure | Live and mockup `Knowledge` perspective (RDF/SKOS Data Dictionary, Prose Term Audit, OKF Knowledge Base workbench) |
| 4 | `apps/web/settings` | Pure | Full-page `Settings` overlay (SDLC Workflow presets, Workflow Studio view container, Mounts & Workspaces, Appearance & Branding, summary tabs) |
| 4 | `apps/web/chrome` | Pure | Invariant top bar, workspace switcher pill, perspective tablist, primary sidebar, mobile project sheet, command palette, Add Project / Confirm Stop dialogs, floating gate inspector drawer, status bar, and ended/stopped screens |
| 5 | `apps/web/connection` | Imperative (Network) | Sole owner of `@signalr`, `@proton_client`, and `@http`: `Connection`, `ViewKey`, `SessionCheck`, `retry_delay`, session checks, and reconnect backoff loop |
| 5 | `apps/web/browser` | Imperative (Browser FFI) | Sole owner of browser `extern "js"` bindings: startup DOM attributes, `localStorage`, focus/scroll helpers, clipboard copy, fullscreen and standalone diagram tab, diagram pan and vertical splitter pointer bindings, keyboard shortcut `@sub.custom_sub`, CodeMirror Studio host (`@cm_js`), brand image file picker, token redemption, and navigation |
| 6 | `apps/web` (root) | Executable Shell | `main.mbt`, `app(...)`, `update(...)` executing `Effect` values via `connection` and `browser`, `subscriptions(...)`, and top-level `view(...)` composing `chrome`, perspectives, `settings`, `reconnect`, and `diagrams` |

#### Web UI package dependency graph

```mermaid
flowchart TD
  root["apps/web (executable shell)"]
  chrome["chrome"]
  plan["plan"]
  build["build"]
  review["review"]
  knowledge["knowledge"]
  settings["settings"]
  browser["browser (JS FFI)"]
  connection["connection (SignalR / Proton)"]
  state["state (pure TEA core)"]
  ui["ui (shared components)"]
  diagrams["diagrams"]
  reconnect["reconnect"]
  theme["theme"]
  assets["assets (SVG catalog)"]

  root --> chrome
  root --> plan
  root --> build
  root --> review
  root --> knowledge
  root --> settings
  root --> browser
  root --> connection
  root --> state

  browser --> state
  browser --> diagrams
  browser --> ui
  browser --> reconnect

  chrome --> state
  chrome --> ui
  chrome --> assets
  chrome --> reconnect
  plan --> state
  plan --> ui
  plan --> assets
  build --> state
  build --> ui
  build --> assets
  review --> state
  review --> ui
  review --> diagrams
  review --> assets
  knowledge --> state
  knowledge --> ui
  knowledge --> assets
  settings --> state
  settings --> ui
  settings --> diagrams
  settings --> assets
  settings --> theme

  state --> theme
  state --> diagrams
  state --> ui
  state --> reconnect

  ui --> theme
  ui --> assets
  ui --> diagrams
  diagrams --> theme
  diagrams --> assets
  reconnect --> ui
  reconnect --> assets
```

**Why this fits:**

- MoonBit forbids circular package imports. Placing `theme`, `assets`, `diagrams`, `ui`, and `reconnect` below `state` allows `Model` to hold `ColorScheme`, `Appearance`, `WordWrap`, `DiagramZoom`, `DiagramOverlay`, and `ReconnectDraft` directly while keeping perspective packages completely independent of one another.
- Keeping the floating gate inspector in `chrome` (or a shared component in `ui`) prevents any cross-dependency between `plan` and `build`.
- Keeping `ConnectionStatus` as a pure 5-case enum in `state` (mapped from `connection` in the root shell) means `state` does not import `connection`, `@signalr`, or `@http`.
- Only `apps/web/diagrams` imports the seven `moonrockz/diagrams*` packages, and only `apps/web/browser` imports `@cm_js`, reducing compile coupling when editing unrelated perspectives.

**Alternatives considered:**

1. *Keep one flat package and rely on file naming conventions (`view_*.mbt`).* Rejected because MoonBit compiles all files in one package into a single namespace, so nothing stops a view file from calling `extern "js"` or reaching into private SignalR or `Model` internals.
2. *Split into separate `moon.work` modules under `pkgs/web-*`.* Rejected because `apps/web` is already one published module (`moonrockz/mission-control-web`); creating multiple modules would add version-sync and release-list overhead with no external consumer benefit.

### WEB-2. Effect-driven browser and network boundary isolation

All 11 existing files containing `extern "js"` move their FFI out of pure packages:

- `actions.mbt` (`lower_case`, `words_of`) is replaced with pure MoonBit case folding (`String::to_lower()`) and whitespace splitting inside `apps/web/state`, removing two unnecessary JS FFI calls completely.
- `model.mbt` (`focus_element`, `focus_element_or_fallback`, `show_element`, `stored_text`, `store_text`, `keep_focus_in`), `code_viewer.mbt` (`copy_code_text`), `diagram_view.mbt` (`measured_diagram_zoom_percent`, `toggle_fullscreen_element`, `open_diagram_tab_html_js`, `bind_diagram_pan_canvases`), `sidebar_resize.mbt` (`bind_vertical_splitter`), `shortcuts.mbt` (`is_typing_target`), `reconnect.mbt` (`redeem_token_js`, `navigate_to_url_js`), `view_settings.mbt` (`pick_brand_image_file`), `view.mbt` (`is_wide`, `page_icon_href`), and `main.mbt` (`page_origin`, `surface_mark`, `instance_mark`, `is_mac`) consolidate into `apps/web/browser`.
- `connection.mbt` (`console_warn`, `page_milliseconds`, SignalR, Proton client) isolates inside `apps/web/connection`.

Pure views and pure `state::step` never execute side effects. Instead, as shown in [Effect execution flow](#effect-execution-flow), user events emit `Msg`, `state::step` returns `(Model, ReadOnlyArray[Effect])`, and root `update` translates each `Effect` into a `@cmd.Cmd` delegating to `browser` or `connection`.

#### Effect execution flow

```mermaid
sequenceDiagram
  participant User
  participant View as Pure View (e.g. review)
  participant Step as state::step (pure)
  participant Root as apps/web::update (shell)
  participant Browser as apps/web/browser (FFI)

  User->>View: Click "Copy source"
  View->>Root: emit(CopyCodeRequested(source, btn_id))
  Root->>Step: step(model, msg)
  Step-->>Root: (next_model, [CopyText(source, btn_id)])
  Root->>Browser: copy_text_cmd(source, btn_id)
  Browser-->>User: Clipboard updated + button feedback
```

**Failure and recovery behavior:**

- DOM lookups inside `browser` (`focus_element`, `toggle_fullscreen_element`, `bind_vertical_splitter`, `sync_studio_editor`) run via `@cmd.custom_cmd(..., kind=@cmd.after_render)` and silently no-op when a target element is absent (for example, during rapid navigation or unit tests outside a browser DOM).
- `browser::read_stored_text` and `browser::write_stored_text` catch storage exceptions (such as private browsing restrictions), returning `""` so pure `of_stored` parsers fall back to safe defaults (`Shown`, `Moonrockz`, `System`, `Unwrapped`).
- `browser::read_page_icon_href` runs once in `main.mbt` and returns `String?`; when absent, `ui::brand_emblem` renders `assets::moonrockz_emblem` instead of touching `document` during view rendering.

**Alternatives considered:**

1. *Pass JS closures from root into every view function.* Rejected for effects that belong to state transitions (such as focus restoration, storage persistence, and token redemption) because explicit `Effect` values in `state::step` remain inspectable and testable in unit tests without mocking JS functions. Pure leaf widgets (`code_viewer`, `diagram_block_view`) still accept `@cmd.Cmd` callbacks so they stay decoupled from `state::Msg`.

### SVG-1. First-class typed SVG assets and accessibility invariants

`apps/web/assets` owns every reusable vector icon, brand mark, and semantic glyph in the web UI.

- **Closed `Icon` and `IconSize` enums.** Replace all raw `icon("M...")` call sites with `Icon` variants (`Search`, `Close`, `Plus`, `Power`, `Menu`, `SidebarToggle`, `Settings`, `ChevronLeft`, `ChevronRight`, `ChevronDown`, `ChevronUp`, `Folder`, `Repo`, `Branch`, `Commit`, `Layers`, `Link`, `Sun`, `Moon`, `Monitor`, `Warning`, `WrapText`, and diagram/editor toolbar icons) and `IconSize` (`Xs`, `Sm`, `Md`, `Lg`, `Icon`, `Xl`).
- **Accessibility enforced by type.**
  - `pub fn decorative_icon(kind : Icon, size~ : IconSize = Icon) -> @html.Html` emits `aria-hidden="true"` and `focusable="false"` for icons paired with visible labels or button `aria-label`s.
  - `pub struct AccessibleLabel` has a private field and smart constructor `pub fn AccessibleLabel::AccessibleLabel(text : String) -> AccessibleLabel raise AssetLabelError`, rejecting empty, whitespace-only, or control-character strings. `pub fn labeled_icon(kind : Icon, label : AccessibleLabel, size~ : IconSize = Icon) -> @html.Html` emits `role="img"` and `aria-label=label.as_str()`.
- **Theme inheritance.** All UI stroke icons render in a `24x24` `viewBox` with `fill="none"`, `stroke="currentColor"`, `stroke_width=2`, `stroke_linecap="round"`, and `stroke_linejoin="round"`, automatically adapting across `Moonrockz`, `Minimal`, and `Warm Editorial` in both `Light` and `Dark` modes.
- **Built-in Moonrockz vector emblem.** `pub fn moonrockz_emblem(size~ : IconSize = Lg) -> @html.Html` renders a crisp inline SVG Mission Control mark. `ui::brand_emblem` uses the startup-supplied `default_icon_url : String?` when present and falls back to `assets::moonrockz_emblem` when absent, removing both `page_icon_href()` FFI from views and the plain `"MC"` text fallback.
- **Semantic domain mappers.** `project_backend_icon(backend, size~)` and `position_icon(position, size~)` live in `assets` so sidebar cards, top-bar pills, and command palette entries share one mapping.

**Alternatives considered:**

1. *Serve external `.svg` files from `pkgs/server` and reference them via `<img src="/icons/...">` or `<use href=...>`.* Rejected because `pkgs/server` distributes the UI as embedded MoonBit source (`pkgs/server/ui/bundle.mbt`) for `mooncakes.io` and offline desktop windows, and `<img>` breaks `currentColor` theme inheritance.
2. *Keep `icon(path : String)` public in `assets`.* Rejected because passing raw path strings is primitive obsession (`CODING_STANDARDS.md` section 2) and permits duplicated or malformed SVG paths outside the catalog.

### DOC-1. Local `apps/web/AGENTS.md` and progressive-disclosure UI design agent

Structure agent guidance in three progressive layers so agents load only what the current task needs:

1. **Package entry guide (`apps/web/AGENTS.md`).** Concise local guide covering:
   - Sub-package table (mapping each directory to its layer and responsibility).
   - Hard purity rules (no `extern "js"`, no `document`/`localStorage`, no `@signalr`/`@cm_js` outside `browser` and `connection`; `supported_targets = "js"` required in every `moon.pkg`).
   - Reusable component and SVG asset rules (use `apps/web/assets`, `apps/web/ui`, and `apps/web/theme` semantic foreground tokens; never inline raw `<svg>` paths).
   - Required checks (`moon check --deny-warn --target js`, `moon test apps/web --target js`, `mise run web:bundle`, `mise run validate:web-bundle`, `mise run test:browser`).
   - On-demand links to `CODING_STANDARDS.md`, `.agents/skills/ui-design/SKILL.md`, `.agents/skills/frontend-design/SKILL.md`, `apps/web/README.md`, and `openspec/specs/app/{ui,workspace-shell}/spec.md`.
2. **Canonical progressive-disclosure UI design skill (`.agents/skills/ui-design/`).**
   - `.agents/skills/ui-design/SKILL.md` is the single source of truth. It defines the UI design workflow and a "Read on demand" router:
     - Visual direction, typography, layout composition, and copywriting → `.agents/skills/frontend-design/SKILL.md` (vendored copy kept untouched; repository tokens and OpenSpec specs win where pinned).
     - Package boundaries and bundle workflow → `apps/web/AGENTS.md`.
     - `.agents/skills/ui-design/references/rabbita-rui-guide.md` → TEA `step`/`Effect`/`update` structure, unifying controls and command palette via `ActionChosen`, `@html.nothing` vs empty text in flex containers, `type_="button"` inside forms/dialogs, `@cmd.after_render` timing for DOM/CodeMirror/pan/splitter sync, and `@sub.custom_sub` shortcut gating (`is_typing_target`).
     - `.agents/skills/ui-design/references/accessibility-and-focus.md` → `@rui.dialog`/`@rui.alert_dialog` paired with `@dialog.show`/`@dialog.close` and `on_close` sync, deterministic trigger IDs for focus restoration, `:focus-visible` overrides (`!important` where `@rui` writes inline styles), WAI-ARIA selection states (`aria-pressed`, `aria-current`, `aria-expanded`, `aria-selected`), and WCAG AA >= 4.5:1 foreground token rules.
     - `.agents/skills/ui-design/references/svg-and-styling.md` → `apps/web/assets` decorative vs. labeled icons, `currentColor` + `24x24` `viewBox`, `light-dark(...)` tokens across 3 schemes × 2 appearances, `html { scrollbar-gutter: auto !important; }`, diagram CSP/data-URI isolation, and avoiding CSS specificity collisions with `@rui`.
3. **Cross-tool agent and skill registration.** Mirror the exact `code-reviewer` / `code-review` pattern from root `AGENTS.md`:
   - Agent wrappers (thin pointers with zero duplicated rules): `.claude/agents/ui-designer.md`, `.codex/agents/ui-designer.toml`, `.cursor/agents/ui-designer.md`, `.github/agents/ui-designer.agent.md`, `.opencode/agents/ui-designer.md`.
   - Per-tool skill wrappers (thin pointers to `.agents/skills/ui-design/SKILL.md`): `.claude/skills/ui-design/SKILL.md`, `.cursor/skills/ui-design/SKILL.md`, `.gemini/skills/ui-design/SKILL.md`, `.github/skills/ui-design/SKILL.md`, `.grok/skills/ui-design/SKILL.md`, `.opencode/skills/ui-design/SKILL.md`.
   - Update root `AGENTS.md` to add `apps/web/AGENTS.md` and `.agents/skills/ui-design/SKILL.md` to "Read on demand" and add the `UI design` agent/skill registration table for all nine tools (Claude Code, Codex, Cursor, GitHub Copilot, Antigravity, Gemini CLI, Grok Build, OpenCode, Muse).

**Alternatives considered:**

1. *Embed all Rabbita/`rui` pitfalls directly in root `AGENTS.md`.* Rejected because it adds web-specific noise to CLI, Rego, OKF, and server sessions.
2. *Append Rabbita notes into `.agents/skills/frontend-design/SKILL.md`.* Rejected because `.agents/skills/frontend-design/SKILL.md` is a vendored upstream skill that per-tool wrappers explicitly instruct not to alter.

### TEST-1. Package-local unit tests and property-based laws

- Move each existing `*_wbtest.mbt` test file into the sub-package that owns the code it tests (`theme`, `assets`, `diagrams`, `ui`, `reconnect`, `state`, `chrome`, `connection`, root `apps/web`), adding black-box `*_test.mbt` tests for public sub-package APIs (`assets`, `theme`, `diagrams`, `reconnect`, `state`).
- Add property-based laws (using `moonrockz/expect` `for_all` and MoonBit QuickCheck with explicit seeds, case counts, and size limits) covering:
  - `AccessibleLabel` smart constructor boundary acceptance/rejection and `Icon` catalog non-empty SVG rendering.
  - `theme` WCAG AA contrast >= 4.5:1 across all six `(ColorScheme, dark)` combinations.
  - `Route`, `NavHistory`, `BrandConfig`, `ZoomPercent`, `LocalLaunchUrl`, and `ReconnectDraft` invariants and round-trips.
- Place these laws in `tests/web-laws/` with `supported_targets = "js"` when `tests/moon.mod` cleanly resolves a `js`-only module dependency without breaking `wasm`/`wasm-gc`/`native` builds of sibling packages in `tests/`; otherwise place them in a dedicated `apps/web/laws` package (`supported_targets = "js"`) and document the MoonBit workspace constraint in `tests/README.md`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A sub-package omits `supported_targets = "js"` in `moon.pkg`, causing `mise run test` to fail on `wasm`, `wasm-gc`, or `native`. | Document the rule in `apps/web/AGENTS.md` and verify with full `mise run test` across all four targets during migration. |
| Large refactor of 28,700 lines in one commit causes subtle regressions in keyboard focus, dialogs, or CSS classes. | Extract bottom-up layer by layer (`theme` + `assets` → `diagrams` + `ui` + `reconnect` → `state` → perspectives + `chrome` → `connection` + `browser` + thin root), running `moon check --deny-warn`, `moon test --target js`, and `mise run test:browser` after each phase. |
| Exposing `Model` fields across sub-packages could weaken immutability if mutable collections escape. | Keep mutable arrays/maps encapsulated behind accessor methods returning `ReadOnlyArray` or immutable views, and keep state transitions inside `state::step`. |
| Regenerated `pkgs/server/ui/bundle.mbt` drifts from `apps/web` or changes bundle size unexpectedly. | Run `mise run web:bundle` and `mise run validate:web-bundle` after each code phase and compare minified bundle output size before finishing. |
| Tool-specific wrappers drift from `.agents/skills/ui-design/SKILL.md`. | Keep every wrapper strictly a pointer with zero duplicated rules, mirroring `.claude/agents/code-reviewer.md` and `.claude/skills/code-review/SKILL.md`. |

## Migration Plan

1. **Phase 1 — Leaf pure packages (`theme`, `assets`)**: Extract color tokens/styles and build the typed SVG icon and Moonrockz vector emblem catalog; wire root `apps/web` to import them and eliminate all raw `icon("M...")` calls.
2. **Phase 2 — Shared pure UI and feature foundations (`diagrams`, `ui`, `reconnect`)**: Extract diagram rendering/views, code viewer, markdown viewer, shared components/rails, and Reconnect state/view; replace inline FFI calls with callbacks or `Effect` handoffs.
3. **Phase 3 — Pure TEA core (`state`)**: Extract `Model`, `Msg`, `Effect`, `Action`, `Route`, shell domain types, `MockupWorkspace`, and pure `step`; replace JS string helpers in `actions` with pure MoonBit.
4. **Phase 4 — Perspective and chrome views (`plan`, `build`, `review`, `knowledge`, `settings`, `chrome`)**: Move each perspective and shared shell chrome into its pure view package.
5. **Phase 5 — Imperative boundaries (`connection`, `browser`) and thin root (`apps/web`)**: Isolate SignalR/Proton in `connection`, consolidate all remaining `extern "js"` bindings and CodeMirror/shortcut/storage/focus/pan/splitter adapters in `browser`, and leave root `apps/web` as the thin executable wiring entrypoint.
6. **Phase 6 — Guidance, UI design agent, laws, and full verification**: Add `apps/web/AGENTS.md`, `.agents/skills/ui-design/` + references, per-tool wrappers, root `AGENTS.md` / `apps/web/README.md` / `docs/guides/product-layout.md` updates, property-based laws, and run `mise run web:bundle`, `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, and `mise run test:browser`.

Rollback strategy: Because the server consumes only the single generated script in `pkgs/server/ui/bundle.mbt` and no wire contracts change, reverting the branch or PR restores the previous flat package and bundle cleanly with no data migration.
