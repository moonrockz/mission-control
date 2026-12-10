// The folder of parked runs on Home and in Delivery (design RUN-6, spec
// "Folder of parked runs" to "Kept choice of the folder"). The server parks
// the runs. The page only shows them in one folder, closed by default.

///|
/// Whether the folder of parked runs is open. One choice serves Home and
/// Delivery, and the browser keeps it.
#derive(Eq, Debug)
pub(all) enum ParkedFolder {
  FolderClosed
  FolderOpen
}

///|
pub extend ParkedFolder with Eq::{equal, not_equal}

///|
pub extend ParkedFolder with @debug.Debug::{to_repr}

///|
/// The key of the choice in the storage of the browser.
pub let parked_folder_key : String = "mission-control-parked-folder"

///|
/// The choice from the text that the browser kept. Each text other than
/// `open`, also the empty text of a browser that kept nothing, is closed.
pub fn ParkedFolder::of_stored(text : String) -> ParkedFolder {
  if text == "open" {
    FolderOpen
  } else {
    FolderClosed
  }
}

///|
/// The text that the browser keeps.
pub fn ParkedFolder::stored(self : ParkedFolder) -> String {
  match self {
    FolderOpen => "open"
    FolderClosed => "closed"
  }
}

///|
/// The other state: a click, `Enter` or `Space` on the folder gives it.
pub fn ParkedFolder::other(self : ParkedFolder) -> ParkedFolder {
  match self {
    FolderOpen => FolderClosed
    FolderClosed => FolderOpen
  }
}

///|
/// The value of `aria-expanded` of the folder button.
pub fn ParkedFolder::expanded(self : ParkedFolder) -> String {
  match self {
    FolderOpen => "true"
    FolderClosed => "false"
  }
}

///|
/// The label of the folder, such as `Parked (24)`.
pub fn parked_folder_label(count : Int32) -> String {
  "Parked (\{count})"
}

///|
/// The reason of a parked run as people read it: `merged #96` or `idle`.
pub fn parked_reason_text(reason : @app.ParkedReason) -> String {
  match reason {
    Merged(number) => "merged \{number}"
    Idle => "idle"
  }
}

///|
/// The second line of a parked run: its branch, or that it is a change on the
/// base.
pub fn parked_place_text(parked : @app.ParkedRun) -> String {
  match parked.subject {
    Branch(branch) => branch.to_string()
    BaseChange(_) => "Change on the base"
  }
}

///|
/// A parked run of a project on Home, with the time of the reply that gave
/// it.
#derive(Eq, Debug)
pub struct HomeParkedRun {
  project : @app.Project
  parked : @app.ParkedRun
  /// The time of the reply. The age of the last commit is counted to it.
  at : @app.UnixMillis
}

///|
pub extend HomeParkedRun with Eq::{equal, not_equal}

///|
pub extend HomeParkedRun with @debug.Debug::{to_repr}

///|
/// The model after the user opened or closed the folder. The browser keeps
/// the choice for its next page.
fn Model::set_parked_folder(
  self : Model,
  state : ParkedFolder,
) -> (Model, Array[Effect]) {
  guard state != self.parked_folder else { (self, []) }
  ({ ..self, parked_folder: state, }, [StoreParkedFolder(state)])
}
