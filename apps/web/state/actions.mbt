// What a user can do in the UI. The controls on the screen, the command palette and
// `step` use this one list (design UI-2).

///|
/// An operation of the user.
#derive(Eq, Debug)
pub(all) enum Action {
  OpenProject(@app.Project)
  /// Switches to a peer workspace of an open project.
  OpenWorkspace(@app.Project, @app.Workspace)
  /// Opens the dialog that asks for the path.
  AddProject
  RemoveProject(@app.Project)
  /// Switches the active workspace perspective.
  SetPerspective(Perspective)
  /// Moves one step backward in shell navigation history.
  NavigateBack
  /// Moves one step forward in shell navigation history.
  NavigateForward
  /// Opens the full-page Settings overlay.
  OpenSettings
  /// Gives the primary sidebar this state.
  SetPrimarySidebar(PrimarySidebar)
  /// Opens the dialog that asks before the stop.
  StopApp
}

///|
pub extend Action with Eq::{equal, not_equal}

///|
pub extend Action with @debug.Debug::{to_repr}

///|
/// What an action is, without the details that can change. Two projects can have the
/// same name, and a project can get a different place in the list.
#derive(Eq, Debug)
pub(all) enum ActionId {
  OpenId(@app.ProjectId)
  OpenWorkspaceId(@app.ProjectId, @app.WorkspaceId)
  AddId
  RemoveId(@app.ProjectId)
  PerspectiveId(Perspective)
  NavigateBackId
  NavigateForwardId
  SettingsId
  PrimarySidebarId
  StopId
}

///|
pub extend ActionId with Eq::{equal, not_equal}

///|
pub extend ActionId with @debug.Debug::{to_repr}

///|
/// Returns the stable identity of an action independent of mutable project fields.
pub fn Action::id(self : Action) -> ActionId {
  match self {
    OpenProject(project) => OpenId(project.id)
    OpenWorkspace(project, workspace) =>
      OpenWorkspaceId(project.id, workspace.id)
    AddProject => AddId
    RemoveProject(project) => RemoveId(project.id)
    SetPerspective(perspective) => PerspectiveId(perspective)
    NavigateBack => NavigateBackId
    NavigateForward => NavigateForwardId
    OpenSettings => SettingsId
    SetPrimarySidebar(_) => PrimarySidebarId
    StopApp => StopId
  }
}

///|
/// What stays the same while an action is the same one, as the key of its element in
/// the page. A different action then gets a new element, also at the same place. If
/// that occurs between the press and the release of a button, then the browser gives no
/// click.
pub fn ActionId::key(self : ActionId) -> String {
  match self {
    OpenId(project) => "open-\{project.short_id()}"
    OpenWorkspaceId(project, workspace) =>
      "open-ws-\{project.short_id()}-\{workspace.short_id()}"
    AddId => "add"
    RemoveId(project) => "remove-\{project.short_id()}"
    PerspectiveId(Plan) => "perspective-plan"
    PerspectiveId(Build) => "perspective-build"
    PerspectiveId(Review) => "perspective-review"
    PerspectiveId(Knowledge) => "perspective-knowledge"
    NavigateBackId => "nav-back"
    NavigateForwardId => "nav-forward"
    SettingsId => "settings"
    PrimarySidebarId => "primary-sidebar"
    StopId => "stop"
  }
}

///|
/// The user sees the same actions in both lists. The server changes the time when a
/// project or workspace opens, but the page does not show it and no action uses it.
fn look_same(
  one : ReadOnlyArray[Action],
  other : ReadOnlyArray[Action],
) -> Bool {
  let shown = (action : Action) => {
    match action {
      OpenProject(project) => OpenProject({ ..project, opened: None, })
      OpenWorkspace(project, workspace) =>
        OpenWorkspace({ ..project, opened: None, }, {
          ..workspace,
          opened: None,
        })
      RemoveProject(project) => RemoveProject({ ..project, opened: None, })
      AddProject
      | SetPerspective(_)
      | NavigateBack
      | NavigateForward
      | OpenSettings
      | SetPrimarySidebar(_)
      | StopApp => action
    }
  }
  one.map(shown) == other.map(shown)
}

///|
/// A group of actions in the command palette.
#derive(Eq, Debug)
pub(all) enum ActionGroup {
  Projects
  Workspaces
  Commands
}

///|
pub extend ActionGroup with Eq::{equal, not_equal}

///|
pub extend ActionGroup with @debug.Debug::{to_repr}

///|
/// Short display label for a workspace checkout position.
pub fn workspace_position_label(position : @app.Position) -> String {
  match position {
    Unversioned => "folder"
    Unborn(line~) => "\{line} (unborn)"
    OnLine(line~, ..) => line.to_string()
    Detached(revision~) => "detached \{revision.short()}"
  }
}

///|
/// The actions of a view, also the ones that are disabled now: each project in the
/// order of the list (with peer workspaces of an open multi-workspace project), and then
/// the commands. A small window has no primary sidebar.
pub fn actions(model : Model) -> ReadOnlyArray[Action] {
  let commands : Array[Action] = [AddProject]
  let workspace_actions : Array[Action] = []
  if model.open_project() is Some(project) {
    commands.push(RemoveProject(project))
    if model.has_perspectives() {
      commands.push(SetPerspective(Plan))
      commands.push(SetPerspective(Build))
      commands.push(SetPerspective(Review))
      commands.push(SetPerspective(Knowledge))
    }
    if model.open_workspaces() is Some(Ready(Populated(set))) &&
      set.length() > 1 {
      for ws in set.workspaces() {
        workspace_actions.push(OpenWorkspace(project, ws))
      }
    }
  }
  commands.push(NavigateBack)
  commands.push(NavigateForward)
  commands.push(OpenSettings)
  if model.window is Wide {
    commands.push(SetPrimarySidebar(model.primary_sidebar.other()))
  }
  commands.push(StopApp)
  let projects = model.projects.unwrap_or([])
  ReadOnlyArray::from_array(
    [
      ..projects.iter().map(project => OpenProject(project)),
      ..workspace_actions,
      ..commands,
    ],
  )
}

///|
/// The text of the action for the user.
pub fn Action::title(self : Action) -> String {
  match self {
    OpenProject(project) => project.title.to_string()
    OpenWorkspace(_, workspace) => workspace.name.to_string()
    AddProject => "Add project…"
    RemoveProject(_) => "Remove project from list"
    SetPerspective(Plan) => "Switch to Plan"
    SetPerspective(Build) => "Switch to Build"
    SetPerspective(Review) => "Switch to Review"
    SetPerspective(Knowledge) => "Switch to Knowledge"
    NavigateBack => "Navigate Back"
    NavigateForward => "Navigate Forward"
    OpenSettings => "Open Settings"
    SetPrimarySidebar(Hidden) => "Hide primary sidebar"
    SetPrimarySidebar(Shown) => "Show primary sidebar"
    StopApp => "Stop Mission Control"
  }
}

///|
/// Returns the command palette section group that contains this action.
pub fn Action::group(self : Action) -> ActionGroup {
  match self {
    OpenProject(_) => Projects
    OpenWorkspace(_, _) => Workspaces
    AddProject
    | RemoveProject(_)
    | SetPerspective(_)
    | NavigateBack
    | NavigateForward
    | OpenSettings
    | SetPrimarySidebar(_)
    | StopApp => Commands
  }
}

///|
/// Words that find the action in the command palette, and that its title does not have.
pub fn Action::search_words(self : Action) -> Array[String] {
  match self {
    OpenProject(project) => {
      let words = [project.name, project.path, project.id.short_id()]
      if project.caption is Some(caption) {
        words.push(caption.to_string())
      }
      words
    }
    OpenWorkspace(project, workspace) =>
      [
        "workspace",
        project.title.to_string(),
        workspace.path,
        workspace_position_label(workspace.position),
        workspace.id.short_id(),
      ]
    AddProject => ["create", "new", "folder"]
    RemoveProject(project) =>
      [
        "delete",
        "forget",
        project.title.to_string(),
        project.name,
        project.path,
      ]
    SetPerspective(Plan) =>
      ["zen", "board", "kanban", "workflow", "perspective"]
    SetPerspective(Build) => ["linear", "pipeline", "delivery", "perspective"]
    SetPerspective(Review) =>
      ["read", "reader", "editorial", "docs", "perspective"]
    SetPerspective(Knowledge) =>
      [
        "dictionary", "rdf", "skos", "knowledge", "kb", "ontology", "perspective",
      ]
    NavigateBack => ["history", "previous", "back"]
    NavigateForward => ["history", "next", "forward"]
    OpenSettings => ["preferences", "workflow", "studio", "theme", "appearance"]
    SetPrimarySidebar(_) =>
      ["toggle", "collapse", "expand", "panel", "side bar"]
    StopApp => ["quit", "exit", "close"]
  }
}

///|
/// The user can do the action now. `step` ignores an action that is not enabled.
pub fn Action::enabled(self : Action, model : Model) -> Bool {
  match self {
    // The page has the list, so it can open a project or workspace by itself.
    OpenProject(_) | OpenWorkspace(_, _) => true
    SetPerspective(_) => model.has_perspectives()
    NavigateBack => model.history.can_go_back()
    NavigateForward => model.history.can_go_forward()
    OpenSettings => true
    SetPrimarySidebar(_) => model.window is Wide
    AddProject | RemoveProject(_) | StopApp => model.connection is Connected
  }
}

///|
/// The action has each word of the query in its title or in one of its search words.
/// The order of the words and their case make no difference.
pub fn finds(query : String, title : String, words : Array[String]) -> Bool {
  let texts = [title, ..words].map(lower_case)
  words_of(lower_case(query))
  .iter()
  .all(word => texts.iter().any(text => text.contains(word)))
}

///|
/// Pure Unicode lowercasing covering ASCII, Latin-1 Supplement, Latin Extended-A,
/// Greek, and Cyrillic letters without JS FFI.
fn lower_char(ch : Char) -> Char {
  let code = ch.to_int()
  let mapped = if code >= 0x41 && code <= 0x5A {
    code + 32
  } else if (code >= 0xC0 && code <= 0xD6) || (code >= 0xD8 && code <= 0xDE) {
    code + 32
  } else if code >= 0x100 && code <= 0x12E && code % 2 == 0 {
    code + 1
  } else if code >= 0x132 && code <= 0x136 && code % 2 == 0 {
    code + 1
  } else if code >= 0x139 && code <= 0x147 && code % 2 == 1 {
    code + 1
  } else if code >= 0x14A && code <= 0x176 && code % 2 == 0 {
    code + 1
  } else if code == 0x178 {
    0xFF
  } else if code >= 0x179 && code <= 0x17D && code % 2 == 1 {
    code + 1
  } else if (code >= 0x391 && code <= 0x3A1) || (code >= 0x3A3 && code <= 0x3AB) {
    code + 32
  } else if code >= 0x400 && code <= 0x40F {
    code + 0x50
  } else if code >= 0x410 && code <= 0x42F {
    code + 32
  } else {
    code
  }
  mapped.unsafe_to_char()
}

///|
/// Converts ASCII, Latin-1, Latin Extended-A, Greek, and Cyrillic letters to lowercase.
pub fn lower_case(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    buf.write_char(lower_char(ch))
  }
  buf.to_string()
}

///|
fn is_unicode_space(ch : Char) -> Bool {
  let code = ch.to_int()
  ch.is_whitespace() ||
  code == 0x00A0 ||
  code == 0x1680 ||
  (code >= 0x2000 && code <= 0x200A) ||
  code == 0x2028 ||
  code == 0x2029 ||
  code == 0x202F ||
  code == 0x205F ||
  code == 0x3000 ||
  code == 0xFEFF
}

///|
/// The words of a text, separated by any Unicode whitespace character.
fn words_of(text : String) -> Array[String] {
  let words : Array[String] = []
  let current = StringBuilder()
  for ch in text {
    if is_unicode_space(ch) {
      let word = current.to_string()
      if !word.is_empty() {
        words.push(word)
        current.reset()
      }
    } else {
      current.write_char(ch)
    }
  }
  let tail = current.to_string()
  if !tail.is_empty() {
    words.push(tail)
  }
  words
}
