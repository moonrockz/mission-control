# Accessibility, Keyboard Navigation, and Focus Guide

This reference documents the accessibility and keyboard contracts enforced across `apps/web/`.

## 1. Focus visibility and `@rui` inline style overrides

- `@rui` components sometimes attach inline `outline` or focus styles. `apps/web/theme/styles.mbt` enforces visible keyboard focus rings with `:focus-visible { outline: 2px solid var(--rui-ring) !important; outline-offset: 2px; }` (and targeted overrides for inputs/buttons). Preserve `!important` on `:focus-visible` `outline` rules so keyboard focus is never silently stripped by component inline styles.
- Keep `scrollbar-gutter: auto !important` where `styles.mbt` overrides `@rui` defaults so layout panels do not reserve dead gutter space inconsistently across macOS and Linux/Windows.

## 2. Focus recovery when controls disappear

- Whenever a state transition removes or hides the currently focused control (removing an open project, closing the Settings overlay, closing a mobile sheet, closing a dialog, or switching away from an active workspace), emit `KeepFocus` (which runs `@browser.keep_focus_cmd(@state.main_title_id)` after render).
- `keep_focus_in_js` only moves focus when `document.activeElement` is missing, `document.body`, or inside an `[inert]` ancestor — preventing focus loss without hijacking valid focus.
- The main area heading (`#main-title`) carries `tabindex="-1"` so programmatic focus recovery always lands on a valid landmark heading.
- When hiding or showing the primary sidebar, emit `FocusPrimarySidebarControl(next_state)` so focus moves cleanly to the remaining toggle control (`#hide-primary-sidebar` or `#show-primary-sidebar`).
- When closing the floating Gate Inspector drawer (`CloseInspector`), emit `Focus(WorkflowItemTrigger(perspective, plan_view, item_id))` so focus returns to the exact board card, diagram chip, or pipeline row that opened it (falling back to `#main-title`).

## 3. Disabled controls stay discoverable

- Use `@ui.enabled_attrs(enabled)` (`aria-disabled="true"` when disabled) rather than HTML `disabled` on action buttons that reflect transient state (such as disconnected actions or unavailable navigation history). Screen-reader and keyboard users can tab to the button, understand that the action exists, and hear its disabled state, while `step` ignores activation.

## 4. Landmark and widget ARIA patterns

- **Activity perspectives (`Plan`, `Build`, `Review`, `Knowledge`):**
  - Container: `role="tablist"`, `aria-label="Activity perspective"`.
  - Tabs: `role="tab"`, `aria-selected`, `aria-controls="mc-perspective-panel"`, roving `tabindex` (`0` on active tab, `-1` on inactive tabs), `ArrowLeft`/`ArrowRight`/`Home`/`End` keyboard wrapping via `Perspective::move_tab`.
  - Panel: `id="mc-perspective-panel"`, `role="tabpanel"`, `aria-labelledby=<active tab ID>`.
- **Command palette:**
  - `<dialog>` with `aria-label="Command palette"`.
  - Search input: `role="combobox"`, `aria-expanded="true"`, `aria-controls="palette-list"`, `aria-autocomplete="list"`, `aria-activedescendant=<selected ActionId element>`.
  - Focus stays in the search field while `ArrowUp`/`ArrowDown` move `aria-activedescendant` and `ShowEntry(id)` scrolls the active option into view (`scrollIntoView({ block: "nearest" })`).
- **Full-page Settings overlay:**
  - While `model.settings is Open(_)`, mark the underlying workspace container `aria-hidden="true"` and `inert` so keyboard focus and screen readers stay inside Settings.
  - Opening Settings emits `FocusSettingsBack` to focus `#settings-back`; closing emits `KeepFocus`.
- **Resizable vertical splitters:**
  - Use `@ui.vertical_splitter` with `role="separator"`, `aria-orientation="vertical"`, `aria-label`, `aria-valuemin`, `aria-valuemax`, `aria-valuenow`, `aria-valuetext`, `tabindex="0"`, and `ArrowLeft`/`ArrowRight`/`Home`/`End` keyboard resizing (Shift for larger steps).
- **Dialogs and Reconnect OTP boxes:**
  - Every `<dialog>` sets `aria-labelledby` pointing to its visible title element.
  - Reconnect's 8 segmented digit boxes expose per-slot `aria-label` (`Access code digit 1 of 8`, etc.), support pasting an 8-digit code into any slot, auto-advance on digit entry, and step backward on Backspace.

## 5. Global keyboard shortcuts and typing safety

- Global shortcuts (`apps/web/state/shortcuts.mbt` + `apps/web/browser/shortcuts.mbt`):
  - Ignore IME composition (`is_composing()`).
  - Plain perspective shortcuts (`1`–`4`) and `Alt+ArrowLeft`/`Alt+ArrowRight` yield when focus is inside an `INPUT`, `TEXTAREA`, `SELECT`, or `contentEditable` target (`is_typing_target`). `Escape` (`DismissOverlay`) intentionally remains active inside typing targets so users can dismiss Settings, lightbox overlays, or drawers from any focused control.
  - Only call `event.prevent_default()` for handled modified shortcuts — never swallow plain `Escape` or digit typing.
  - When `model.is_over()` (`Restarted` or `Stopped`), disable custom shortcuts so browser shortcuts work normally.
