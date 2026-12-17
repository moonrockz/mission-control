// Pure sidebar width, secondary sidebar, and right companion panel domain types
// and keyboard splitter step logic. Zero DOM or JavaScript FFI.

///|
/// Browser storage key for the primary sidebar pixel width.
pub let sidebar_width_key : String = "mission-control-sidebar-width"

///|
/// Browser storage key for the inner-left Navigation Pane open/collapsed state.
pub let navigation_pane_key : String = "mission-control-nav-pane"

///|
/// Browser storage key for the inner-left Navigation Pane pixel width.
pub let navigation_pane_width_key : String = "mission-control-nav-pane-width"

///|
/// Browser storage key for the inner-right Inspector pixel width.
pub let inspector_width_key : String = "mission-control-inspector-width"

///|
/// Browser storage key for the secondary sidebar open/collapsed state.
pub let secondary_sidebar_key : String = "mission-control-secondary-sidebar"

///|
/// Browser storage key for the secondary sidebar pixel width.
pub let secondary_sidebar_width_key : String = "mission-control-secondary-sidebar-width"

///|
/// The key in the storage of the browser for the selected panel of the secondary sidebar.
pub let secondary_panel_key : String = "mission-control-secondary-panel"

///|
/// Browser storage key for the right companion panel open/collapsed state.
pub let companion_panel_key : String = "mission-control-companion-panel"

///|
/// Browser storage key for the expanded/collapsed state of the project header.
pub let project_header_key : String = "mission-control-project-header"

///|
/// Default primary sidebar width in pixels.
pub let default_sidebar_width : Int32 = 272

///|
/// Minimum primary sidebar width in pixels.
pub let min_sidebar_width : Int32 = 200

///|
/// Maximum primary sidebar width in pixels.
pub let max_sidebar_width : Int32 = 520

///|
/// Default secondary sidebar width in pixels.
pub let default_secondary_width : Int32 = 248

///|
/// Minimum secondary sidebar width in pixels.
pub let min_secondary_width : Int32 = 190

///|
/// Maximum secondary sidebar width in pixels.
pub let max_secondary_width : Int32 = 440

///|
/// Default inner-left Navigation Pane width in pixels.
pub let default_navigation_width : Int32 = 248

///|
/// Minimum inner-left Navigation Pane width in pixels.
pub let min_navigation_width : Int32 = 190

///|
/// Maximum inner-left Navigation Pane width in pixels.
pub let max_navigation_width : Int32 = 440

///|
/// Default inner-right Inspector width in pixels.
pub let default_inspector_width : Int32 = 272

///|
/// Minimum inner-right Inspector width in pixels.
pub let min_inspector_width : Int32 = 210

///|
/// Maximum inner-right Inspector width in pixels.
pub let max_inspector_width : Int32 = 460

///|
/// DOM ID of the primary sidebar splitter.
pub const SidebarSplitterId : String = "mc-sidebar-splitter"

///|
/// DOM ID of the inner-left Navigation Pane splitter.
pub const NavigationSplitterId : String = "mc-nav-splitter"

///|
/// DOM ID of the inner-right Inspector splitter.
pub const InspectorSplitterId : String = "mc-inspector-splitter"

///|
/// DOM ID of the secondary sidebar splitter.
pub const SecondarySplitterId : String = "mc-secondary-splitter"

///|
/// DOM ID of the top-bar control that toggles the Navigation Pane.
pub let navigation_pane_control_id : String = "navigation-pane-control"

///|
/// DOM ID of the top-bar control that toggles the Inspector.
pub let inspector_pane_control_id : String = "inspector-pane-control"

///|
fn parse_positive_int(text : String) -> Int32? {
  let trimmed = text.trim(chars=" \t\r\n")
  if trimmed.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in trimmed {
    if ch < '0' || ch > '9' {
      return None
    }
    let digit = ch.to_int() - '0'.to_int()
    if acc > 100000 {
      return Some(acc)
    }
    acc = acc * 10 + digit
  }
  Some(acc)
}

///|
fn clamp_int(value : Int32, low : Int32, high : Int32) -> Int32 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// Clamped pixel width of the desktop primary sidebar.
#derive(Eq, Debug)
pub struct SidebarWidth {
  priv px : Int32
}

///|
pub extend SidebarWidth with Eq::{equal, not_equal}

///|
pub extend SidebarWidth with @debug.Debug::{to_repr}

///|
/// Returns the default primary sidebar width.
pub fn SidebarWidth::default() -> SidebarWidth {
  { px: default_sidebar_width, }
}

///|
/// Clamps a raw pixel width to the valid primary sidebar range.
pub fn SidebarWidth::clamped(px : Int32) -> SidebarWidth {
  { px: clamp_int(px, min_sidebar_width, max_sidebar_width), }
}

///|
/// Parses a primary sidebar width from browser storage, defaulting on invalid text.
pub fn SidebarWidth::of_stored(text : String) -> SidebarWidth {
  match parse_positive_int(text) {
    Some(px) => SidebarWidth::clamped(px)
    None => SidebarWidth::default()
  }
}

///|
/// Formats the primary sidebar width for browser storage.
pub fn SidebarWidth::stored(self : SidebarWidth) -> String {
  self.px.to_string()
}

///|
/// Returns the clamped primary sidebar width in pixels.
pub fn SidebarWidth::pixels(self : SidebarWidth) -> Int32 {
  self.px
}

///|
/// Steps the primary sidebar width by `delta` pixels within bounds.
pub fn SidebarWidth::step_by(
  self : SidebarWidth,
  delta : Int32,
) -> SidebarWidth {
  SidebarWidth::clamped(self.px + delta)
}

///|
/// Open/collapsed state of the inner-left Navigation Pane dock slot.
#derive(Eq, Debug)
pub(all) enum NavigationPane {
  NavigationShown
  NavigationHidden
}

///|
pub extend NavigationPane with Eq::{equal, not_equal}

///|
pub extend NavigationPane with @debug.Debug::{to_repr}

///|
/// Parses the Navigation Pane state from browser storage.
pub fn NavigationPane::of_stored(text : String) -> NavigationPane {
  match text {
    "hidden" => NavigationHidden
    _ => NavigationShown
  }
}

///|
/// Encodes the Navigation Pane state for browser storage.
pub fn NavigationPane::stored(self : NavigationPane) -> String {
  match self {
    NavigationShown => "shown"
    NavigationHidden => "hidden"
  }
}

///|
/// Returns the opposite Navigation Pane state.
pub fn NavigationPane::other(self : NavigationPane) -> NavigationPane {
  match self {
    NavigationShown => NavigationHidden
    NavigationHidden => NavigationShown
  }
}

///|
/// Clamped pixel width of the inner-left Navigation Pane.
#derive(Eq, Debug)
pub struct NavigationPaneWidth {
  priv px : Int32
}

///|
pub extend NavigationPaneWidth with Eq::{equal, not_equal}

///|
pub extend NavigationPaneWidth with @debug.Debug::{to_repr}

///|
pub fn NavigationPaneWidth::default() -> NavigationPaneWidth {
  { px: default_navigation_width, }
}

///|
pub fn NavigationPaneWidth::clamped(px : Int32) -> NavigationPaneWidth {
  { px: clamp_int(px, min_navigation_width, max_navigation_width), }
}

///|
pub fn NavigationPaneWidth::of_stored(text : String) -> NavigationPaneWidth {
  match parse_positive_int(text) {
    Some(px) => NavigationPaneWidth::clamped(px)
    None => NavigationPaneWidth::default()
  }
}

///|
pub fn NavigationPaneWidth::stored(self : NavigationPaneWidth) -> String {
  self.px.to_string()
}

///|
pub fn NavigationPaneWidth::pixels(self : NavigationPaneWidth) -> Int32 {
  self.px
}

///|
pub fn NavigationPaneWidth::step_by(
  self : NavigationPaneWidth,
  delta : Int32,
) -> NavigationPaneWidth {
  NavigationPaneWidth::clamped(self.px + delta)
}

///|
/// Clamped pixel width of the inner-right Inspector dock slot.
#derive(Eq, Debug)
pub struct InspectorWidth {
  priv px : Int32
}

///|
pub extend InspectorWidth with Eq::{equal, not_equal}

///|
pub extend InspectorWidth with @debug.Debug::{to_repr}

///|
pub fn InspectorWidth::default() -> InspectorWidth {
  { px: default_inspector_width, }
}

///|
pub fn InspectorWidth::clamped(px : Int32) -> InspectorWidth {
  { px: clamp_int(px, min_inspector_width, max_inspector_width), }
}

///|
pub fn InspectorWidth::of_stored(text : String) -> InspectorWidth {
  match parse_positive_int(text) {
    Some(px) => InspectorWidth::clamped(px)
    None => InspectorWidth::default()
  }
}

///|
pub fn InspectorWidth::stored(self : InspectorWidth) -> String {
  self.px.to_string()
}

///|
pub fn InspectorWidth::pixels(self : InspectorWidth) -> Int32 {
  self.px
}

///|
pub fn InspectorWidth::step_by(
  self : InspectorWidth,
  delta : Int32,
) -> InspectorWidth {
  InspectorWidth::clamped(self.px + delta)
}

///|
/// Logical role of one configurable dockable panel in the four-slot workbench shell.
#derive(Eq, Debug)
pub(all) enum DockPanelRole {
  /// Perspective navigation panel (`Specs`, `Packet`, `Docs`, `Dictionary`).
  NavigationRole
  /// Contextual inspector panel (`Metadata`, `Links`, `Audit`, `Review`).
  InspectorRole
  /// Shell-level `Project` details & gates panel.
  ProjectRole
}

///|
pub extend DockPanelRole with Eq::{equal, not_equal}

///|
pub extend DockPanelRole with @debug.Debug::{to_repr}

///|
/// Canonical wire/storage name for a `DockPanelRole`.
pub fn DockPanelRole::wire_name(self : DockPanelRole) -> String {
  match self {
    NavigationRole => "navigation"
    InspectorRole => "inspector"
    ProjectRole => "project"
  }
}

///|
/// DOM ID of the compact icon tab of a panel of a role inside a dock slot. A
/// tab is keyed by its role and its panel id, because the inspector can have
/// more than one panel.
pub fn DockPanelRole::tab_id(
  self : DockPanelRole,
  slot : @app.DockSlot,
  panel_id : String,
) -> String {
  "dock-tab-\{slot.wire_name()}-\{self.wire_name()}-\{panel_id}"
}

///|
/// Pure assignment of active workbench panel roles to the three configurable
/// dock slots (`Navigation`, `Inspector`, `Secondary`) beside `Primary Sidebar`.
#derive(Eq, Debug)
pub(all) struct SlotRoleAssignment {
  navigation : ReadOnlyArray[DockPanelRole]
  inspector : ReadOnlyArray[DockPanelRole]
  secondary : ReadOnlyArray[DockPanelRole]
}

///|
pub extend SlotRoleAssignment with Eq::{equal, not_equal}

///|
pub extend SlotRoleAssignment with @debug.Debug::{to_repr}

///|
/// Assigns each currently available panel role to its configured `DockSlot` in
/// deterministic order (`NavigationRole`, `InspectorRole`, `ProjectRole`).
pub fn assign_dock_roles(
  config : @app.PanelDockConfig,
  has_navigation~ : Bool,
  has_inspector~ : Bool,
  has_project~ : Bool,
) -> SlotRoleAssignment {
  let nav_slot : Array[DockPanelRole] = []
  let insp_slot : Array[DockPanelRole] = []
  let sec_slot : Array[DockPanelRole] = []
  let push_to = (slot : @app.DockSlot, role : DockPanelRole) => {
    match slot {
      Navigation => nav_slot.push(role)
      Inspector => insp_slot.push(role)
      Secondary => sec_slot.push(role)
    }
  }
  if has_navigation {
    push_to(config.navigation, NavigationRole)
  }
  if has_inspector {
    push_to(config.inspector, InspectorRole)
  }
  if has_project {
    push_to(config.project, ProjectRole)
  }
  {
    navigation: ReadOnlyArray::from_array(nav_slot),
    inspector: ReadOnlyArray::from_array(insp_slot),
    secondary: ReadOnlyArray::from_array(sec_slot),
  }
}

///|
/// Returns the panel roles assigned to one `DockSlot`.
pub fn SlotRoleAssignment::for_slot(
  self : SlotRoleAssignment,
  slot : @app.DockSlot,
) -> ReadOnlyArray[DockPanelRole] {
  match slot {
    Navigation => self.navigation
    Inspector => self.inspector
    Secondary => self.secondary
  }
}

///|
/// Resolves which panel role is active inside a slot: `None` when the slot has
/// zero assigned panels (so it collapses to `0px`), otherwise the selected role
/// if present in the slot, falling back to the first assigned role.
pub fn resolve_slot_role(
  roles : ReadOnlyArray[DockPanelRole],
  selected : DockPanelRole?,
) -> DockPanelRole? {
  if roles.is_empty() {
    return None
  }
  match selected {
    Some(role) if roles.iter().any(r => r == role) => Some(role)
    _ => Some(roles[0])
  }
}

///|
/// Returns true when a dock slot should render in the workbench. Empty slots
/// always collapse to zero width regardless of toggle state.
pub fn slot_is_visible(
  slot : @app.DockSlot,
  roles : ReadOnlyArray[DockPanelRole],
  navigation_pane~ : NavigationPane,
  inspector_pane~ : CompanionPanel,
  secondary_sidebar~ : SecondarySidebar,
) -> Bool {
  if roles.is_empty() {
    return false
  }
  match slot {
    Navigation => navigation_pane is NavigationShown
    Inspector => inspector_pane is CompanionShown
    Secondary =>
      match secondary_sidebar {
        SecondaryShown => true
        SecondaryHidden => false
        SecondaryByPerspective => roles.iter().any(r => r != ProjectRole)
      }
  }
}

///|
/// Keyboard resize handler for the inner-left Navigation Pane splitter.
pub fn navigation_splitter_key(
  key~ : String,
  shift~ : Bool,
  width : NavigationPaneWidth,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  match key {
    "ArrowLeft" => Some(NavigationPaneResized(width.step_by(-step)))
    "ArrowRight" => Some(NavigationPaneResized(width.step_by(step)))
    "Home" =>
      Some(
        NavigationPaneResized(
          NavigationPaneWidth::clamped(min_navigation_width),
        ),
      )
    "End" =>
      Some(
        NavigationPaneResized(
          NavigationPaneWidth::clamped(max_navigation_width),
        ),
      )
    "Enter" | "0" => Some(NavigationPaneResized(NavigationPaneWidth::default()))
    _ => None
  }
}

///|
/// Keyboard resize handler for the inner-right Inspector splitter.
pub fn inspector_splitter_key(
  key~ : String,
  shift~ : Bool,
  width : InspectorWidth,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  match key {
    "ArrowLeft" => Some(InspectorResized(width.step_by(step)))
    "ArrowRight" => Some(InspectorResized(width.step_by(-step)))
    "Home" =>
      Some(InspectorResized(InspectorWidth::clamped(min_inspector_width)))
    "End" =>
      Some(InspectorResized(InspectorWidth::clamped(max_inspector_width)))
    "Enter" | "0" => Some(InspectorResized(InspectorWidth::default()))
    _ => None
  }
}

///|
/// Open/collapsed state of the secondary sidebar of the shell, which is at the right.
#derive(Eq, Debug)
pub(all) enum SecondarySidebar {
  /// The user made no choice. A perspective that gives a panel shows the sidebar, and a
  /// perspective with no panel does not.
  SecondaryByPerspective
  /// The user opened the sidebar. Each perspective shows it.
  SecondaryShown
  /// The user closed the sidebar. No perspective shows it.
  SecondaryHidden
}

///|
pub extend SecondarySidebar with Eq::{equal, not_equal}

///|
pub extend SecondarySidebar with @debug.Debug::{to_repr}

///|
/// Parses the secondary sidebar state from browser storage.
pub fn SecondarySidebar::of_stored(text : String) -> SecondarySidebar {
  match text {
    "shown" => SecondaryShown
    "hidden" => SecondaryHidden
    _ => SecondaryByPerspective
  }
}

///|
/// Encodes the secondary sidebar state for browser storage.
pub fn SecondarySidebar::stored(self : SecondarySidebar) -> String {
  match self {
    SecondaryByPerspective => "perspective"
    SecondaryShown => "shown"
    SecondaryHidden => "hidden"
  }
}

///|
/// The state after the user uses the control of the top bar. `shown` is the panel that
/// the sidebar shows at that time: an open sidebar closes, and a closed one opens.
pub fn SecondarySidebar::after_control(
  shown : SecondaryPanel?,
) -> SecondarySidebar {
  match shown {
    Some(_) => SecondaryHidden
    None => SecondaryShown
  }
}

///|
/// A panel of the secondary sidebar. The shell owns the sidebar, and the sidebar shows
/// one panel at a time.
#derive(Eq, Debug)
pub(all) enum SecondaryPanel {
  /// The panel that the open perspective gives, such as the reading packet of Review.
  PerspectivePanel
  /// The panel of the shell with the data of the open project.
  ProjectPanel
}

///|
pub extend SecondaryPanel with Eq::{equal, not_equal}

///|
pub extend SecondaryPanel with @debug.Debug::{to_repr}

///|
/// The panel from the text that the browser kept. Each text that the UI does not write
/// gives `PerspectivePanel`, also the empty one of a browser that kept nothing.
pub fn SecondaryPanel::of_stored(text : String) -> SecondaryPanel {
  match text {
    "project" => ProjectPanel
    _ => PerspectivePanel
  }
}

///|
/// The text that the browser keeps.
pub fn SecondaryPanel::stored(self : SecondaryPanel) -> String {
  match self {
    PerspectivePanel => "perspective"
    ProjectPanel => "project"
  }
}

///|
/// DOM ID of the tab that shows this panel in the open secondary sidebar.
pub fn SecondaryPanel::control_id(self : SecondaryPanel) -> String {
  "secondary-panel-\{self.stored()}"
}

///|
/// DOM ID of the control in the top bar that closes and opens the secondary sidebar.
pub let secondary_sidebar_control_id : String = "secondary-sidebar-control"

///|
/// The panel that the secondary sidebar shows. `None` is no sidebar. An open sidebar
/// shows the selected panel, or the panel of the project when the open perspective
/// gives no panel. The selected panel does not change then, so a perspective that
/// gives a panel shows the selected one again.
pub fn SecondaryPanel::shown(
  sidebar~ : SecondarySidebar,
  selected~ : SecondaryPanel,
  perspective_panel~ : Bool,
) -> SecondaryPanel? {
  match (sidebar, perspective_panel) {
    (SecondaryHidden, _) | (SecondaryByPerspective, false) => None
    (SecondaryShown, false) => Some(ProjectPanel)
    (SecondaryShown | SecondaryByPerspective, true) => Some(selected)
  }
}

///|
/// Clamped pixel width of the secondary sidebar.
#derive(Eq, Debug)
pub struct SecondarySidebarWidth {
  priv px : Int32
}

///|
pub extend SecondarySidebarWidth with Eq::{equal, not_equal}

///|
pub extend SecondarySidebarWidth with @debug.Debug::{to_repr}

///|
/// Returns the default secondary sidebar width.
pub fn SecondarySidebarWidth::default() -> SecondarySidebarWidth {
  { px: default_secondary_width, }
}

///|
/// Clamps a raw pixel width to the valid secondary sidebar range.
pub fn SecondarySidebarWidth::clamped(px : Int32) -> SecondarySidebarWidth {
  { px: clamp_int(px, min_secondary_width, max_secondary_width), }
}

///|
/// Parses a secondary sidebar width from browser storage, defaulting on invalid text.
pub fn SecondarySidebarWidth::of_stored(text : String) -> SecondarySidebarWidth {
  match parse_positive_int(text) {
    Some(px) => SecondarySidebarWidth::clamped(px)
    None => SecondarySidebarWidth::default()
  }
}

///|
/// Formats the secondary sidebar width for browser storage.
pub fn SecondarySidebarWidth::stored(self : SecondarySidebarWidth) -> String {
  self.px.to_string()
}

///|
/// Returns the clamped secondary sidebar width in pixels.
pub fn SecondarySidebarWidth::pixels(self : SecondarySidebarWidth) -> Int32 {
  self.px
}

///|
/// Steps the secondary sidebar width by `delta` pixels within bounds.
pub fn SecondarySidebarWidth::step_by(
  self : SecondarySidebarWidth,
  delta : Int32,
) -> SecondarySidebarWidth {
  SecondarySidebarWidth::clamped(self.px + delta)
}

///|
/// Open/collapsed state of the right companion panel in Review and Knowledge.
#derive(Eq, Debug)
pub(all) enum CompanionPanel {
  CompanionShown
  CompanionHidden
}

///|
pub extend CompanionPanel with Eq::{equal, not_equal}

///|
pub extend CompanionPanel with @debug.Debug::{to_repr}

///|
/// Parses the right companion panel state from browser storage.
pub fn CompanionPanel::of_stored(text : String) -> CompanionPanel {
  match text {
    "hidden" => CompanionHidden
    _ => CompanionShown
  }
}

///|
/// Encodes the right companion panel state for browser storage.
pub fn CompanionPanel::stored(self : CompanionPanel) -> String {
  match self {
    CompanionShown => "shown"
    CompanionHidden => "hidden"
  }
}

///|
/// Returns the opposite right companion panel state.
pub fn CompanionPanel::other(self : CompanionPanel) -> CompanionPanel {
  match self {
    CompanionShown => CompanionHidden
    CompanionHidden => CompanionShown
  }
}

///|
/// The state of the project header, which is between the top bar and the perspective.
/// `HeaderCollapsed` keeps one line with the gate chips (grade, workflow, floor) and the
/// view control. It hides the title, the repository, the path, and the control that
/// removes the project.
#derive(Eq, Debug)
pub(all) enum ProjectHeader {
  HeaderExpanded
  HeaderCollapsed
}

///|
pub extend ProjectHeader with Eq::{equal, not_equal}

///|
pub extend ProjectHeader with @debug.Debug::{to_repr}

///|
/// The state from the text that the browser kept. Each text that the UI does not write
/// gives `HeaderExpanded`, also the empty one of a browser that kept nothing.
pub fn ProjectHeader::of_stored(text : String) -> ProjectHeader {
  match text {
    "collapsed" => HeaderCollapsed
    _ => HeaderExpanded
  }
}

///|
/// The text that the browser keeps.
pub fn ProjectHeader::stored(self : ProjectHeader) -> String {
  match self {
    HeaderExpanded => "expanded"
    HeaderCollapsed => "collapsed"
  }
}

///|
/// Returns the opposite project header state.
pub fn ProjectHeader::other(self : ProjectHeader) -> ProjectHeader {
  match self {
    HeaderExpanded => HeaderCollapsed
    HeaderCollapsed => HeaderExpanded
  }
}

///|
/// DOM ID of the control that collapses and expands the project header.
pub let project_header_control_id : String = "project-header-control"

///|
/// DOM ID of the details that the collapsed project header hides.
pub let project_header_details_id : String = "project-header-details"

///|
/// Maps a keyboard key press on the primary sidebar splitter into a resize message.
pub fn sidebar_splitter_key(
  key~ : String,
  shift~ : Bool,
  width : SidebarWidth,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  match key {
    "ArrowLeft" => Some(SidebarResized(width.step_by(-step)))
    "ArrowRight" => Some(SidebarResized(width.step_by(step)))
    "Home" => Some(SidebarResized(SidebarWidth::clamped(min_sidebar_width)))
    "End" => Some(SidebarResized(SidebarWidth::clamped(max_sidebar_width)))
    "Enter" | "0" => Some(SidebarResized(SidebarWidth::default()))
    _ => None
  }
}

///|
/// Maps a keyboard key press on the secondary sidebar splitter into a resize message.
/// When docked on the left (`LeftNav`), `ArrowRight` widens the panel; when docked
/// on the right (`RightNav` / `RightSecondary`), `ArrowLeft` widens it.
pub fn secondary_splitter_key(
  key~ : String,
  shift~ : Bool,
  width : SecondarySidebarWidth,
  placement~ : @app.NavPanelPlacement = RightSecondary,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  let left_delta = match placement {
    LeftNav => -step
    RightNav | RightSecondary => step
  }
  match key {
    "ArrowLeft" => Some(SecondarySidebarResized(width.step_by(left_delta)))
    "ArrowRight" => Some(SecondarySidebarResized(width.step_by(-left_delta)))
    "Home" =>
      Some(
        SecondarySidebarResized(
          SecondarySidebarWidth::clamped(min_secondary_width),
        ),
      )
    "End" =>
      Some(
        SecondarySidebarResized(
          SecondarySidebarWidth::clamped(max_secondary_width),
        ),
      )
    "Enter" | "0" =>
      Some(SecondarySidebarResized(SecondarySidebarWidth::default()))
    _ => None
  }
}

///|
/// The two Home panels have fixed slots. A narrow window can reveal one
/// at a time without changing either desktop preference.
#derive(Eq, Debug)
pub(all) enum HomePanel {
  Activity
  YourSetup
}

///|
pub extend HomePanel with Eq::{equal, not_equal}

///|
pub extend HomePanel with @debug.Debug::{to_repr}

///|
/// The summary has no place beside the checklist or in a local demo.
pub fn HomePanel::available(self : HomePanel, model : Model) -> Bool {
  guard model.strip is Home && model.main_surface is PerspectiveSurface else {
    return false
  }
  match self {
    Activity => true
    YourSetup => !(model.home_view is Setup) && model.demo_project() is None
  }
}

///|
/// Whether the current layout shows the panel.
pub fn HomePanel::shown(self : HomePanel, model : Model) -> Bool {
  guard self.available(model) else { return false }
  if model.window is Small {
    model.home_panel == Some(self)
  } else {
    match self {
      Activity => model.companion_panel is CompanionShown
      YourSetup => !(model.secondary_sidebar is SecondaryHidden)
    }
  }
}

///|
/// The same slot actions drive the toolbar, panel headers and palette.
pub fn HomePanel::toggle(self : HomePanel, model : Model) -> Action {
  let open = self.shown(model)
  match self {
    Activity =>
      ToggleInspectorPane(if open { CompanionHidden } else { CompanionShown })
    YourSetup =>
      ToggleSecondarySidebar(
        if open {
          SecondaryHidden
        } else {
          SecondaryShown
        },
      )
  }
}

///|
/// Focus the revealed panel or its opener when it closes.
fn HomePanel::focus_control(self : HomePanel, open : Bool) -> Effect {
  let control = match self {
    Activity => inspector_pane_control_id
    YourSetup => secondary_sidebar_control_id
  }
  FocusElementId(if open { control + "-close" } else { control })
}
