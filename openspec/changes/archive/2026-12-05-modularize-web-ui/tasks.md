# Tasks

## 1. Extract pure theme tokens and reusable SVG assets (`theme`, `assets`)

- [x] 1.1 Create `apps/web/theme` (`supported_targets = "js"` with a comment referencing `apps/web/moon.mod`) owning `ColorScheme`, `Appearance`, `Rgb`, `SchemeTokens`, WCAG contrast calculations, CSS token builders, and base page styles. Verify `moon check --deny-warn --target js` and `moon test apps/web/theme --target js` pass, including contrast >= 4.5:1 checks for all six scheme and appearance combinations.
- [x] 1.2 Create `apps/web/assets` (`supported_targets = "js"`) owning the closed `Icon` and `IconSize` enums, the `AccessibleLabel` smart constructor and `AssetLabelError`, `decorative_icon`, `labeled_icon`, `moonrockz_emblem`, `project_backend_icon`, `position_icon`, and shared workflow SVG primitives. Verify `moon test apps/web/assets --target js` tests every smart-constructor boundary, decorative `aria-hidden` output, labeled `role="img"` output, and non-empty SVG output for every `Icon` variant.
- [x] 1.3 Wire `apps/web` to import `apps/web/theme` and `apps/web/assets`, replace every raw `icon("M...")` call across all views with typed `Icon` variants, and switch the default Moonrockz fallback from `"MC"` text to `moonrockz_emblem`. Verify zero raw `icon("M` calls remain outside `apps/web/assets` and `moon test apps/web --target js` passes.

## 2. Extract pure diagrams, shared UI components, and Reconnect (`diagrams`, `ui`, `reconnect`)

- [x] 2.1 Create `apps/web/diagrams` (`supported_targets = "js"`) owning fenced diagram rendering (`moonrockz/diagrams*` imports), `ZoomPercent`, `DiagramZoom`, `DiagramOverlay`, `DiagramPanAction`, color diversification, SVG dimension parsing, standalone tab HTML, and pure diagram views accepting effect callbacks (with zero `extern "js"`). Verify `moon test apps/web/diagrams --target js` passes all diagram rendering, zoom, and dimension tests.
- [x] 2.2 Create `apps/web/ui` (`supported_targets = "js"`) owning `CodeLanguage`, `WordWrap`, syntax-highlighted `code_viewer`, `markdown_view`, badges/pills/grades, status cards, collapsible pane rails and splitter views, shortcut key hints, and `brand_emblem`/`brand_header_button` (with zero `extern "js"`). Verify `moon test apps/web/ui --target js` passes all code-viewer and markdown-view tests.
- [x] 2.3 Create `apps/web/reconnect` (`supported_targets = "js"`) owning `ReconnectMode`, `ReconnectState`, `LocalLaunchUrl`, `ReconnectDraft`, pure draft transitions, and the Reconnect dialog view accepting callbacks (with zero `extern "js"`). Verify `moon test apps/web/reconnect --target js` passes all OTP, loopback URL, and draft state tests.

## 3. Extract pure TEA application state core and domain laws (`state`)

- [x] 3.1 Create `apps/web/state` (`supported_targets = "js"`) owning `Model`, `Msg`, `Effect`, `ConnectionStatus`, `Route`, `Dialog`, `DialogElement`, `Action`, `ActionId`, `ActionGroup`, `actions`, `finds`, shell domain types (`Perspective`, `NavHistory`, `BrandConfig`, storage codecs), `MockupWorkspace`, and pure `step(Model, Msg) -> (Model, ReadOnlyArray[Effect])`. Replace JS string FFI in `actions` with pure MoonBit case folding and splitting, and keep mutable collections encapsulated behind immutable accessors. Verify zero `extern "js"` or transport imports exist in `apps/web/state` and `moon test apps/web/state --target js` passes all model, actions, mockup, and shell-type tests.
- [x] 3.2 Add property-based laws (QuickCheck + `moonrockz/expect` `for_all` with explicit seeds, case counts, and size limits) for `AccessibleLabel`, `Icon` catalog output, `theme` WCAG contrast, `Route`, `NavHistory`, `BrandConfig`, `ZoomPercent`, `LocalLaunchUrl`, and `ReconnectDraft` in `tests/web-laws/` (`supported_targets = "js"`; or `apps/web/laws/` if `tests/moon.mod` rejects a JS-only module dependency on non-JS targets, documenting the choice in `tests/README.md`). Verify `mise run test` passes across all four targets (`wasm`, `wasm-gc`, `js`, `native`).

## 4. Extract pure perspective and chrome view packages (`plan`, `build`, `review`, `knowledge`, `settings`, `chrome`)

- [x] 4.1 Create `apps/web/plan` and `apps/web/build` (`supported_targets = "js"`, zero `extern "js"`) owning the live OpenSpec and mockup `Plan` and `Build` perspective views. Verify `moon check --deny-warn --target js` and `moon test apps/web/plan apps/web/build --target js` pass.
- [x] 4.2 Create `apps/web/review` and `apps/web/knowledge` (`supported_targets = "js"`, zero `extern "js"`) owning the live and mockup `Review` reading packet and `Knowledge` Data Dictionary, Prose Term Audit, and Knowledge Base views. Verify `moon check --deny-warn --target js` and `moon test apps/web/review apps/web/knowledge --target js` pass.
- [x] 4.3 Create `apps/web/settings` and `apps/web/chrome` (`supported_targets = "js"`, zero `extern "js"`) owning the full-page `Settings` overlay (emitting an effect for brand image selection instead of calling JS FFI directly) and shared shell chrome (top bar, workspace pill, sidebar, mobile sheet, command palette, Add Project / Confirm Stop dialogs, floating gate inspector drawer, status bar, and ended/stopped screens). Verify `moon test apps/web/settings apps/web/chrome --target js` passes all palette and view tests.

## 5. Isolate imperative boundaries (`connection`, `browser`) and slim root entrypoint (`apps/web`)

- [x] 5.1 Create `apps/web/connection` (`supported_targets = "js"`) as the sole package importing `@signalr`, `@proton_client`, and `@http`, owning `Connection`, `ViewKey`, `SessionCheck`, `retry_delay`, and the reconnect loop. Verify `moon test apps/web/connection --target js` passes all connection and retry tests.
- [x] 5.2 Create `apps/web/browser` (`supported_targets = "js"`) consolidating all browser `extern "js"` adapters: startup DOM attributes (including one-time `read_page_icon_href`), `localStorage`, focus/scroll helpers, clipboard copy, fullscreen and standalone diagram tab, diagram pan and vertical splitter pointer bindings, keyboard shortcut `@sub.custom_sub`, CodeMirror Studio host (`@cm_js`), brand image file picker, token redemption, and navigation. Verify `moon test apps/web/browser --target js` passes.
- [x] 5.3 Slim root `apps/web` (`pkgtype(kind: "executable")`) to `main.mbt`, `app(...)`, `update(...)` mapping `state::Effect` to `connection`/`browser` commands, `subscriptions(...)`, and top-level `view(...)` composition. Update `apps/web/README.md` and `docs/guides/product-layout.md` to match the modular layout, run `mise run web:bundle`, and verify zero `extern "js"` bindings exist outside `apps/web/browser` and `apps/web/connection` (excluding test files) and `mise run validate:web-bundle` passes.

## 6. Add `apps/web/AGENTS.md` and progressive-disclosure UI design agent

- [x] 6.1 Write `apps/web/AGENTS.md` documenting the sub-package table, purity and `supported_targets = "js"` rules, reusable SVG asset and theme token conventions, build/bundle/test commands, and progressive-disclosure pointers. Verify every file path and command cited in `apps/web/AGENTS.md` exists and runs cleanly.
- [x] 6.2 Create the canonical UI design skill `.agents/skills/ui-design/SKILL.md` and its on-demand reference files `.agents/skills/ui-design/references/rabbita-rui-guide.md`, `.agents/skills/ui-design/references/accessibility-and-focus.md`, and `.agents/skills/ui-design/references/svg-and-styling.md`, routing visual craft to the untouched `.agents/skills/frontend-design/SKILL.md`. Verify `.agents/skills/frontend-design/SKILL.md` has zero diff against its baseline.
- [x] 6.3 Add thin `ui-designer` agent wrappers (`.claude/agents/ui-designer.md`, `.codex/agents/ui-designer.toml`, `.cursor/agents/ui-designer.md`, `.github/agents/ui-designer.agent.md`, `.opencode/agents/ui-designer.md`) and thin `ui-design` skill wrappers (`.claude/skills/ui-design/SKILL.md`, `.cursor/skills/ui-design/SKILL.md`, `.gemini/skills/ui-design/SKILL.md`, `.github/skills/ui-design/SKILL.md`, `.grok/skills/ui-design/SKILL.md`, `.opencode/skills/ui-design/SKILL.md`), and register them plus `apps/web/AGENTS.md` in root `AGENTS.md`. Verify every wrapper only points to `.agents/skills/ui-design/SKILL.md` and `apps/web/AGENTS.md` without duplicating rules.

## 7. Integration verification and code review

- [x] 7.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, and `mise run test:browser` across the modularized workspace and verify every check passes with zero warnings.
- [x] 7.2 Review the full diff against `CODING_STANDARDS.md`, `AGENTS.md`, and `.agents/skills/code-review/SKILL.md`, and fix any confirmed findings before opening or updating a pull request.

## Workflow follow-up

- Link Beads (`bd`) issue IDs to each task group once implementation starts, and tick completed tasks in `tasks.md` after code checks pass.
- Archive the change with `openspec-archive-change` after implementation and review requirements are satisfied, then verify the archived specs with `mise run validate:openspec`.
