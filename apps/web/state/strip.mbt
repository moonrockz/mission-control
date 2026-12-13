// The left strip of icons on top of the perspectives (design UI-1). A strip item
// selects a view. Three items open a perspective of the open project, and the
// others open a view of their own.

///|
/// An item of the left strip, in its order from the top.
#derive(Eq, Debug)
pub(all) enum StripItem {
  /// The Today view and the persona views.
  Home
  /// The products. The view is not ready.
  Products
  /// The `Plan` perspective of the open project.
  Intent
  /// The `Build` and `Review` perspectives of the open project.
  Delivery
  /// The `Knowledge` perspective of the open project.
  Knowledge
  /// The agents. The view is not ready, and the item does not open the drawer.
  Agents
  /// Workflow automation and the visual rule editor.
  Process
}

///|
pub extend StripItem with Eq::{equal, not_equal}

///|
pub extend StripItem with @debug.Debug::{to_repr}

///|
/// The items in their order from the top. The key of an item is its position.
pub fn StripItem::all() -> ReadOnlyArray[StripItem] {
  [Home, Products, Intent, Delivery, Knowledge, Agents, Process]
}

///|
/// The name of the item.
pub fn StripItem::label(self : StripItem) -> String {
  match self {
    Home => "Home"
    Products => "Products"
    Intent => "Intent"
    Delivery => "Delivery"
    Knowledge => "Knowledge"
    Agents => "Agents"
    Process => "Process"
  }
}

///|
/// The key that selects the item: its position from the top, `1` to `7`.
pub fn StripItem::key(self : StripItem) -> String {
  match self {
    Home => "1"
    Products => "2"
    Intent => "3"
    Delivery => "4"
    Knowledge => "5"
    Agents => "6"
    Process => "7"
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
  }
}

///|
/// The item is the last of the group above the divider of the strip.
pub fn StripItem::divider_after(self : StripItem) -> Bool {
  self is Delivery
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
    Home | Products | Agents | Process => None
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
    Home | Products | Intent | Knowledge | Agents | Process => []
  }
}
