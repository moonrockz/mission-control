// Pure keyboard shortcut classification, labels, ARIA strings, and message
// resolution. Browser event subscriptions live in `apps/web/browser`.

///|
/// A keyboard shortcut of the page.
#derive(Eq, Debug)
pub(all) enum Shortcut {
  /// Ctrl+K or Ctrl+Shift+P, and on macOS Cmd+K or Cmd+Shift+P.
  OpenPalette
  /// Ctrl+B, and on macOS Cmd+B. Hides or shows the primary sidebar.
  ChangePrimarySidebar
  /// Alt+Left moves backward in shell navigation history.
  GoBack
  /// Alt+Right moves forward in shell navigation history.
  GoForward
  /// Plain `1`, `2`, `3`, or `4` switches perspective when no dialog or text field has focus.
  SwitchPerspective(Perspective)
  /// Plain `Escape` dismisses overlays, Settings, or the floating gate inspector.
  DismissOverlay
}

///|
pub extend Shortcut with Eq::{equal, not_equal}

///|
pub extend Shortcut with @debug.Debug::{to_repr}

///|
fn types_no_ascii(key : String) -> Bool {
  key.iter().all(char => char > '\u{7f}')
}

///|
/// Classifies a key press into a `Shortcut`, if applicable.
pub fn Shortcut::of_key(
  key~ : String,
  code~ : String,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  composing~ : Bool,
  mac~ : Bool,
  typing~ : Bool = false,
) -> Shortcut? {
  guard !composing else { None }
  let (command, other) = if mac { (meta, ctrl) } else { (ctrl, meta) }
  if command && !other && !alt {
    return match (key, code) {
      ("k" | "K", _) if !shift => Some(OpenPalette)
      ("p" | "P", _) if shift => Some(OpenPalette)
      ("b" | "B", _) if !shift => Some(ChangePrimarySidebar)
      (_, "KeyK") if !shift && types_no_ascii(key) => Some(OpenPalette)
      (_, "KeyP") if shift && types_no_ascii(key) => Some(OpenPalette)
      (_, "KeyB") if !shift && types_no_ascii(key) => Some(ChangePrimarySidebar)
      _ => None
    }
  }
  if alt && !ctrl && !meta && !shift && !typing {
    return match key {
      "ArrowLeft" => Some(GoBack)
      "ArrowRight" => Some(GoForward)
      _ => None
    }
  }
  if !ctrl && !alt && !meta && !shift {
    if key == "Escape" {
      return Some(DismissOverlay)
    }
    if !typing {
      return match key {
        "1" => Some(SwitchPerspective(Plan))
        "2" => Some(SwitchPerspective(Build))
        "3" => Some(SwitchPerspective(Review))
        "4" => Some(SwitchPerspective(Knowledge))
        _ => None
      }
    }
  }
  None
}

///|
/// Returns the display label of the shortcut for visual hints.
pub fn Shortcut::text(self : Shortcut, mac~ : Bool) -> String {
  match (self, mac) {
    (OpenPalette, false) => "Ctrl+K"
    (OpenPalette, true) => "⌘K"
    (ChangePrimarySidebar, false) => "Ctrl+B"
    (ChangePrimarySidebar, true) => "⌘B"
    (GoBack, false) => "Alt+←"
    (GoBack, true) => "⌥←"
    (GoForward, false) => "Alt+→"
    (GoForward, true) => "⌥→"
    (SwitchPerspective(Plan), _) => "1"
    (SwitchPerspective(Build), _) => "2"
    (SwitchPerspective(Review), _) => "3"
    (SwitchPerspective(Knowledge), _) => "4"
    (DismissOverlay, _) => "Esc"
  }
}

///|
/// Returns the `aria-keyshortcuts` attribute value for this shortcut.
pub fn Shortcut::aria(self : Shortcut, mac~ : Bool) -> String {
  match (self, mac) {
    (OpenPalette, false) => "Control+K Control+Shift+P"
    (OpenPalette, true) => "Meta+K Meta+Shift+P"
    (ChangePrimarySidebar, false) => "Control+B"
    (ChangePrimarySidebar, true) => "Meta+B"
    (GoBack, _) => "Alt+ArrowLeft"
    (GoForward, _) => "Alt+ArrowRight"
    (SwitchPerspective(Plan), _) => "1"
    (SwitchPerspective(Build), _) => "2"
    (SwitchPerspective(Review), _) => "3"
    (SwitchPerspective(Knowledge), _) => "4"
    (DismissOverlay, _) => "Escape"
  }
}

///|
/// Resolves a `Shortcut` into the corresponding `Msg` for the current `Model`,
/// or `None` when the shortcut does nothing in this state.
pub fn Model::shortcut_msg(self : Model, shortcut : Shortcut) -> Msg? {
  let diag_maximized = self.diagnostics.open && self.diagnostics.is_maximized()
  match shortcut {
    OpenPalette => Some(PaletteOpened)
    ChangePrimarySidebar => {
      let action = SetPrimarySidebar(self.primary_sidebar.other())
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        !diag_maximized &&
        action.enabled(self) else {
        None
      }
      Some(ActionChosen(action))
    }
    GoBack => {
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        !diag_maximized &&
        NavigateBack.enabled(self) else {
        None
      }
      Some(ActionChosen(NavigateBack))
    }
    GoForward => {
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        !diag_maximized &&
        NavigateForward.enabled(self) else {
        None
      }
      Some(ActionChosen(NavigateForward))
    }
    SwitchPerspective(perspective) => {
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        !diag_maximized &&
        SetPerspective(perspective).enabled(self) else {
        None
      }
      Some(ActionChosen(SetPerspective(perspective)))
    }
    DismissOverlay =>
      if self.dialog is NoDialog {
        if self.diagram_overlay is Some(_) {
          Some(DiagramOverlayClosed)
        } else if diag_maximized {
          Some(DiagnosticsClosed)
        } else if self.settings is Open(_) {
          Some(CloseSettings)
        } else if self.agents.open {
          Some(AgentDrawerClosed)
        } else if self.is_live_inspector_open() {
          Some(CloseLiveInspector)
        } else if self.active_mockup().inspector_open() {
          Some(CloseInspector)
        } else if self.diagnostics.open {
          Some(DiagnosticsClosed)
        } else if self.sidebar_hover is Some(_) {
          Some(SidebarHoverCleared)
        } else {
          None
        }
      } else {
        None
      }
  }
}
