///|
/// The work surface to restore when the reader closes.
#derive(Eq, Debug)
pub(all) enum WorkLayout {
  Workspace
  Zen
}

///|
/// Reading cannot nest inside another reading session.
#derive(Eq, Debug)
pub(all) enum FocusMode {
  Work(WorkLayout)
  Reading(WorkLayout)
}

///|
pub extend FocusMode with Eq::{equal, not_equal}

///|
pub extend FocusMode with @debug.Debug::{to_repr}

///|
/// Layout attribute used by the shell.
pub fn FocusMode::name(self : FocusMode) -> String {
  match self {
    Work(Workspace) => "workspace"
    Work(Zen) => "zen"
    Reading(_) => "reading"
  }
}

///|
/// Reading measure in average characters.
#derive(Eq, Debug)
pub(all) enum Measure {
  Narrow
  Medium
  Wide
}

///|
/// Changes to the reader presentation only.
#derive(Eq, Debug)
pub(all) enum FocusAction {
  EnterZen
  EnterReading
  Leave
  Larger
  Smaller
  Typeface(serif~ : Bool)
  Width(Measure)
  ResetText
}

///|
/// Typography retained while moving between documents.
#derive(Eq, Debug)
pub struct ReadingStyle {
  size : Int32
  serif : Bool
  width : Measure
}

///|
fn ReadingStyle::initial() -> ReadingStyle {
  { size: 18, serif: true, width: Medium, }
}

///|
/// Identity used to restore scroll only on the same document.
pub fn Model::reader_key(self : Model) -> String {
  self.cached_reading.map(doc => doc.doc_key).unwrap_or("")
}

///|
/// Only an open document on the active work surface can enter Reading.
pub fn Model::can_read(self : Model) -> Bool {
  self.shows_perspective() &&
  self.cached_reading is Some(_) &&
  self.resolved_reader_doc() is Some(_) &&
  (self.focus_mode is Reading(_) || self.review_files.attachment is None)
}

///|
fn Model::change_focus(
  self : Model,
  action : FocusAction,
) -> (Model, Array[Effect]) {
  let style = self.reading_style
  match (self.focus_mode, action) {
    (Work(Workspace), EnterZen) => ({ ..self, focus_mode: Work(Zen), }, [])
    (Work(layout), EnterReading) if self.can_read() =>
      ({ ..self, focus_mode: Reading(layout), }, [])
    (Reading(layout), Leave) => {
      let next = { ..self, focus_mode: Work(layout), }
      next.stop_narration()
    }
    (Work(Zen), Leave) => ({ ..self, focus_mode: Work(Workspace), }, [])
    (Reading(_), adjust) => {
      let reading_style = match adjust {
        Larger if style.size < 24 => { ..style, size: style.size + 1, }
        Smaller if style.size > 15 => { ..style, size: style.size - 1, }
        Width(width) => { ..style, width, }
        Typeface(serif~) => { ..style, serif, }
        ResetText => ReadingStyle::initial()
        _ => style
      }
      ({ ..self, reading_style, }, [])
    }
    _ => (self, [])
  }
}
