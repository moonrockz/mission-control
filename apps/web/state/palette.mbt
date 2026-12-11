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
/// Parsed Command Palette input mode.
#derive(Eq, Debug)
pub(all) enum PaletteMode {
  /// No mode prefix: searches projects, workspaces, and categorized commands.
  Unified
  /// Leading `>`: searches commands only (excludes projects and workspaces).
  CommandsOnly
  /// Leading `<Category>:` (with or without leading `>`): restricts to one command category.
  CategoryFilter(ActionCategory)
  /// Leading `@`: searches live Data Dictionary concepts & symbols.
  SymbolsMode
  /// Leading `#`: searches live OpenSpec specifications & Knowledge Base documents.
  DocumentsMode
}

///|
pub extend PaletteMode with Eq::{equal, not_equal}

///|
pub extend PaletteMode with @debug.Debug::{to_repr}

///|
/// Pure parsed representation of a raw Command Palette query string.
#derive(Eq, Debug)
pub(all) struct PaletteQuery {
  mode : PaletteMode
  term : String
}

///|
pub extend PaletteQuery with Eq::{equal, not_equal}

///|
pub extend PaletteQuery with @debug.Debug::{to_repr}

///|
fn parse_category_prefix(text : String) -> (ActionCategory, String)? {
  match text.find(":") {
    None => None
    Some(idx) => {
      let head = text[:idx].to_owned()
      match ActionCategory::of_name(head) {
        Some(cat) => Some((cat, text[idx + 1:].trim().to_owned()))
        None => None
      }
    }
  }
}

///|
/// Parses a raw palette query into a typed `PaletteMode` and normalized search term.
pub fn PaletteQuery::parse(raw : String) -> PaletteQuery {
  let trimmed = raw.trim_start().to_owned()
  if trimmed.has_prefix(">") {
    let rest = trimmed[1:].trim_start().to_owned()
    match parse_category_prefix(rest) {
      Some((cat, term)) => { mode: CategoryFilter(cat), term, }
      None => { mode: CommandsOnly, term: rest.trim().to_owned(), }
    }
  } else if trimmed.has_prefix("@") {
    { mode: SymbolsMode, term: trimmed[1:].trim().to_owned(), }
  } else if trimmed.has_prefix("#") {
    { mode: DocumentsMode, term: trimmed[1:].trim().to_owned(), }
  } else {
    match parse_category_prefix(trimmed) {
      Some((cat, term)) => { mode: CategoryFilter(cat), term, }
      None => { mode: Unified, term: raw, }
    }
  }
}

///|
/// Projects live Data Dictionary concepts in the active workspace into `@` symbol entries.
fn Model::symbol_actions(self : Model) -> Array[Action] {
  let items : Array[Action] = []
  let show_intrinsic = self.show_intrinsic_concepts()
  if self.active_live_dictionary() is Some(dict) {
    for concept in dict.concepts {
      if !show_intrinsic && concept.origin == Intrinsic {
        continue
      }
      let kind = match concept.kind {
        Class => "Class"
        Property => "Property"
        Concept => "Concept"
      }
      items.push(JumpToSymbol(iri=concept.iri, label=concept.pref_label, kind~))
    }
  }
  items
}

///|
/// Projects the live current requirements specifications and Knowledge Base documents into `#` entries.
fn Model::document_actions(self : Model) -> Array[Action] {
  let items : Array[Action] = []
  if self.active_live_intent() is Some(intent) {
    for i in 0..<intent.specs.length() {
      let spec = intent.specs[i]
      items.push(JumpToSpec(index=i, title=spec.title, path=spec.path))
    }
  }
  if self.active_live_knowledge() is Some(kb) {
    for doc in kb.documents {
      items.push(
        JumpToKbDoc(doc_id=doc.id, title=doc.title, path=doc.bundle_path),
      )
    }
  }
  items
}

///|
fn action_matches(action : Action, term : String) -> Bool {
  let words = action.search_words()
  let extra : Array[String] = [action.title(), action.palette_title(), ..words]
  finds(term, action.display_title(), extra)
}

///|
fn filter_actions(
  all : ReadOnlyArray[Action],
  parsed : PaletteQuery,
) -> Array[Action] {
  match parsed.mode {
    Unified =>
      all
      .iter()
      .filter(action => action_matches(action, parsed.term))
      .to_array()
    CommandsOnly =>
      all
      .iter()
      .filter(action => {
        action.group() == Commands && action_matches(action, parsed.term)
      })
      .to_array()
    CategoryFilter(cat) =>
      all
      .iter()
      .filter(action => {
        action.category() == Some(cat) && action_matches(action, parsed.term)
      })
      .to_array()
    SymbolsMode | DocumentsMode => []
  }
}

///|
/// The actions that the text of the user finds, in the order of the list.
pub fn Model::results(self : Model, query : String) -> Array[Action] {
  let parsed = PaletteQuery::parse(query)
  match parsed.mode {
    Unified | CommandsOnly | CategoryFilter(_) =>
      filter_actions(actions(self), parsed)
    SymbolsMode =>
      self
      .symbol_actions()
      .iter()
      .filter(action => action_matches(action, parsed.term))
      .to_array()
    DocumentsMode =>
      self
      .document_actions()
      .iter()
      .filter(action => action_matches(action, parsed.term))
      .to_array()
  }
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
  guard self.dialog is Palette(query~, selected=Some(selected)) else {
    (self, [])
  }
  let parsed = PaletteQuery::parse(query)
  match parsed.mode {
    SymbolsMode | DocumentsMode => {
      let current = self.results(query)
      guard current.iter().find_first(action => action.id() == selected)
        is Some(action) else {
        (self, [])
      }
      self.choose(action)
    }
    Unified | CommandsOnly | CategoryFilter(_) => {
      // Compare the filtered results for the current query rather than the
      // full unfiltered action list so an unrelated background action (such as
      // `RefreshProblems` appearing when workspaces finish loading) never
      // discards Enter on an unchanged visible selection.
      let current = filter_actions(actions(self), parsed)
      let shown = filter_actions(seen, parsed)
      guard look_same(
        ReadOnlyArray::from_array(current),
        ReadOnlyArray::from_array(shown),
      ) else {
        (self, [])
      }
      guard current.iter().find_first(action => action.id() == selected)
        is Some(action) else {
        (self, [])
      }
      self.choose(action)
    }
  }
}

///|
/// Keeps the selection of the open palette when the user sees a change of its actions.
/// If the selected action is no result now, then the first result is selected.
fn Model::keep_selection(
  self : Model,
  before~ : Model,
) -> (Model, Array[Effect]) {
  guard before.dialog is Palette(..) &&
    self.dialog is Palette(query~, selected~) else {
    return (self, [])
  }
  let prev_results = before.results(query)
  let next_results = self.results(query)
  guard !look_same(
    ReadOnlyArray::from_array(prev_results),
    ReadOnlyArray::from_array(next_results),
  ) else {
    (self, [])
  }
  if next_results.any(action => Some(action.id()) == selected) {
    // The action can have a different place now.
    self.select(query, selected)
  } else {
    self.select(query, self.first_result(query))
  }
}
