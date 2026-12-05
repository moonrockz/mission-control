// Pure sidebar width, secondary sidebar, and right companion panel domain types
// and keyboard splitter step logic. Zero DOM or JavaScript FFI.

///|
/// Browser storage key for the primary sidebar pixel width.
pub let sidebar_width_key : String = "mission-control-sidebar-width"

///|
/// Browser storage key for the secondary left sidebar open/collapsed state.
pub let secondary_sidebar_key : String = "mission-control-secondary-sidebar"

///|
/// Browser storage key for the secondary left sidebar pixel width.
pub let secondary_sidebar_width_key : String = "mission-control-secondary-sidebar-width"

///|
/// Browser storage key for the right companion panel open/collapsed state.
pub let companion_panel_key : String = "mission-control-companion-panel"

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
/// DOM ID of the primary sidebar splitter.
pub const SidebarSplitterId : String = "mc-sidebar-splitter"

///|
/// DOM ID of the secondary sidebar splitter.
pub const SecondarySplitterId : String = "mc-secondary-splitter"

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
/// Open/collapsed state of the secondary left sidebar inside Review and Knowledge.
#derive(Eq, Debug)
pub(all) enum SecondarySidebar {
  SecondaryShown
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
    "hidden" => SecondaryHidden
    _ => SecondaryShown
  }
}

///|
/// Encodes the secondary sidebar state for browser storage.
pub fn SecondarySidebar::stored(self : SecondarySidebar) -> String {
  match self {
    SecondaryShown => "shown"
    SecondaryHidden => "hidden"
  }
}

///|
/// Returns the opposite secondary sidebar state.
pub fn SecondarySidebar::other(self : SecondarySidebar) -> SecondarySidebar {
  match self {
    SecondaryShown => SecondaryHidden
    SecondaryHidden => SecondaryShown
  }
}

///|
/// Clamped pixel width of the secondary left sidebar.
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
pub fn secondary_splitter_key(
  key~ : String,
  shift~ : Bool,
  width : SecondarySidebarWidth,
) -> Msg? {
  let step = if shift { 48 } else { 16 }
  match key {
    "ArrowLeft" => Some(SecondarySidebarResized(width.step_by(-step)))
    "ArrowRight" => Some(SecondarySidebarResized(width.step_by(step)))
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
