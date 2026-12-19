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
  /// Plain `1` to `8` selects the strip item at that position when no dialog or
  /// text field has focus (decision 0024).
  SelectStrip(StripItem)
  /// Plain `Escape` dismisses overlays, Settings, or the floating gate inspector.
  DismissOverlay
  /// `F8` selects the next problem of the `Problems` tab, also while a text
  /// field has the focus.
  NextProblem
  /// `Shift+F8` selects the previous problem of the `Problems` tab.
  PreviousProblem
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
  // `F8` types no character, so it is a shortcut also in a text field.
  if key == "F8" && !ctrl && !alt && !meta {
    return if shift { Some(PreviousProblem) } else { Some(NextProblem) }
  }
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
      return StripItem::of_key(key).map(item => SelectStrip(item))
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
    (SelectStrip(item), _) => item.key()
    (DismissOverlay, _) => "Esc"
    (NextProblem, _) => "F8"
    (PreviousProblem, false) => "Shift+F8"
    (PreviousProblem, true) => "⇧F8"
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
    (SelectStrip(item), _) => item.key()
    (DismissOverlay, _) => "Escape"
    (NextProblem, _) => "F8"
    (PreviousProblem, _) => "Shift+F8"
  }
}

///|
/// Resolves a `Shortcut` into the corresponding `Msg` for the current `Model`,
/// or `None` when the shortcut does nothing in this state.
pub fn Model::shortcut_msg(self : Model, shortcut : Shortcut) -> Msg? {
  let diag_maximized = self.focus_mode is Work(Workspace) &&
    self.diagnostics.open &&
    self.diagnostics.is_maximized()
  if self.focus_mode is Reading(_) && !(shortcut is DismissOverlay) {
    return None
  }
  if self.focus_mode is Work(Zen) && shortcut is ChangePrimarySidebar {
    return None
  }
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
    SelectStrip(item) => {
      let action = SelectStripItem(item)
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        !diag_maximized &&
        action.enabled(self) else {
        None
      }
      Some(ActionChosen(action))
    }
    // The keys of the problems have the guards of the other navigation
    // shortcuts: behind a dialog, an overlay, Settings or the maximized drawer
    // they do nothing (requirement `When the problem keys do nothing`).
    NextProblem | PreviousProblem => {
      let action : Action = if shortcut is NextProblem {
        GoToNextProblem
      } else {
        GoToPreviousProblem
      }
      guard self.dialog is NoDialog &&
        self.diagram_overlay is None &&
        self.settings is Closed &&
        (
          !(self.main_surface is ConfigEditorSurface(_)) ||
          self.diagnostics.shows_problems()
        ) &&
        !diag_maximized &&
        action.enabled(self) else {
        None
      }
      Some(ActionChosen(action))
    }
    DismissOverlay =>
      if self.dialog is NoDialog {
        if self.diagram_overlay is Some(_) {
          Some(DiagramOverlayClosed)
        } else if diag_maximized {
          Some(DiagnosticsClosed)
        } else if self.settings is Open(ClaudeCode) &&
          self.claude.editor is Some(_) {
          Some(ClaudePreference(Cancel))
        } else if self.settings is Open(_) {
          Some(CloseSettings)
        } else if self.focus_mode is Reading(_) &&
          self.review_files.attachment is Some(_) {
          Some(CloseReviewAttachment)
        } else if !(self.focus_mode is Work(Workspace)) {
          Some(FocusChanged(Leave))
        } else if (self.agents.open || self.strip is Agents) &&
          self.agents.agent_menu {
          Some(AgentMenuChanged(false))
        } else if (self.agents.open || self.strip is Agents) &&
          self.agents.target_open {
          Some(AgentEditTarget(false))
        } else if self.agents.open {
          Some(AgentDrawerClosed)
        } else if self.showing_repair_screen() &&
          !(self.ledger_repair.screen is Some(s) && s.is_confirming()) {
          Some(LedgerRepair(CloseScreen))
        } else if self.home_panel is Some(panel) && panel.shown(self) {
          Some(ActionChosen(panel.toggle(self)))
        } else if self.issues.plan is Some(plan) && !(plan.assist is Closed) {
          Some(IssuePlan(EndAssist))
        } else if self.repository is Some(_) {
          Some(RepositoryChanged(Cancel))
        } else if self.strip is Home &&
          self.home_view is Setup &&
          (self.setup.panel.visible() || self.setup.panel is Manual(_)) {
          Some(SetupChanged(Assist(Back)))
        } else if self.strip is Home &&
          self.home_view is Setup &&
          self.setup.screen is Some(Catalog) {
          match self.setup.draft.association.page {
            ReviewFiles(_) => Some(SetupChanged(Association(Revise)))
            ReviewLinks(_) | CreateDocument =>
              Some(SetupChanged(Association(EditLinks)))
            _ => Some(SetupChanged(Go(ReviewSetup)))
          }
        } else if self.strip is Products &&
          self.products_authoring.draft is Some(_) &&
          self.products_authoring.studio_tab is Form &&
          self.products_authoring.assist.is_dismissible() {
          Some(FormAssistAction(CloseAssistPanel))
        } else if self.is_live_inspector_open() {
          Some(CloseLiveInspector)
        } else if self.strip is Process &&
          self.process_view is Workflow &&
          self.inspected_stage() is Some(_) {
          Some(StageDismissed)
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
