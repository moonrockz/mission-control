// Command palette state transitions: search, selection, cycling, and staleness checks.

///|
/// A direction in the list of the palette.
#derive(Eq, Debug)
pub(all) enum Direction {
  Up
  Down
}

///|
pub extend Direction with Eq::{equal, not_equal}

///|
pub extend Direction with @debug.Debug::{to_repr}

///|
/// The ID of the element of an action in the palette.
pub fn ActionId::element(self : ActionId) -> String {
  "palette-\{self.key()}"
}

///|
/// The actions that the text of the user finds, in the order of the list.
pub fn Model::results(self : Model, query : String) -> Array[Action] {
  actions(self)
  .iter()
  .filter(action => finds(query, action.title(), action.search_words()))
  .to_array()
}

///|
/// The first result for this text. It can be disabled: the user then sees why it does
/// not run.
fn Model::first_result(self : Model, query : String) -> ActionId? {
  self.results(query).get(0).map(Action::id)
}

///|
/// The model with the palette, if no other dialog is open.
fn Model::open_palette(self : Model) -> (Model, Array[Effect]) {
  self.open_dialog(Palette(query="", selected=self.first_result("")))
}

///|
/// The model with this selection in the open palette. The user must see it.
fn Model::select(
  self : Model,
  query : String,
  selected : ActionId?,
) -> (Model, Array[Effect]) {
  let effects : Array[Effect] = match selected {
    Some(id) => [ShowEntry(id)]
    None => []
  }
  ({ ..self, dialog: Palette(query~, selected~), }, effects)
}

///|
/// New text selects its first result.
fn Model::search(self : Model, query : String) -> (Model, Array[Effect]) {
  guard self.dialog is Palette(..) else { (self, []) }
  self.select(query, self.first_result(query))
}

///|
/// Selects the next result, or the one before. The list goes around.
fn Model::move_selection(
  self : Model,
  direction : Direction,
) -> (Model, Array[Effect]) {
  guard self.dialog is Palette(query~, selected=Some(selected)) else {
    (self, [])
  }
  let ids = self.results(query).map(Action::id)
  guard ids.search(selected) is Some(at) else { (self, []) }
  let next = match direction {
    Down => at + 1
    Up => at + ids.length() - 1
  }
  self.select(query, Some(ids[next % ids.length()]))
}

///|
/// Selects the result below the pointer. It is visible, so the list does not scroll.
fn Model::point_at(self : Model, id : ActionId) -> (Model, Array[Effect]) {
  guard self.dialog is Palette(query~, ..) else { (self, []) }
  guard self.results(query).any(action => action.id() == id) else { (self, []) }
  ({ ..self, dialog: Palette(query~, selected=Some(id)), }, [])
}

///|
/// Runs the selected action. `seen` has the actions of the page when the user pressed
/// Enter. If a change that is not from the user came after them, then the selection can
/// be one that the user did not see. Nothing runs, and the user presses Enter again.
///
/// The text and the arrow keys are from the user, so the page can be older than them.
fn Model::run_selection(
  self : Model,
  seen : ReadOnlyArray[Action],
) -> (Model, Array[Effect]) {
  guard self.dialog is Palette(selected=Some(selected), ..) else { (self, []) }
  let actions = actions(self)
  guard look_same(actions, seen) else { (self, []) }
  guard actions.iter().find_first(action => action.id() == selected)
    is Some(action) else {
    (self, [])
  }
  self.choose(action)
}

///|
/// Keeps the selection of the open palette when the user sees a change of its actions.
/// If the selected action is no result now, then the first result is selected.
fn Model::keep_selection(
  self : Model,
  before~ : Model,
) -> (Model, Array[Effect]) {
  guard before.dialog is Palette(..) &&
    self.dialog is Palette(query~, selected~) &&
    !look_same(actions(before), actions(self)) else {
    (self, [])
  }
  if self.results(query).any(action => Some(action.id()) == selected) {
    // The action can have a different place now.
    self.select(query, selected)
  } else {
    self.select(query, self.first_result(query))
  }
}
