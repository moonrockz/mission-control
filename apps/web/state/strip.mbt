// The left strip of icons on top of the perspectives (design UI-1). A strip item
// selects a view. Three items open a perspective of the open project, and the
// others open a view of their own.

///|
/// The browser stores the strip choice separately from the project list width.
pub let sidebar_presentation_key : String = "mission-control-sidebar-presentation"

///|
/// How to show the destinations in the navigation strip.
#derive(Eq, Debug)
pub(all) enum SidebarPresentation {
  IconsAndNames
  IconsOnly
}

///|
pub extend SidebarPresentation with Eq::{equal, not_equal}

///|
pub extend SidebarPresentation with @debug.Debug::{to_repr}

///|
/// Only an explicit compact choice hides the names.
pub fn SidebarPresentation::of_stored(text : String) -> SidebarPresentation {
  match text {
    "icons-only" => IconsOnly
    _ => IconsAndNames
  }
}

///|
/// The browser preference value for this presentation.
pub fn SidebarPresentation::stored(self : SidebarPresentation) -> String {
  match self {
    IconsAndNames => "icons-and-names"
    IconsOnly => "icons-only"
  }
}

///|
/// An item of the left strip. StripItem::all defines its position.
#derive(Eq, Debug)
pub(all) enum StripItem {
  /// The Today view and the persona views.
  Home
  /// The product catalog in Linked Data.
  Products
  /// The `Plan` perspective of the open project.
  Intent
  /// The `Build` and `Review` perspectives of the open project.
  Delivery
  /// The `Knowledge` perspective of the open project.
  Knowledge
  /// Agent Sessions for the active workspace.
  Agents
  /// Workflow automation and the visual rule editor.
  Process
  /// The shared directory and scoped responsibilities.
  People
}

///|
pub extend StripItem with Eq::{equal, not_equal}

///|
pub extend StripItem with @debug.Debug::{to_repr}

///|
/// The items in their order from the top. The key of an item is its position.
pub fn StripItem::all() -> ReadOnlyArray[StripItem] {
  [Home, Intent, Agents, Delivery, Knowledge, Products, Process, People]
}

///|
/// The icon in the strip and in the Settings examples.
pub fn StripItem::icon(self : StripItem) -> @assets.Icon {
  match self {
    Home => House
    Products => Package
    Intent => Target
    Delivery => Branch
    Knowledge => BookOpen
    Agents => Bot
    Process => Workflow
    People => Users
  }
}

///|
/// The name of the item.
pub fn StripItem::label(self : StripItem) -> String {
  match self {
    Home => "Home"
    Products => "Linked Data"
    Intent => "Intents"
    Delivery => "Delivery"
    Knowledge => "Knowledge"
    Agents => "Agents"
    Process => "Processes"
    People => "People"
  }
}

///|
/// The key that selects the item: its position from the top, `1` to `8`.
pub fn StripItem::key(self : StripItem) -> String {
  match self {
    Home => "1"
    Products => "6"
    Intent => "2"
    Delivery => "4"
    Knowledge => "5"
    Agents => "3"
    Process => "7"
    People => "8"
  }
}

///|
/// The item of a key, or `None` for a key that selects no item.
pub fn StripItem::of_key(key : String) -> StripItem? {
  StripItem::all().iter().find_first(item => item.key() == key)
}

///|
/// The DOM ID of the button of the item.
pub fn StripItem::button_id(self : StripItem) -> String {
  match self {
    Home => "mc-strip-home"
    Products => "mc-strip-products"
    Intent => "mc-strip-intent"
    Delivery => "mc-strip-delivery"
    Knowledge => "mc-strip-knowledge"
    Agents => "mc-strip-agents"
    Process => "mc-strip-process"
    People => "mc-strip-people"
  }
}

///|
/// The item is the last of the group above the divider of the strip.
pub fn StripItem::divider_after(self : StripItem) -> Bool {
  self is Knowledge
}

///|
/// The perspective that the item opens, with `delivery` as the last view of
/// Delivery. `None` for an item with a view of its own.
pub fn StripItem::perspective(
  self : StripItem,
  delivery : DeliveryView,
) -> Perspective? {
  match self {
    Intent => Some(Plan)
    Delivery => Some(delivery.perspective())
    Knowledge => Some(Perspective::Knowledge)
    Home | Products | Agents | Process | People => None
  }
}

///|
/// The item that shows a perspective.
pub fn StripItem::of_perspective(perspective : Perspective) -> StripItem {
  match perspective {
    Plan => Intent
    Build | Review => Delivery
    Knowledge => StripItem::Knowledge
  }
}

///|
/// The view of Delivery: `Build` or `Review`.
#derive(Eq, Debug)
pub(all) enum DeliveryView {
  DeliveryBuild
  DeliveryReview
}

///|
pub extend DeliveryView with Eq::{equal, not_equal}

///|
pub extend DeliveryView with @debug.Debug::{to_repr}

///|
/// The perspective of the view.
pub fn DeliveryView::perspective(self : DeliveryView) -> Perspective {
  match self {
    DeliveryBuild => Build
    DeliveryReview => Review
  }
}

///|
/// The view of Delivery that shows a perspective, or `None` for a perspective
/// outside Delivery.
pub fn DeliveryView::of_perspective(perspective : Perspective) -> DeliveryView? {
  match perspective {
    Build => Some(DeliveryBuild)
    Review => Some(DeliveryReview)
    Plan | Knowledge => None
  }
}

///|
/// The perspectives of the switch in the top bar while `strip` is selected, in
/// their order. Only Delivery has a switch.
pub fn StripItem::switch_tabs(self : StripItem) -> ReadOnlyArray[Perspective] {
  match self {
    Delivery => [Build, Review]
    Home | Products | Intent | Knowledge | Agents | Process | People => []
  }
}
