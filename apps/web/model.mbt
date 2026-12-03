// The state of the UI and its rules. `step` is pure: it gives the next model and the
// effects. `update` makes a Rabbita command of each effect.

///|
/// The dialog that is open. Two dialogs are never open at the same time.
#derive(Eq, Debug)
pub(all) enum Dialog {
  NoDialog
  /// The field for the path of a new project. `path` is the text of the user, and
  /// only the server knows its rules. `error` is the message for the last try.
  /// `busy` is true while the server has the path.
  AddDialog(path~ : String, error~ : String?, busy~ : Bool)
  /// The question before Mission Control stops.
  ConfirmStop
}

///|
pub extend Dialog with Eq::{equal, not_equal}

///|
pub extend Dialog with @debug.Debug::{to_repr}

///|
/// The dialog that adds a project, with an empty field.
pub fn Dialog::add() -> Dialog {
  AddDialog(path="", error=None, busy=false)
}

///|
/// The ID of the element of the dialog that adds a project.
let add_dialog_id : String = "add-project-dialog"

///|
/// The ID of the element of the dialog that asks before a stop.
let stop_dialog_id : String = "stop-dialog"

///|
/// The ID of the element of the dialog.
fn Dialog::element_id(self : Dialog) -> String? {
  match self {
    NoDialog => None
    AddDialog(..) => Some(add_dialog_id)
    ConfirmStop => Some(stop_dialog_id)
  }
}

///|
/// The state of one view.
#derive(Eq, Debug)
pub struct Model {
  connection : ConnectionState
  surface : @app.Surface
  /// What the server tells about itself, after the first connection.
  info : @app.AppInfo?
  /// The list of the server, or `None` before the first one. It stays while the
  /// connection is lost.
  projects : ReadOnlyArray[@app.Project]?
  /// The project in the address of the page. The list can be without it: see
  /// `Model::open_project`.
  open : @app.ProjectId?
  dialog : Dialog
  /// A failure that has no other place, as text for the user.
  notice : String?
}

///|
pub extend Model with Eq::{equal, not_equal}

///|
pub extend Model with @debug.Debug::{to_repr}

///|
/// The state of a view before its first connection.
pub fn Model::Model(surface~ : @app.Surface) -> Model {
  {
    connection: Connecting,
    surface,
    info: None,
    projects: None,
    open: None,
    dialog: NoDialog,
    notice: None,
  }
}

///|
/// The details of a project, or `None` when the list does not have it.
fn Model::find(self : Model, id : @app.ProjectId) -> @app.Project? {
  self.projects.bind(projects => {
    projects.iter().find_first(project => project.id == id)
  })
}

///|
/// The open project, or `None` when no project is open or the list does not have it.
pub fn Model::open_project(self : Model) -> @app.Project? {
  self.open.bind(id => self.find(id))
}

///|
/// The name of the instance, if it is not `stable`.
pub fn Model::other_instance(self : Model) -> String? {
  guard self.info is Some({ instance, .. }) else { None }
  guard instance != @app.InstanceName::of_channel(Stable) else { None }
  Some(instance.to_string())
}

///|
/// The title of the page.
pub fn Model::page_title(self : Model) -> String {
  match self.other_instance() {
    Some(name) => "Mission Control (\{name})"
    None => "Mission Control"
  }
}

///|
/// The view ended: it does not connect again, and its state does not change.
pub fn Model::is_over(self : Model) -> Bool {
  self.connection is (Restarted | Stopped)
}

///|
/// The part of an address before the ID of a project.
let project_hash : String = "#/projects/"

///|
/// The project in the fragment of an address, such as `#/projects/3`. Each other text
/// gives `None`, because a user can type an address.
pub fn project_of_hash(hash : String) -> @app.ProjectId? {
  guard hash.strip_prefix(project_hash) is Some(number) else { None }
  let id = @app.ProjectId::ProjectId(@string.parse_int(number)) catch {
    _ => return None
  }
  // `+3` and `03` are also numbers, but a project has one address.
  guard hash_of_project(Some(id)) == hash else { None }
  Some(id)
}

///|
/// The fragment of the address of a project, or of no project.
pub fn hash_of_project(project : @app.ProjectId?) -> String {
  match project {
    Some(id) => "\{project_hash}\{id.to_int()}"
    None => "#/"
  }
}

///|
/// What happens to a view.
pub(all) enum Msg {
  ConnectionChanged(ConnectionState)
  /// The view cannot try to connect. The text is for the user.
  ConnectionFailed(String)
  InfoRead(@app.AppInfo)
  /// The server gave its list, as a reply or as an event.
  ProjectsListed(ReadOnlyArray[@app.Project])
  /// A program asks the views of one kind to show a project.
  ProjectShown(@app.ShownProject)
  /// The server stops.
  AppStopping
  /// The address of the page changed, also because the view changed it.
  HashChanged(@app.ProjectId?)
  /// The user opens a project of the list.
  ProjectOpened(@app.ProjectId)
  /// Opens a dialog. This does nothing while another dialog is open.
  OpenDialog(Dialog)
  /// Closes the dialog that is open.
  CloseDialog
  /// The user changed the text of the path.
  PathTyped(String)
  /// The user sends the path to the server.
  AddSubmitted
  /// The server has the project of this path.
  ProjectAdded(path~ : String, @app.Project)
  /// The server did not add this path.
  AddFailed(path~ : String, @proton_client.ClientFailure)
  /// The user removes a project from the list.
  RemoveProject(@app.ProjectId)
  ProjectRemoved(@app.ProjectId)
  RemoveFailed(@app.ProjectId, @proton_client.ClientFailure)
  /// The user confirms in the dialog `ConfirmStop`.
  StopConfirmed
  /// A call or an event failed, and the user did not wait for it.
  CallFailed(@proton_client.ClientFailure)
  /// The user closes the notice.
  NoticeDismissed
}

///|
/// A call of the server.
#derive(Eq, Debug)
priv enum ServerCall {
  ReadInfo
  ReadProjects
  Add(String)
  /// Records that the user opens the project.
  RecordOpen(@app.ProjectId)
  Remove(@app.ProjectId)
  Stop
}

///|
/// What a step asks of the server and of the page.
// Only the tests compare effects and write them as text.
#warnings("-unused_value")
#derive(Eq, Debug)
priv enum Effect {
  Call(ServerCall)
  /// The IDs are the ones of `Dialog::element_id`.
  ShowDialog(String)
  HideDialog(String)
  /// Sets the address. The browser can go back to the old one.
  PushHash(@app.ProjectId?)
  /// Sets the address. The browser cannot go back to the old one.
  ReplaceHash(@app.ProjectId?)
  SetTitle(String)
}

///|
/// Sends the call, and gives its answer as a message.
fn ServerCall::start(
  self : ServerCall,
  client : @proton_client.Client,
  send : (Msg) -> Unit,
) -> Unit {
  let failed = error => send(CallFailed(error))
  // The view never takes a call back, so it does not need the function that does.
  let _ = match self {
    ReadInfo =>
      client.invoke_with_callbacks(
        @app.app_info,
        @proton_contract.EmptyRequest::{ },
        info => send(InfoRead(info)),
        failed,
      )
    ReadProjects =>
      client.invoke_with_callbacks(
        @app.list_projects,
        @proton_contract.EmptyRequest::{ },
        projects => send(ProjectsListed(ReadOnlyArray::from_array(projects))),
        failed,
      )
    Add(path) =>
      client.invoke_with_callbacks(
        @app.add_project,
        { path, },
        added => send(ProjectAdded(path~, added.project)),
        error => send(AddFailed(path~, error)),
      )
    RecordOpen(id) =>
      client.invoke_with_callbacks(
        @app.open_project,
        id,
        // The event `projects_changed` has the new details.
        _ => (),
        failed,
      )
    Remove(id) =>
      client.invoke_with_callbacks(
        @app.remove_project,
        id,
        _ => send(ProjectRemoved(id)),
        error => send(RemoveFailed(id, error)),
      )
    Stop =>
      client.invoke_with_callbacks(
        @app.stop_app,
        @proton_contract.EmptyRequest::{ },
        _ => send(AppStopping),
        failed,
      )
  }
}

///|
/// The text of a failure for the user. The server writes the text of a refusal.
fn failure_text(failure : @proton_client.ClientFailure) -> String {
  match failure {
    RemoteFailure(message~, ..) => message
    TransportFailure(message~) => "No answer from Mission Control: \{message}"
    InvalidContract(message~)
    | ResponseDecode(message~)
    | EventDecode(message~) =>
      "Mission Control sent data that this page does not know: \{message}"
    BridgeUnavailable | RequestCancelled as other => other.message()
  }
}

///|
/// Opens a project and sets the address of the page.
fn Model::show(
  self : Model,
  id : @app.ProjectId,
  record~ : Bool,
) -> (Model, Array[Effect]) {
  guard self.open != Some(id) else { (self, []) }
  let effects : Array[Effect] = [PushHash(Some(id))]
  if record {
    effects.append(self.record_open(id))
  }
  ({ ..self, open: Some(id), }, effects)
}

///|
/// Records the open of a project, if the server can do it now.
fn Model::record_open(self : Model, id : @app.ProjectId) -> Array[Effect] {
  if self.connection is Connected && self.find(id) is Some(_) {
    [Call(RecordOpen(id))]
  } else {
    []
  }
}

///|
/// The model with no dialog.
fn Model::close_dialog(self : Model) -> (Model, Array[Effect]) {
  match self.dialog.element_id() {
    Some(element) => ({ ..self, dialog: NoDialog, }, [HideDialog(element)])
    None => (self, [])
  }
}

///|
/// The model of a view that ended.
fn Model::end(
  self : Model,
  connection : ConnectionState,
) -> (Model, Array[Effect]) {
  let (model, effects) = self.close_dialog()
  ({ ..model, connection, notice: None, }, effects)
}

///|
/// The model that shows a failure. The status bar shows a lost connection, so a
/// failure that comes from the loss has no text.
fn Model::show_failure(
  self : Model,
  failure : @proton_client.ClientFailure,
) -> Model {
  guard self.connection is Connected else { self }
  { ..self, notice: Some(failure_text(failure)), }
}

///|
/// The model after a message, and what the step asks of the server and the page.
fn step(model : Model, msg : Msg) -> (Model, Array[Effect]) {
  guard !model.is_over() else { (model, []) }
  match msg {
    ConnectionChanged(Connected) =>
      (
        { ..model, connection: Connected, },
        [Call(ReadInfo), Call(ReadProjects)],
      )
    ConnectionChanged(Restarted | Stopped as state) => model.end(state)
    ConnectionChanged(Connecting | Reconnecting as connection) =>
      ({ ..model, connection, }, [])
    ConnectionFailed(text) => ({ ..model, notice: Some(text), }, [])
    AppStopping => model.end(Stopped)
    InfoRead(info) => {
      let model = { ..model, info: Some(info), }
      (model, [SetTitle(model.page_title())])
    }
    ProjectsListed(projects) => ({ ..model, projects: Some(projects), }, [])
    ProjectShown({ project, surface, }) =>
      if surface == model.surface {
        // The program that asks for it also records it.
        model.show(project, record=false)
      } else {
        (model, [])
      }
    HashChanged(open) => {
      guard open != model.open else { (model, []) }
      let effects = match open {
        Some(id) => model.record_open(id)
        None => []
      }
      ({ ..model, open, }, effects)
    }
    ProjectOpened(id) => model.show(id, record=true)
    OpenDialog(dialog) =>
      match (model.dialog, dialog.element_id()) {
        (NoDialog, Some(element)) =>
          ({ ..model, dialog, notice: None, }, [ShowDialog(element)])
        _ => (model, [])
      }
    CloseDialog => model.close_dialog()
    PathTyped(path) =>
      match model.dialog {
        AddDialog(busy=false, ..) =>
          ({ ..model, dialog: AddDialog(path~, error=None, busy=false), }, [])
        _ => (model, [])
      }
    AddSubmitted =>
      match model.dialog {
        AddDialog(path~, busy=false, ..) if !path.trim().is_empty() =>
          (
            { ..model, dialog: AddDialog(path~, error=None, busy=true), },
            [Call(Add(path))],
          )
        _ => (model, [])
      }
    ProjectAdded(path~, project) =>
      if model.waits_for(path) {
        let (closed, hide) = model.close_dialog()
        let (shown, show) = closed
          .with_project(project)
          .show(project.id, record=true)
        (shown, hide + show)
      } else {
        // The user closed the dialog. The event `projects_changed` has the project.
        (model, [])
      }
    AddFailed(path~, failure) =>
      if model.waits_for(path) {
        let error = Some(failure_text(failure))
        ({ ..model, dialog: AddDialog(path~, error~, busy=false), }, [])
      } else {
        (model, [])
      }
    RemoveProject(id) => ({ ..model, notice: None, }, [Call(Remove(id))])
    ProjectRemoved(id) => {
      let projects = model.projects.map(projects => {
        projects.filter(project => project.id != id)
      })
      if model.open == Some(id) {
        ({ ..model, projects, open: None, }, [ReplaceHash(None)])
      } else {
        ({ ..model, projects, }, [])
      }
    }
    RemoveFailed(id, failure) =>
      // Without the project, another call or another view removed it.
      if model.find(id) is Some(_) {
        (model.show_failure(failure), [])
      } else {
        (model, [])
      }
    StopConfirmed =>
      if model.dialog is ConfirmStop {
        let (model, effects) = model.close_dialog()
        (model, [..effects, Call(Stop)])
      } else {
        (model, [])
      }
    CallFailed(failure) => (model.show_failure(failure), [])
    NoticeDismissed => ({ ..model, notice: None, }, [])
  }
}

///|
/// The dialog waits for the answer of the server for this path.
fn Model::waits_for(self : Model, path : String) -> Bool {
  self.dialog is AddDialog(path=sent, busy=true, ..) && sent == path
}

///|
/// The model with these details of a project. A new project is the last one, as in the
/// list of the server.
fn Model::with_project(self : Model, project : @app.Project) -> Model {
  let projects = self.projects.unwrap_or([])
  let projects = if self.find(project.id) is Some(_) {
    projects.map(other => if other.id == project.id { project } else { other })
  } else {
    ReadOnlyArray::from_array([..projects, project])
  }
  { ..self, projects: Some(projects), }
}

///|
/// The command that does an effect.
fn Effect::command(
  self : Effect,
  emit : @cmd.Emit[Msg],
  client : @proton_client.Client,
) -> @cmd.Cmd {
  match self {
    Call(call) =>
      @cmd.custom_cmd(scheduler => {
        call.start(client, msg => scheduler.add(emit(msg)))
      })
    ShowDialog(element) => @dialog.show(element)
    HideDialog(element) => @dialog.close(element)
    PushHash(project) => @nav.push_url(hash_of_project(project))
    ReplaceHash(project) => @nav.replace_url(hash_of_project(project))
    SetTitle(title) => @cmd.custom_cmd(_ => set_title(title))
  }
}

///|
extern "js" fn set_title(title : String) -> Unit =
  #| (title) => { document.title = title; }

///|
/// The model after a message, and the command that does the rest. `client` calls the
/// server.
pub fn update(
  model : Model,
  msg : Msg,
  emit : @cmd.Emit[Msg],
  client : @proton_client.Client,
) -> (Model, @cmd.Cmd) {
  let (next, effects) = step(model, msg)
  (next, @cmd.batch(effects.map(effect => effect.command(emit, client))))
}
