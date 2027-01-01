# Web UI Agent Instructions (`apps/web`)

This directory contains `moonrockz/mission-control-web`, the Mission Control web UI built with [Rabbita](https://github.com/moonbit-community/rabbita) and [rui](https://github.com/moonbit-community/rui). It runs in both standard browsers and the desktop host window.

## Read on demand (progressive disclosure)

Read only what your task enters:

| When your task involves | Read |
| --- | --- |
| Designing, reshaping, or reviewing web UI screens, components, or accessibility | [../../.agents/skills/ui-design/SKILL.md](../../.agents/skills/ui-design/SKILL.md) |
| Visual direction, typography, color hierarchy, and craft | [../../.agents/skills/frontend-design/SKILL.md](../../.agents/skills/frontend-design/SKILL.md) |
| MoonBit architecture, DMMF smart constructors, purity, and law tests | [../../CODING_STANDARDS.md](../../CODING_STANDARDS.md) |
| Monorepo workflow, CI scope, OpenSpec rules, and pre-push checks | [../../AGENTS.md](../../AGENTS.md) |
| Module boundaries, target rules, and ports | [../../docs/guides/product-layout.md](../../docs/guides/product-layout.md) |
| Server trial runs and user-facing web UI flow | [../../docs/guides/web-ui.md](../../docs/guides/web-ui.md) |
| Updating user-facing docs, capturing UI screenshots, or running a doc review after a visible UI change | [../../.agents/skills/user-docs/SKILL.md](../../.agents/skills/user-docs/SKILL.md) and [../../docs/WRITING_FOR_THE_SITE.md](../../docs/WRITING_FOR_THE_SITE.md) |
| Web UI bundle contract and runtime page attributes | [README.md](README.md) |
| Diff review before opening a pull request | [../../.agents/skills/code-review/SKILL.md](../../.agents/skills/code-review/SKILL.md) |

## Sub-package architecture (acyclic 7-layer DAG)

Keep dependencies strictly downward (higher layers may import lower layers; sibling packages at the same layer never import each other).

| Layer | Package | Responsibility | Purity boundary |
| --- | --- | --- | --- |
| 0 | `apps/web/theme` | `ColorScheme`, `Appearance`, `Contrast`, `Rgb` smart constructor, WCAG AA contrast checks, CSS tokens, embedded base styles | Pure — zero `extern "js"` |
| 0 | `apps/web/assets` | Closed `Icon` and `IconSize` enums, `AccessibleLabel` smart constructor, embedded SVG icon and brand emblem catalog, `decorative_icon`, `labeled_icon`, `moonrockz_emblem`, `project_backend_icon`, `position_icon`, workflow SVG primitives | Pure — zero `extern "js"` |
| 1 | `apps/web/diagrams` | Fenced Mermaid / PlantUML / BPMN rendering (sole owner of `moonrockz/diagrams*`), `ZoomPercent`, `DiagramZoom`, `DiagramOverlay`, `DiagramHost` callback record | Pure — zero `extern "js"` |
| 1 | `apps/web/reconnect` | `ReconnectMode`, `ReconnectState`, `LocalLaunchUrl`, `ReconnectDraft`, callback-driven Reconnect dialog view | Pure — zero `extern "js"` |
| 2 | `apps/web/ui` | `CodeLanguage`, `WordWrap`, `code_viewer`, `markdown_view` (composing `@diagrams`), `workflow_diagram_panel`, collapsible pane shells/splitters, status cards, badges, `shortcut_kbd`, `brand_emblem_view`, `brand_header_button` | Pure — zero `extern "js"` |
| 3 | `apps/web/state` | `Model`, `Msg`, `Effect`, `ConnectionState`, `Route`, `Dialog`, `Action`, `actions`, pure Unicode `finds` (`moonbit-community/casefold`), shell types (`Perspective`, `NavHistory`, `BrandConfig`), `MockupWorkspace`, pure `step(Model, Msg) -> (Model, ReadOnlyArray[Effect])` | Pure — zero `extern "js"`, zero DOM, zero transport |
| 4 | `apps/web/plan` | Plan board, Intents and Specifications, plus the live Workflow diagrams in Process | Pure — zero `extern "js"` |
| 4 | `apps/web/build` | Live OpenSpec and mockup `Build` delivery pipeline perspective | Pure — zero `extern "js"` |
| 4 | `apps/web/reader` | Shared Reading layout, navigation, typography and voice controls | Pure — zero `extern "js"` |
| 4 | `apps/web/home` | The `Today` view of Home: the four numbers, the table `Work in flight`, and the panels `Action items` and `Recent` from `@state.Model::today` | Pure — zero `extern "js"` |
| 4 | `apps/web/products` | The `Products` strip view: pure Mermaid Landscape and Component interaction graph builders, product/suite/standalone-component detail canvas, and accessible `Connections` tables | Pure — zero `extern "js"` |
| 4 | `apps/web/settings` | Full-page `Settings` overlay (Workflow presets, Workflow Studio host container, Appearance & Layout, Data Dictionary, Mounts) | Pure — zero `extern "js"` |
| 4 | `apps/web/chrome` | Top bar, workspace pill, left strip, the list column of each strip item in the primary sidebar, mobile sheet, command palette, Add Project / Confirm Stop / Reconnect dialogs, floating gate inspector, status bar, ended/stopped screens | Pure — zero `extern "js"` |
| 4 | `apps/web/agents` | Agent Sessions drawer and session views | Pure — zero `extern "js"` |
| 5 | `apps/web/review` | Live OpenSpec and mockup `Review` reading packet (`Structured`, `Preview`, `Source`, Concept Peek) | Pure — zero `extern "js"` |
| 5 | `apps/web/knowledge` | Live and mockup `Knowledge` perspective (Data Dictionary, Prose Term Audit, Knowledge Base) | Pure — zero `extern "js"` |
| 5 | `apps/web/connection` | Sole owner of `@signalr`, `@proton_client`, `@proton_contract`, `@proton_rabbita`, and `@http` | Imperative transport boundary |
| 5 | `apps/web/browser` | Sole owner of browser DOM `extern "js"` adapters: startup marks (`read_page_icon_href`), `localStorage`, focus/scroll, clipboard, diagram pan/fullscreen/tab host, vertical splitter drag, keyboard shortcuts, CodeMirror Studio host, file picker, token redemption, navigation | Imperative browser boundary |
| 6 | `apps/web` (root) | Thin executable shell (`main.mbt`, `app.mbt`) mapping `@state.Effect` to `@connection`/`@browser` commands and composing views | Executable shell (`pkgtype(kind: "executable")`) |

## Purity and target rules

1. **JavaScript target declaration:** Every `moon.pkg` under `apps/web/` MUST declare `supported_targets = "js"` with a comment citing `apps/web/moon.mod` so `scripts/test.mbtx` does not attempt to run `wasm`, `wasm-gc`, or `native` tests on JS-only packages.
2. **Imperative shell isolation:** Never write `extern "js"` outside `apps/web/browser` and `apps/web/connection` (excluding test harnesses). Pure views emit `@state.Msg` (such as `PickBrandImageRequested` or `CopyCodeRequested`) or invoke injected callback records (such as `@diagrams.DiagramHost`).
3. **Single transport boundary:** Never import `@signalr`, `@proton_client`, `@proton_contract`, `@proton_rabbita`, or `@http` outside `apps/web/connection`.
4. **Immutable state core:** `apps/web/state` keeps `Model` fields read-only outside the package and returns `ReadOnlyArray[Effect]` from `step`. Every interactive control and command-palette entry for the same user operation dispatches `ActionChosen(action)`.
5. **Property-based domain laws:** Place QuickCheck + `moonrockz/expect` `for_all` domain laws for pure web types in `tests/web-laws/` (`supported_targets = "js"`).

## Reusable SVG assets and theme tokens

- **Closed SVG catalog:** Never inline raw `icon("M...")` path strings in view code. Store standalone previewable 24x24 SVG files under `apps/web/assets/svg/icons/` (and brand artwork under `apps/web/assets/svg/brand/`), run `mise run web:assets` (which uses `moonbit-community/embed@0.1.7`) to update `apps/web/assets/svg.generated.mbt`, expose new glyphs as variants on `@assets.Icon` in `apps/web/assets/icons.mbt`, and render them with `@assets.decorative_icon(...)` or `@assets.labeled_icon(icon, label)`.
- **Static CSS assets:** Edit global page rules in `apps/web/theme/styles/page.css` and run `mise run web:assets` to update `apps/web/theme/page_css.generated.mbt` (composed into `@theme.page_styles` in `apps/web/theme/styles.mbt`). Never edit `*.generated.mbt` files by hand.
- **Brand emblem fallback:** Default Moonrockz branding uses the server `<link rel="icon">` URL captured once at startup (`Model.default_icon_url`) and falls back to `@assets.moonrockz_emblem()` (never plain `"MC"` text).
- **Theme contrast invariant:** All theme tokens live in `apps/web/theme`. Every foreground/background pair across every scheme in `ColorScheme::all()` in `Light` and `Dark` modes with both `Standard` and `High` contrast must maintain WCAG AA contrast `>= 4.5:1`, verified by `SchemeTokens::min_required_contrast()` in `apps/web/theme/theme_test.mbt` and `tests/web-laws/`.

## Documentation and screenshot parity

When a change under `apps/web/` adds or alters visible screens, navigation, labels, controls, dialogs, drawers, keyboard shortcuts, or theme defaults:

- Update the matching user guides (`docs/guides/web-ui.md`, and `docs/guides/desktop.md` when desktop window behavior also changes) in the same change.
- Refresh affected UI orientation screenshots in `site/assets/screenshots/` (and add screenshots for new major screens) using a neutral sample workspace so readers see the current interface.
- Embed current HTTPS screenshots with descriptive alt text under `## Screenshots` in the pull request description (with Before and After at the same size for layout or control changes, fictional sample data only, and no secrets or access links). The `UI screenshots` check (`.github/workflows/ui-screenshots.yml`) enforces this on `apps/web/`, `apps/desktop-host/`, `apps/site/`, `site/` (excluding tests, Markdown, manifests, and `site/assets/screenshots/*`), and any PR labeled `ui-change`. Editing the description or toggling labels re-runs the check automatically.
- Follow [../../.agents/skills/user-docs/SKILL.md](../../.agents/skills/user-docs/SKILL.md) (and run a `user-docs` doc review plus `mise run checks -- draft user-docs-quality` and `mise run build:site -- --main && mise run check:site`) before opening a pull request. If a UI change is purely internal with no visible user impact, note that explicitly in the pull request.

## Commands

Run from the repository root:

```shell
# Type-check all web packages and their tests with warnings denied.
# Keep the /*: without it, moon uses only the top package.
mise exec -- moon check apps/web/* --deny-warn --target js

# Run unit tests across web packages and domain laws
mise exec -- moon test apps/web/* --target js
mise exec -- moon test tests/web-laws --target js

# Embed static SVG and CSS files into generated MoonBit literals
mise run web:assets
mise run validate:web-assets

# Rebuild the embedded server bundle (also refreshes web assets)
mise run web:bundle
mise run validate:web-bundle

# Run headless Chromium, WebKit, and Firefox UI checks
mise run test:browser
```

Never edit `pkgs/server/ui/bundle.mbt` by hand; always regenerate it with `mise run web:bundle` and commit it alongside changes under `apps/web/`.
