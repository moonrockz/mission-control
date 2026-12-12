# Rabbita and `@rui` Guide for Mission Control

This reference documents real Rabbita and `@rui` idioms, patterns, and pitfalls encountered in `apps/web/`.

## 1. Pure TEA core (`state::step`) + declarative `Effect`

- Keep `apps/web/state` 100% free of Rabbita, `@rui`, `@dom`, `@signalr`, `@proton_client`, and `extern "js"`.
- `step(model : Model, msg : Msg) -> (Model, ReadOnlyArray[Effect])` is pure and deterministic.
- Root `apps/web/app.mbt` maps each `Effect` variant to a Rabbita `@cmd.Cmd` via `@connection` or `@browser` inside `update(...)`.
- Never fire side effects directly inside a view click handler (for example, do not call `pick_brand_image_file` or `copy_code_text` from a view; emit `PickBrandImageRequested` or `CopyCodeRequested(text, btn_id)` or invoke an injected pure callback record like `@diagrams.DiagramHost`).

## 2. Unified `Action` and `ActionChosen`

- Controls in the sidebar, top bar, project header, empty states, and command palette all dispatch `ActionChosen(action)` for shared user operations (`OpenProject`, `OpenWorkspace`, `AddProject`, `RemoveProject`, `SetPerspective`, `NavigateBack`, `NavigateForward`, `OpenSettings`, `SetPrimarySidebar`, `StopApp`).
- `Action::enabled(model)` is the single source of truth: views pass `@ui.enabled_attrs(action.enabled(model))` (using `aria-disabled="true"` rather than HTML `disabled` so keyboard users can still discover the control), and `step` ignores disabled actions.
- Keep stable element keys via `ActionId::key()` when rendering action maps (`Map([...])`), so reordering or updating a list does not drop an in-progress button click.

## 3. Rabbita HTML & event type pitfalls

- **Empty nodes:** Use `@html.nothing` (never `@html.text("")` or empty fragments when conditionally omitting a child).
- **External links (`escape=true`):** In `rabbita@0.18.0`, `@html.a` defaults to `escape=false`, which intercepts normal unmodified clicks via `event.prevent_default()` and routes them through `BrowserHost.url_request` (a no-op in `apps/web`, silently swallowing external clicks). Always pass `escape=true` on every external `@html.a(...)` link (alongside `target=Blank` and `rel="noopener noreferrer"`).
- **Explicit button types:** Always set `type_="button"` on non-submit `@html.button` elements inside forms or dialogs so pressing Enter does not trigger an unintended button.
- **`@html.Keyboard` vs `@dom.KeyboardEvent`:**
  - `@html.div(on_keydown=...)` passes `@html.Keyboard` (which requires NO `@dom` import and works inside pure Layer 1/3 packages such as `apps/web/ui`).
  - `@html.Attrs::build().on_keydown(...)` passes `@dom.KeyboardEvent`. When writing pure key mappers (like `palette_msg` or `sidebar_splitter_key`), extract primitive fields (`key`, `shift`, `ctrl`, `meta`, `alt`, `composing`, `repeat`) before calling the mapper so the logic stays pure and unit-testable without DOM mocks.
- **Stable host containers for imperative widgets:** When integrating an imperative JS widget (such as CodeMirror in Workflow Studio), render an empty, never-diffed container in the pure view (`@html.div(id=@state.StudioEditorHostId, ..., @html.nothing)`) and synchronize it in `@cmd.custom_cmd(..., kind=@cmd.after_render)` inside `apps/web/browser`. Never store foreign DOM or editor handles inside `@state.Model`.
- **Post-render commands:** Focus transitions (`focus_element_cmd`, `keep_focus_cmd`), scroll-into-view (`show_element_cmd`), pointer drag binders (`sync_sidebar_splitter_cmd`), and diagram pan binders (`sync_diagram_pan_cmd`) must run with `kind=@cmd.after_render` so the DOM reflects the latest render pass.

## 4. `@rui` component patterns

- **Dialogs (`@rui.dialog`):** Always keep the `<dialog>` node mounted in the tree before a `ShowDialog(element)` effect runs. Always wire `on_close=@cmd.Emit(_ => emit(DialogClosed(element)))` so browser Escape or backdrop dismissal reconciles `Model.dialog` back to `NoDialog`. Because the browser fires `close` asynchronously, `DialogClosed(element)` must only clear `Model.dialog` when that same `element` is still the active dialog.
- **Sidebar & mobile sheet (`@rui.sidebar_provider_with_input`, `@rui.sidebar`):**
  - Desktop uses `mobile=false`; narrow screens (`< 48rem`) open a sheet with `mobile=true`.
  - Capture `@rui.sidebar_close_mobile(scope)` inside the provider callback so keyboard shortcuts and wide-resize transitions close any open mobile sheet before opening a dialog.
  - Project tree disclosure toggles (`ProjectTreeToggled`) must NOT close the mobile sheet so users can expand a project and pick a peer workspace in one flow.
- **Theme wrapper (`@rui.theme`):** Mount `@rui.theme(class="mc-page", style=[@theme.theme_tokens], [@html.style_tag(@html.text(@theme.page_styles)), screen])` at the root in `apps/web/app.mbt`, and set `data-scheme`, `data-appearance`, and `data-word-wrap` attributes on `.mc-shell-root`.

## 5. Sub-package testing & bundle discipline

- Every `moon.pkg` under `apps/web/` must include `supported_targets = "js"` with a comment citing `apps/web/moon.mod`.
- Because `apps/web` is compiled to `pkgs/server/ui/bundle.mbt` by `mise run web:bundle`, even a comment edit in `apps/web/` changes generated call-site line numbers. Always run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt` after any change under `apps/web/`.
