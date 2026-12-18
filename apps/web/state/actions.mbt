// What a user can do in the UI. The controls on the screen, the command palette and
// `step` use this one list (design UI-2).

///|
/// VS Code-style category prefix displayed before each command in the Command Palette.
#derive(Eq, Debug)
pub(all) enum ActionCategory {
  Preferences
  View
  Navigation
  Workspace
  Agents
  Diagnostics
  App
}

///|
pub extend ActionCategory with Eq::{equal, not_equal}

///|
pub extend ActionCategory with @debug.Debug::{to_repr}

///|
/// All command categories in canonical display order.
pub fn ActionCategory::all() -> ReadOnlyArray[ActionCategory] {
  [Preferences, View, Navigation, Workspace, Agents, Diagnostics, App]
}

///|
/// Display name of a command category (without trailing colon).
pub fn ActionCategory::label(self : ActionCategory) -> String {
  match self {
    Preferences => "Preferences"
    View => "View"
    Navigation => "Navigation"
    Workspace => "Workspace"
    Agents => "Agents"
    Diagnostics => "Diagnostics"
    App => "App"
  }
}

///|
/// Category prefix with trailing colon (e.g. `"Preferences:"`).
pub fn ActionCategory::prefix(self : ActionCategory) -> String {
  "\{self.label()}:"
}

///|
/// Parses a case-insensitive category name before `:` into an `ActionCategory`.
pub fn ActionCategory::of_name(raw : String) -> ActionCategory? {
  match lower_case(raw.trim().to_owned()) {
    "preferences" | "pref" => Some(Preferences)
    "view" => Some(View)
    "navigation" | "nav" => Some(Navigation)
    "workspace" | "project" => Some(Workspace)
    "agents" | "agent" => Some(Agents)
    "diagnostics" | "diag" => Some(Diagnostics)
    "app" => Some(App)
    _ => None
  }
}

///|
/// An operation of the user.
#derive(Eq, Debug)
pub(all) enum Action {
  OpenProject(@app.Project)
  /// Switches to a peer workspace of an open project.
  OpenWorkspace(@app.Project, @app.Workspace)
  /// Opens a live Data Dictionary concept in Knowledge -> Data Dictionary (`@` mode).
  JumpToSymbol(iri~ : String, label~ : String, kind~ : String)
  /// Opens a live current requirements specification in Review (`#` mode).
  JumpToSpec(index~ : Int32, title~ : String, path~ : String)
  /// Opens a live Knowledge Base document in Knowledge (`#` mode).
  JumpToKbDoc(doc_id~ : String, title~ : String, path~ : String)
  /// Opens the dialog to create a new Git worktree workspace.
  AddWorkspaceAction(@app.Project)
  ForgetWorkspaceAction(@app.Project, @app.Workspace)
  DiscoverAction(@app.Project)
  CreateWorkspaceAction(@app.Project)
  /// Opens the dialog to rename a Git workspace's active branch.
  RenameWorkspaceAction(@app.Project, @app.Workspace)
  /// Opens the dialog to reset a Git workspace.
  ResetWorkspaceAction(@app.Project, @app.Workspace)
  /// Opens the dialog to delete a non-default Git workspace.
  DeleteWorkspaceAction(@app.Project, @app.Workspace)
  /// Opens the dialog that asks for the path.
  AddProject
  CaptureFeedback
  RemoveProject(@app.Project)
  /// Selects an item of the left strip, with or without an open project.
  SelectStripItem(StripItem)
  /// Switches the active workspace perspective.
  SetPerspective(Perspective)
  /// Opens the Knowledge perspective directly on a specific sub-view.
  SetKnowledgeView(KnowledgeView)
  /// Switches the active Today role perspective on Home while preserving focused work.
  SetHomePersona(HomePersona)
  /// Switches the active Home sub-view (`Today` or `My reviews`).
  SetHomeView(HomeView)
  /// Switches the active Products view mode (`Catalog` or `Capabilities`).
  SetProductsMode(ProductsMode)
  /// Moves one step backward in shell navigation history.
  NavigateBack
  /// Moves one step forward in shell navigation history.
  NavigateForward
  /// Opens the full-page Settings overlay.
  OpenSettings
  /// Opens a multi-scope TOML/YAML configuration editor directly on the Main Canvas.
  OpenConfigEditor(@app.ConfigFileScope)
  /// Shows the diagnostics tab of the bottom drawer that the user selected
  /// last (`true`), or closes the drawer (`false`).
  ToggleDiagnostics(Bool)
  /// Shows the `Problems` tab of the bottom drawer (`true`), or closes the
  /// drawer (`false`).
  ToggleProblems(Bool)
  /// Selects the next matching problem and opens its document or its view.
  GoToNextProblem
  /// Selects the previous matching problem and opens its document or its view.
  GoToPreviousProblem
  /// Reads the problems of the open workspace again.
  RefreshProblems
  /// Idempotently opens and focuses the AI Agent Sessions drawer (Command Palette).
  OpenAgentSessions
  /// Opens the AI Agent Sessions drawer in composer mode pre-bound to the active target.
  EnlistAgent
  /// Toggles the AI Agent Sessions drawer open or closed (top-bar toolbar button).
  ToggleAgentDrawer
  /// Opens the AI Agent Sessions composer bound to one writable in-tree workspace document.
  EnlistDocument(
    workspace_id~ : String,
    path~ : String,
    label~ : String,
    trigger_id~ : String?,
  )
  /// Opens the AI Agent Sessions composer bound to one exact server-resolvable `FindingRef`.
  EnlistFinding(
    workspace_id~ : String,
    document_path~ : String,
    document_fingerprint~ : String,
    rule_id~ : String,
    part_id_or_ordinal~ : String,
    occurrence_index~ : Int32,
    label~ : String,
    trigger_id~ : String?,
  )
  /// Opens the AI Agent Sessions composer bound to the editable workspace Data Dictionary.
  EnlistDictionary(
    workspace_id~ : String,
    graph_id~ : String?,
    label~ : String,
    trigger_id~ : String?,
  )
  /// Opens the AI Agent Sessions composer bound to an editable workspace rule pack or Rego file.
  EnlistRulePack(
    workspace_id~ : String,
    pack_path~ : String,
    label~ : String,
    trigger_id~ : String?,
  )
  /// Opens the AI Agent Sessions composer in `AuthorRegoRule` mode to create a new rule pack or Rego policy.
  NewRulePackWithAgent(workspace_id~ : String, trigger_id~ : String?)
  /// Gives the primary sidebar this state.
  SetPrimarySidebar(PrimarySidebar)
  /// Gives the inner-left Navigation Pane this state.
  ToggleNavigationPane(NavigationPane)
  /// Gives the inner-right Inspector this state.
  ToggleInspectorPane(CompanionPanel)
  /// Gives the outer-right Secondary Sidebar this state.
  ToggleSecondarySidebar(SecondarySidebar)
  /// Gives the project header this state.
  SetProjectHeader(ProjectHeader)
  /// Shows or hides per-section reading time badges on documents.
  ToggleSectionReadingTime(@ui.SectionReadingTime)
  /// Enables or disables browser voice narration.
  ToggleVoiceNarration(@ui.VoiceNarration)
  /// Opens the dialog that asks before this browser or window signs out.
  SignOut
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
  SymbolId(String)
  SpecDocId(Int32)
  KbDocEntryId(String)
  AddWorkspaceId(@app.ProjectId)
  ForgetWorkspaceId(@app.WorkspaceId)
  DiscoverId(@app.ProjectId)
  CreateWorkspaceId(@app.ProjectId)
  RenameWorkspaceId(@app.ProjectId, @app.WorkspaceId)
  ResetWorkspaceId(@app.ProjectId, @app.WorkspaceId)
  DeleteWorkspaceId(@app.ProjectId, @app.WorkspaceId)
  AddId
  FeedbackId
  RemoveId(@app.ProjectId)
  StripItemId(StripItem)
  PerspectiveId(Perspective)
  KnowledgeViewId(KnowledgeView)
  HomePersonaId(HomePersona)
  HomeViewId(HomeView)
  ProductsModeId(ProductsMode)
  NavigateBackId
  NavigateForwardId
  SettingsId
  ConfigEditorId(@app.ConfigFileScope)
  DiagnosticsId
  ProblemsId
  NextProblemId
  PreviousProblemId
  RefreshProblemsId
  OpenAgentSessionsId
  EnlistAgentId
  ToggleAgentDrawerId
  EnlistDocumentId(String)
  EnlistFindingId(String, String, String, Int32)
  EnlistDictionaryId(String?)
  EnlistRulePackId(String)
  NewRulePackWithAgentId
  PrimarySidebarId
  NavigationPaneId
  InspectorPaneId
  SecondarySidebarId
  ProjectHeaderId
  SectionReadingTimeId
  VoiceNarrationId
  SignOutId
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
    JumpToSymbol(iri~, ..) => SymbolId(iri)
    JumpToSpec(index~, ..) => SpecDocId(index)
    JumpToKbDoc(doc_id~, ..) => KbDocEntryId(doc_id)
    AddWorkspaceAction(p) => AddWorkspaceId(p.id)
    ForgetWorkspaceAction(_, w) => ForgetWorkspaceId(w.id)
    DiscoverAction(p) => DiscoverId(p.id)
    CreateWorkspaceAction(project) => CreateWorkspaceId(project.id)
    RenameWorkspaceAction(project, workspace) =>
      RenameWorkspaceId(project.id, workspace.id)
    ResetWorkspaceAction(project, workspace) =>
      ResetWorkspaceId(project.id, workspace.id)
    DeleteWorkspaceAction(project, workspace) =>
      DeleteWorkspaceId(project.id, workspace.id)
    CaptureFeedback => FeedbackId
    AddProject => AddId
    RemoveProject(project) => RemoveId(project.id)
    SelectStripItem(item) => StripItemId(item)
    SetPerspective(perspective) => PerspectiveId(perspective)
    SetKnowledgeView(view) => KnowledgeViewId(view)
    SetHomePersona(persona) => HomePersonaId(persona)
    SetHomeView(view) => HomeViewId(view)
    SetProductsMode(mode) => ProductsModeId(mode)
    NavigateBack => NavigateBackId
    NavigateForward => NavigateForwardId
    OpenSettings => SettingsId
    OpenConfigEditor(scope) => ConfigEditorId(scope)
    ToggleDiagnostics(_) => DiagnosticsId
    ToggleProblems(_) => ProblemsId
    GoToNextProblem => NextProblemId
    GoToPreviousProblem => PreviousProblemId
    RefreshProblems => RefreshProblemsId
    OpenAgentSessions => OpenAgentSessionsId
    EnlistAgent => EnlistAgentId
    ToggleAgentDrawer => ToggleAgentDrawerId
    EnlistDocument(path~, ..) => EnlistDocumentId(path)
    EnlistFinding(
      document_path~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
      ..
    ) =>
      EnlistFindingId(
        document_path, rule_id, part_id_or_ordinal, occurrence_index,
      )
    EnlistDictionary(graph_id~, ..) => EnlistDictionaryId(graph_id)
    EnlistRulePack(pack_path~, ..) => EnlistRulePackId(pack_path)
    NewRulePackWithAgent(..) => NewRulePackWithAgentId
    SetPrimarySidebar(_) => PrimarySidebarId
    ToggleNavigationPane(_) => NavigationPaneId
    ToggleInspectorPane(_) => InspectorPaneId
    ToggleSecondarySidebar(_) => SecondarySidebarId
    SetProjectHeader(_) => ProjectHeaderId
    ToggleSectionReadingTime(_) => SectionReadingTimeId
    ToggleVoiceNarration(_) => VoiceNarrationId
    SignOut => SignOutId
    StopApp => StopId
  }
}

///|
fn fnv1a_32_hex(raw : String) -> String {
  let mut hash : UInt32 = 2166136261U
  for ch in raw {
    hash = (hash ^ ch.to_int().reinterpret_as_uint()) * 16777619U
  }
  let digits = "0123456789abcdef"
  let buf = StringBuilder()
  for shift in [28, 24, 20, 16, 12, 8, 4, 0] {
    let nibble = ((hash >> shift) & 0xFU).reinterpret_as_int()
    buf.write_char(digits[nibble].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn sanitize_action_key(raw : String) -> String {
  let buf = StringBuilder()
  let mut count = 0
  for ch in raw {
    if count >= 40 {
      break
    }
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' {
      buf.write_char(ch)
    } else {
      buf.write_char('-')
    }
    count += 1
  }
  buf.write_char('-')
  buf.write_string(fnv1a_32_hex(raw))
  buf.to_string()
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
    SymbolId(iri) => "symbol-\{sanitize_action_key(iri)}"
    SpecDocId(index) => "spec-\{index}"
    KbDocEntryId(doc_id) => "kb-\{sanitize_action_key(doc_id)}"
    AddWorkspaceId(id) => "add-ws-" + id.short_id()
    ForgetWorkspaceId(id) => "forget-ws-" + id.short_id()
    DiscoverId(id) => "discover-" + id.short_id()
    CreateWorkspaceId(project) => "create-ws-\{project.short_id()}"
    RenameWorkspaceId(project, workspace) =>
      "rename-ws-\{project.short_id()}-\{workspace.short_id()}"
    ResetWorkspaceId(project, workspace) =>
      "reset-ws-\{project.short_id()}-\{workspace.short_id()}"
    DeleteWorkspaceId(project, workspace) =>
      "delete-ws-\{project.short_id()}-\{workspace.short_id()}"
    FeedbackId => "feedback"
    AddId => "add"
    RemoveId(project) => "remove-\{project.short_id()}"
    // Keep command IDs independent of the display names.
    StripItemId(Products) => "strip-products"
    StripItemId(Intent) => "strip-intent"
    StripItemId(Process) => "strip-process"
    StripItemId(item) => "strip-\{lower_case(item.label())}"
    PerspectiveId(Plan) => "perspective-plan"
    PerspectiveId(Build) => "perspective-build"
    PerspectiveId(Review) => "perspective-review"
    PerspectiveId(Knowledge) => "perspective-knowledge"
    KnowledgeViewId(Dictionary) => "knowledge-dictionary"
    KnowledgeViewId(KnowledgeBase) => "knowledge-kb"
    KnowledgeViewId(Rules) => "knowledge-rules"
    HomePersonaId(persona) => "home-persona-\{persona.key()}"
    HomeViewId(view) => "home-view-\{view.key()}"
    ProductsModeId(Catalog) => "products-mode-catalog"
    ProductsModeId(Capabilities) => "products-mode-capabilities"
    ProductsModeId(Roadmap) => "products-mode-roadmap"
    NavigateBackId => "nav-back"
    NavigateForwardId => "nav-forward"
    SettingsId => "settings"
    ConfigEditorId(scope) => "config-\{scope.wire_name()}"
    DiagnosticsId => "diagnostics"
    ProblemsId => "problems"
    NextProblemId => "problems-next"
    PreviousProblemId => "problems-previous"
    RefreshProblemsId => "problems-refresh"
    OpenAgentSessionsId => "agent-sessions-open"
    EnlistAgentId => "agent-enlist"
    ToggleAgentDrawerId => "agent-drawer-toggle"
    EnlistDocumentId(path) => "agent-enlist-doc-\{sanitize_action_key(path)}"
    EnlistFindingId(doc_path, rule_id, part_id, occ) =>
      "agent-enlist-finding-\{sanitize_action_key(doc_path + "::" + rule_id + "::" + part_id + "::" + occ.to_string())}"
    EnlistDictionaryId(graph_id) =>
      "agent-enlist-dict-\{sanitize_action_key(graph_id.unwrap_or("default"))}"
    EnlistRulePackId(pack_path) =>
      "agent-enlist-rule-\{sanitize_action_key(pack_path)}"
    NewRulePackWithAgentId => "agent-new-rule-pack"
    PrimarySidebarId => "primary-sidebar"
    NavigationPaneId => "navigation-pane"
    InspectorPaneId => "inspector-pane"
    SecondarySidebarId => "secondary-sidebar"
    ProjectHeaderId => "project-header"
    SectionReadingTimeId => "section-reading-time"
    VoiceNarrationId => "voice-narration"
    SignOutId => "sign-out"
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
      AddWorkspaceAction(p) => AddWorkspaceAction({ ..p, opened: None, })
      ForgetWorkspaceAction(p, w) =>
        ForgetWorkspaceAction({ ..p, opened: None, }, { ..w, opened: None, })
      DiscoverAction(p) => DiscoverAction({ ..p, opened: None, })
      CreateWorkspaceAction(project) =>
        CreateWorkspaceAction({ ..project, opened: None, })
      RenameWorkspaceAction(project, workspace) =>
        RenameWorkspaceAction({ ..project, opened: None, }, {
          ..workspace,
          opened: None,
        })
      ResetWorkspaceAction(project, workspace) =>
        ResetWorkspaceAction({ ..project, opened: None, }, {
          ..workspace,
          opened: None,
        })
      DeleteWorkspaceAction(project, workspace) =>
        DeleteWorkspaceAction({ ..project, opened: None, }, {
          ..workspace,
          opened: None,
        })
      RemoveProject(project) => RemoveProject({ ..project, opened: None, })
      CaptureFeedback
      | AddProject
      | JumpToSymbol(..)
      | JumpToSpec(..)
      | JumpToKbDoc(..)
      | SelectStripItem(_)
      | SetPerspective(_)
      | SetKnowledgeView(_)
      | SetHomePersona(_)
      | SetHomeView(_)
      | SetProductsMode(_)
      | NavigateBack
      | NavigateForward
      | OpenSettings
      | OpenConfigEditor(_)
      | ToggleDiagnostics(_)
      | ToggleProblems(_)
      | GoToNextProblem
      | GoToPreviousProblem
      | RefreshProblems
      | OpenAgentSessions
      | EnlistAgent
      | ToggleAgentDrawer
      | EnlistDocument(..)
      | EnlistFinding(..)
      | EnlistDictionary(..)
      | EnlistRulePack(..)
      | NewRulePackWithAgent(..)
      | SetPrimarySidebar(_)
      | ToggleNavigationPane(_)
      | ToggleInspectorPane(_)
      | ToggleSecondarySidebar(_)
      | SetProjectHeader(_)
      | ToggleSectionReadingTime(_)
      | ToggleVoiceNarration(_)
      | SignOut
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
  Symbols
  Documents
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
    if !project.demo {
      commands.push(RemoveProject(project))
    }
    if !project.demo &&
      project.backend == @app.BackendId::git() &&
      model.connection is Connected {
      commands.push(AddWorkspaceAction(project))
      commands.push(CreateWorkspaceAction(project))
      commands.push(DiscoverAction(project))
      if model.workspace_load(project.id) is Some(Ready(Populated(set))) {
        let active = model.active_workspace_id()
        let rows = set.workspaces()
        // The first keyboard match is the active checkout. A peer always
        // carries its own label in the palette and in the confirmation.
        for
          ws in [
            ..rows.filter(w => Some(w.id) == active),
            ..rows.filter(w => Some(w.id) != active),
          ] {
          if ws.folder == Present {
            commands.push(RenameWorkspaceAction(project, ws))
            commands.push(ResetWorkspaceAction(project, ws))
          }
          commands.push(ForgetWorkspaceAction(project, ws))
          if model.can_delete(project, ws) {
            commands.push(DeleteWorkspaceAction(project, ws))
          }
        }
      }
    }
    if model.has_perspectives() {
      commands.push(SetPerspective(Plan))
      commands.push(SetPerspective(Build))
      commands.push(SetPerspective(Review))
      commands.push(SetPerspective(Knowledge))
      commands.push(SetKnowledgeView(Dictionary))
      commands.push(SetKnowledgeView(KnowledgeBase))
      commands.push(SetKnowledgeView(Rules))
    }
    for mode in ProductsMode::all() {
      commands.push(SetProductsMode(mode))
    }
    commands.push(SetProductsMode(Roadmap))
    if model.can_change_project_header() {
      commands.push(SetProjectHeader(model.project_header.other()))
    }
    if model.open_workspaces() is Some(Ready(Populated(set))) &&
      set.length() > 1 {
      for ws in set.workspaces() {
        workspace_actions.push(OpenWorkspace(project, ws))
      }
    }
  }
  for item in StripItem::all() {
    commands.push(SelectStripItem(item))
  }
  for view in HomeView::all() {
    commands.push(SetHomeView(view))
  }
  for persona in HomePersona::all() {
    commands.push(SetHomePersona(persona))
  }
  commands.push(NavigateBack)
  commands.push(NavigateForward)
  if Action::CaptureFeedback.enabled(model) {
    commands.push(CaptureFeedback)
  }
  commands.push(OpenSettings)
  commands.push(OpenConfigEditor(Project))
  commands.push(OpenConfigEditor(LocalOverride))
  commands.push(OpenConfigEditor(User))
  commands.push(OpenConfigEditor(Global))
  // Each entry of the drawer shows its tab, and closes the drawer when its
  // tab is in view (design UI-3 of `add-problems-panel`).
  commands.push(ToggleDiagnostics(!model.diagnostics.shows_monitor()))
  commands.push(ToggleProblems(!model.diagnostics.shows_problems()))
  if model.has_matching_problem() {
    commands.push(GoToNextProblem)
    commands.push(GoToPreviousProblem)
  }
  if Action::RefreshProblems.enabled(model) {
    commands.push(RefreshProblems)
  }
  if model.open_project() is Some(project) {
    commands.push(OpenAgentSessions)
    if !project.demo {
      commands.push(EnlistAgent)
      if model.active_agent_workspace_id() is Some(ws_id) {
        commands.push(NewRulePackWithAgent(workspace_id=ws_id, trigger_id=None))
      }
    }
  }
  let sidebar = SetPrimarySidebar(model.primary_sidebar.other())
  if sidebar.enabled(model) {
    commands.push(sidebar)
  }
  if model.shows_perspective() {
    commands.push(ToggleNavigationPane(model.navigation_pane.other()))
    commands.push(ToggleInspectorPane(model.companion_panel.other()))
    let next_sec : SecondarySidebar = match model.secondary_sidebar {
      SecondaryShown => SecondaryHidden
      SecondaryHidden | SecondaryByPerspective => SecondaryShown
    }
    commands.push(ToggleSecondarySidebar(next_sec))
  }
  for panel in [HomePanel::Activity, YourSetup] {
    if panel.available(model) {
      commands.push(panel.toggle(model))
    }
  }
  commands.push(ToggleSectionReadingTime(model.section_reading_time.other()))
  commands.push(ToggleVoiceNarration(model.voice_narration.other()))
  commands.push(SignOut)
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
/// Returns the VS Code-style category prefix of a command action, or `None` for
/// direct jump entries (projects, workspaces, symbols, documents).
pub fn Action::category(self : Action) -> ActionCategory? {
  match self {
    OpenProject(_)
    | OpenWorkspace(_, _)
    | JumpToSymbol(..)
    | JumpToSpec(..)
    | JumpToKbDoc(..) => None
    OpenSettings
    | OpenConfigEditor(_)
    | ToggleSectionReadingTime(_)
    | ToggleVoiceNarration(_) => Some(Preferences)
    SetPrimarySidebar(_)
    | ToggleNavigationPane(_)
    | ToggleInspectorPane(_)
    | ToggleSecondarySidebar(_)
    | SetProjectHeader(_)
    | ToggleProblems(_)
    | RefreshProblems => Some(View)
    SelectStripItem(_)
    | SetPerspective(_)
    | SetKnowledgeView(_)
    | SetHomePersona(_)
    | SetHomeView(_)
    | SetProductsMode(_)
    | NavigateBack
    | NavigateForward
    | GoToNextProblem
    | GoToPreviousProblem => Some(Navigation)
    CaptureFeedback
    | AddProject
    | RemoveProject(_)
    | AddWorkspaceAction(_)
    | ForgetWorkspaceAction(_, _)
    | DiscoverAction(_)
    | CreateWorkspaceAction(_)
    | RenameWorkspaceAction(_, _)
    | ResetWorkspaceAction(_, _)
    | DeleteWorkspaceAction(_, _) => Some(Workspace)
    ToggleDiagnostics(_) => Some(Diagnostics)
    OpenAgentSessions
    | EnlistAgent
    | ToggleAgentDrawer
    | EnlistDocument(..)
    | EnlistFinding(..)
    | EnlistDictionary(..)
    | EnlistRulePack(..)
    | NewRulePackWithAgent(..) => Some(Agents)
    SignOut | StopApp => Some(App)
  }
}

///|
/// The text of the action for buttons and aria-labels.
pub fn Action::title(self : Action) -> String {
  match self {
    OpenProject(project) => project.title.to_string()
    OpenWorkspace(_, workspace) => workspace.name.to_string()
    JumpToSymbol(label~, ..) => label
    JumpToSpec(title~, ..) => title
    JumpToKbDoc(title~, ..) => title
    AddWorkspaceAction(_) => "Add workspace…"
    ForgetWorkspaceAction(_, _) => "Forget workspace…"
    DiscoverAction(_) => "Discover repository activity"
    CreateWorkspaceAction(_) => "Create worktree workspace…"
    RenameWorkspaceAction(_, _) => "Rename workspace branch…"
    ResetWorkspaceAction(_, _) => "Reset workspace…"
    DeleteWorkspaceAction(_, _) => "Delete workspace…"
    CaptureFeedback => "Add feedback…"
    AddProject => "Add project…"
    RemoveProject(_) => "Remove project from list"
    SelectStripItem(item) => "Go to \{item.label()}"
    SetPerspective(Plan) => "Switch to Plan"
    SetPerspective(Build) => "Switch to Build"
    SetPerspective(Review) => "Switch to Review"
    SetPerspective(Knowledge) => "Switch to Knowledge"
    SetKnowledgeView(Dictionary) => "Open Data Dictionary"
    SetKnowledgeView(KnowledgeBase) => "Open Knowledge Base"
    SetKnowledgeView(Rules) => "Open Rules"
    SetHomePersona(persona) => "Today persona: \{persona.label()}"
    SetHomeView(view) => "Home: \{view.label()}"
    SetProductsMode(Catalog) => "Products: Catalog"
    SetProductsMode(Capabilities) => "Products: Capabilities"
    SetProductsMode(Roadmap) => "Delivery: Roadmaps"
    NavigateBack => "Navigate Back"
    NavigateForward => "Navigate Forward"
    OpenSettings => "Open Settings (UI)"
    OpenConfigEditor(Project) => "Open Project Config (TOML)"
    OpenConfigEditor(LocalOverride) => "Open Local Override Config (TOML)"
    OpenConfigEditor(User) => "Open User Config (TOML)"
    OpenConfigEditor(Global) => "Open Global Config (TOML)"
    ToggleDiagnostics(true) => "Open Diagnostics"
    ToggleDiagnostics(false) => "Close Diagnostics"
    ToggleProblems(true) => "Show Problems"
    ToggleProblems(false) => "Hide Problems"
    GoToNextProblem => "Go to Next Problem"
    GoToPreviousProblem => "Go to Previous Problem"
    RefreshProblems => "Refresh Problems"
    OpenAgentSessions => "Open Agent Sessions"
    EnlistAgent => "Enlist Agent"
    ToggleAgentDrawer => "Toggle Agent Sessions"
    EnlistDocument(label~, ..) => "Enlist agent on \{label}"
    EnlistFinding(label~, ..) => "Enlist agent to resolve \{label}"
    EnlistDictionary(label~, ..) => "Enlist agent on \{label}"
    EnlistRulePack(label~, ..) => "Enlist agent on \{label}"
    NewRulePackWithAgent(..) => "New rule pack with Agent"
    SetPrimarySidebar(Hidden) => "Hide primary sidebar"
    SetPrimarySidebar(Shown) => "Show primary sidebar"
    ToggleNavigationPane(NavigationHidden) => "Hide navigation pane"
    ToggleNavigationPane(NavigationShown) => "Show navigation pane"
    ToggleInspectorPane(CompanionHidden) => "Hide inspector"
    ToggleInspectorPane(CompanionShown) => "Show inspector"
    ToggleSecondarySidebar(SecondaryHidden) => "Hide secondary sidebar"
    ToggleSecondarySidebar(SecondaryShown | SecondaryByPerspective) =>
      "Show secondary sidebar"
    SetProjectHeader(HeaderCollapsed) => "Collapse project header"
    SetProjectHeader(HeaderExpanded) => "Expand project header"
    ToggleSectionReadingTime(Shown) => "Show per-section reading times"
    ToggleSectionReadingTime(Hidden) => "Hide per-section reading times"
    ToggleVoiceNarration(Enabled) => "Enable voice narration"
    ToggleVoiceNarration(Disabled) => "Disable voice narration"
    SignOut => "Sign out"
    StopApp => "Stop Mission Control"
  }
}

///|
/// Concise command title rendered after the category prefix in the Command Palette.
pub fn Action::palette_title(self : Action) -> String {
  match self {
    RenameWorkspaceAction(_, ws)
    | ResetWorkspaceAction(_, ws)
    | ForgetWorkspaceAction(_, ws)
    | DeleteWorkspaceAction(_, ws) =>
      self.title() + " · " + ws.name.to_string()
    SetPrimarySidebar(_) => "Toggle Primary Sidebar"
    ToggleNavigationPane(_) => "Toggle Navigation Pane"
    ToggleInspectorPane(_) => "Toggle Inspector"
    ToggleSecondarySidebar(_) => "Toggle Secondary Sidebar"
    _ => self.title()
  }
}

///|
/// Full VS Code-style display title including category prefix when present
/// (e.g. `"Preferences: Open Project Config (TOML)"`).
pub fn Action::display_title(self : Action) -> String {
  match self.category() {
    Some(cat) => "\{cat.label()}: \{self.palette_title()}"
    None => self.palette_title()
  }
}

///|
/// Returns the command palette section group that contains this action.
pub fn Action::group(self : Action) -> ActionGroup {
  match self {
    OpenProject(_) => Projects
    OpenWorkspace(_, _) => Workspaces
    JumpToSymbol(..) => Symbols
    JumpToSpec(..) | JumpToKbDoc(..) => Documents
    CaptureFeedback
    | AddProject
    | AddWorkspaceAction(_)
    | ForgetWorkspaceAction(_, _)
    | DiscoverAction(_)
    | CreateWorkspaceAction(_)
    | RenameWorkspaceAction(_, _)
    | ResetWorkspaceAction(_, _)
    | DeleteWorkspaceAction(_, _)
    | RemoveProject(_)
    | SelectStripItem(_)
    | SetPerspective(_)
    | SetKnowledgeView(_)
    | SetHomePersona(_)
    | SetHomeView(_)
    | SetProductsMode(_)
    | NavigateBack
    | NavigateForward
    | OpenSettings
    | OpenConfigEditor(_)
    | ToggleDiagnostics(_)
    | ToggleProblems(_)
    | GoToNextProblem
    | GoToPreviousProblem
    | RefreshProblems
    | OpenAgentSessions
    | EnlistAgent
    | ToggleAgentDrawer
    | EnlistDocument(..)
    | EnlistFinding(..)
    | EnlistDictionary(..)
    | EnlistRulePack(..)
    | NewRulePackWithAgent(..)
    | SetPrimarySidebar(_)
    | ToggleNavigationPane(_)
    | ToggleInspectorPane(_)
    | ToggleSecondarySidebar(_)
    | SetProjectHeader(_)
    | ToggleSectionReadingTime(_)
    | ToggleVoiceNarration(_)
    | SignOut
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
    JumpToSymbol(iri~, kind~, ..) =>
      [iri, kind, "symbol", "concept", "dictionary"]
    JumpToSpec(path~, ..) =>
      [path, "spec", "openspec", "specification", "review"]
    JumpToKbDoc(path~, ..) => [path, "kb", "knowledge", "doc", "document"]
    AddWorkspaceAction(p) => ["bind", "checkout", "git", p.title.to_string()]
    ForgetWorkspaceAction(_, w) => ["forget", w.name.to_string(), w.path]
    DiscoverAction(p) => ["runs", "branches", p.title.to_string()]
    CreateWorkspaceAction(project) =>
      ["worktree", "git", "branch", "new", project.title.to_string()]
    RenameWorkspaceAction(project, workspace) =>
      [
        "worktree",
        "git",
        "branch",
        "rename",
        project.title.to_string(),
        workspace.name.to_string(),
      ]
    ResetWorkspaceAction(project, workspace) =>
      [
        "worktree",
        "git",
        "reset",
        "discard",
        "hard",
        project.title.to_string(),
        workspace.name.to_string(),
      ]
    DeleteWorkspaceAction(project, workspace) =>
      [
        "worktree",
        "git",
        "delete",
        "remove",
        project.title.to_string(),
        workspace.name.to_string(),
      ]
    CaptureFeedback => ["report", "improvements", "observation"]
    AddProject => ["create", "new", "folder"]
    RemoveProject(project) =>
      [
        "delete",
        "forget",
        project.title.to_string(),
        project.name,
        project.path,
      ]
    SelectStripItem(item) =>
      match item {
        Home => ["strip", "today"]
        Intent => ["strip", "plan"]
        Delivery => ["strip", "runs"]
        People =>
          [
            "strip", "directory", "teams", "organization", "roles", "responsibilities",
          ]
        Products => ["strip", "config db", "configdb", "product catalog"]
        Knowledge | Agents | Process => ["strip"]
      }
    SetPerspective(Plan) =>
      ["zen", "board", "kanban", "workflow", "perspective"]
    SetPerspective(Build) => ["linear", "pipeline", "delivery", "perspective"]
    SetPerspective(Review) =>
      ["read", "reader", "editorial", "docs", "perspective"]
    SetPerspective(Knowledge) =>
      [
        "dictionary", "rdf", "skos", "knowledge", "kb", "ontology", "perspective",
      ]
    SetKnowledgeView(Dictionary) =>
      ["knowledge", "dictionary", "rdf", "skos", "concepts", "ontology"]
    SetKnowledgeView(KnowledgeBase) =>
      ["knowledge", "kb", "documents", "bundles", "runbooks"]
    SetKnowledgeView(Rules) =>
      [
        "knowledge", "rules", "policies", "packs", "rego", "gates", "layers", "findings",
      ]
    SetHomePersona(persona) =>
      [
        "home",
        "today",
        "perspective",
        "persona",
        persona.label(),
        persona.key(),
      ]
    SetHomeView(Today) => ["home", "today", "runs", "work", "action"]
    SetHomeView(Setup) => ["home", "setup", "checklist", "repository"]
    SetHomeView(MyReviews) =>
      ["home", "reviews", "my reviews", "approvals", "raci", "decisions"]
    SetProductsMode(Catalog) => ["products", "catalog", "suites", "components"]
    SetProductsMode(Roadmap) =>
      [
        "delivery", "products", "roadmap", "milestones", "workstreams", "plan", "target",
      ]
    SetProductsMode(Capabilities) =>
      ["products", "capabilities", "outcomes", "policy", "reuse"]
    NavigateBack => ["history", "previous", "back"]
    NavigateForward => ["history", "next", "forward"]
    OpenSettings =>
      ["preferences", "settings", "workflow", "studio", "theme", "appearance"]
    OpenConfigEditor(Project) =>
      [
        "preferences", "config", "toml", "yaml", "mission-control.toml", "project",
        "workspace", "settings", "editor",
      ]
    OpenConfigEditor(LocalOverride) =>
      [
        "preferences", "config", "toml", "yaml", "mission-control.local.toml", "local",
        "override", "settings", "editor",
      ]
    OpenConfigEditor(User) =>
      [
        "preferences", "config", "toml", "yaml", "user", "home", "settings", "editor",
      ]
    OpenConfigEditor(Global) =>
      [
        "preferences", "config", "toml", "yaml", "global", "system", "etc", "settings",
        "editor",
      ]
    ToggleDiagnostics(_) =>
      ["diagnostics", "logs", "rpc", "events", "monitor", "debug", "trace"]
    ToggleProblems(_) =>
      [
        "view", "toggle", "problems", "errors", "warnings", "findings", "panel",
        "bottom", "drawer",
      ]
    GoToNextProblem =>
      ["problems", "next", "error", "warning", "finding", "marker"]
    GoToPreviousProblem =>
      ["problems", "previous", "error", "warning", "finding", "marker"]
    RefreshProblems =>
      ["view", "problems", "reload", "update", "errors", "warnings", "findings"]
    OpenAgentSessions =>
      [
        "agents", "agent", "sessions", "ai", "claude", "codex", "gemini", "opencode",
        "transcript", "drawer",
      ]
    EnlistAgent =>
      [
        "agents", "agent", "enlist", "ai", "author", "compose", "start", "assistant",
      ]
    ToggleAgentDrawer => ["agents", "agent", "drawer", "toggle", "sessions"]
    EnlistDocument(path~, ..) => ["agents", "author", "document", path]
    EnlistFinding(document_path~, rule_id~, ..) =>
      ["agents", "resolve", "finding", document_path, rule_id]
    EnlistDictionary(..) => ["agents", "author", "dictionary", "skos", "rdf"]
    EnlistRulePack(pack_path~, ..) =>
      ["agents", "author", "rego", "rule", "pack", pack_path]
    NewRulePackWithAgent(..) =>
      ["agents", "author", "rego", "rule", "pack", "new", "create", "policy"]
    SetPrimarySidebar(_) =>
      [
        "view", "toggle", "hide", "show", "collapse", "expand", "panel", "side bar",
        "primary", "sidebar",
      ]
    ToggleNavigationPane(_) =>
      [
        "view", "toggle", "hide", "show", "navigation", "nav", "pane", "dock", "sidebar",
        "specs", "packet", "docs",
      ]
    ToggleInspectorPane(_) =>
      [
        "view", "toggle", "hide", "show", "inspector", "metadata", "companion", "links",
        "audit", "dock",
      ]
    ToggleSecondarySidebar(_) =>
      [
        "view", "toggle", "hide", "show", "secondary", "sidebar", "project", "dock",
      ]
    SetProjectHeader(_) =>
      [
        "view", "toggle", "collapse", "expand", "minimize", "ribbon", "compact",
        "details", "strip",
      ]
    ToggleSectionReadingTime(_) =>
      [
        "reading", "time", "duration", "section", "minutes", "estimate", "preferences",
      ]
    ToggleVoiceNarration(_) =>
      [
        "voice", "narration", "speech", "tts", "audio", "read", "aloud", "listen",
        "preferences",
      ]
    SignOut => ["logout", "leave", "session", "browser"]
    StopApp => ["app", "quit", "exit", "close"]
  }
}

///|
/// The user can do the action now. `step` ignores an action that is not enabled.
pub fn Action::enabled(self : Action, model : Model) -> Bool {
  match self {
    // The page has the list, so it can open a project or workspace by itself.
    OpenProject(_)
    | OpenWorkspace(_, _)
    | JumpToSymbol(..)
    | JumpToSpec(..)
    | JumpToKbDoc(..) => true
    // The strip selects its item also with no open project (design UI-1).
    SelectStripItem(_) => true
    SetHomePersona(_) => true
    SetHomeView(_) => true
    SetProductsMode(_) => model.open_project() is Some(_)
    SetPerspective(_) | SetKnowledgeView(_) => model.has_perspectives()
    NavigateBack =>
      if model.strip is Home && model.home_view is Setup {
        !(model.repository is Some({ phase: Applying, .. }))
      } else {
        model.history.can_go_back()
      }
    NavigateForward => model.history.can_go_forward()
    CaptureFeedback =>
      model.connection is Connected &&
      !model.feedback_projects().is_empty() &&
      !model.improvements.busy()
    OpenSettings => true
    OpenConfigEditor(Project | LocalOverride) =>
      model.connection is Connected && model.active_workspace_ref() is Some(_)
    OpenConfigEditor(User | Global) => model.connection is Connected
    ToggleDiagnostics(_)
    | ToggleProblems(_)
    | ToggleSectionReadingTime(_)
    | ToggleVoiceNarration(_) => true
    GoToNextProblem | GoToPreviousProblem =>
      model.has_matching_problem() ||
      (
        model.connection is Connected &&
        model.active_workspace_value() is Some({ folder: Present, .. }) &&
        model.active_problems() is None
      )
    RefreshProblems =>
      model.connection is Connected && model.active_workspace_ref() is Some(_)
    OpenAgentSessions | ToggleAgentDrawer =>
      model.connection is Connected && model.open_project() is Some(_)
    EnlistAgent
    | EnlistDocument(..)
    | EnlistFinding(..)
    | EnlistRulePack(..)
    | NewRulePackWithAgent(..) =>
      model.demo_project() is None &&
      model.connection is Connected &&
      model.active_workspace_ref() is Some(_)
    EnlistDictionary(graph_id~, ..) =>
      model.demo_project() is None &&
      model.connection is Connected &&
      model.active_workspace_ref() is Some(_) &&
      dictionary_graph_is_writable(model.active_live_dictionary(), graph_id)
    SetPrimarySidebar(_) => model.window is Wide && !(model.strip is Home)
    ToggleNavigationPane(_) => model.shows_perspective()
    ToggleInspectorPane(_) =>
      model.shows_perspective() || HomePanel::Activity.available(model)
    ToggleSecondarySidebar(_) =>
      model.shows_perspective() || HomePanel::YourSetup.available(model)
    SetProjectHeader(_) => model.can_change_project_header()
    AddWorkspaceAction(project)
    | ForgetWorkspaceAction(project, _)
    | DiscoverAction(project)
    | CreateWorkspaceAction(project) =>
      model.connection is Connected && project.backend == @app.BackendId::git()
    RenameWorkspaceAction(_, workspace) | ResetWorkspaceAction(_, workspace) =>
      model.connection is Connected &&
      workspace.backend == @app.BackendId::git()
    DeleteWorkspaceAction(project, workspace) =>
      model.connection is Connected &&
      workspace.backend == @app.BackendId::git() &&
      model.can_delete(project, workspace)
    AddProject | RemoveProject(_) | SignOut | StopApp =>
      model.connection is Connected
  }
}

///|
/// Canonical `ToolSpec` identifier from `@app.tool_registry` for server-backed
/// Command Palette actions, or `None` for UI-local navigation, perspective,
/// layout, and shortcut actions (PAL-1).
pub fn Action::tool_id(self : Action) -> String? {
  match self {
    CaptureFeedback => None
    AddProject => Some("add_project")
    RemoveProject(_) => Some("remove_project")
    AddWorkspaceAction(_) => Some("bind_workspace")
    ForgetWorkspaceAction(_, _) => Some("forget_workspace")
    DiscoverAction(_) => Some("list_runs")
    CreateWorkspaceAction(_) => Some("create_workspace")
    RenameWorkspaceAction(_, _) => Some("rename_workspace")
    ResetWorkspaceAction(_, _) => Some("reset_workspace")
    DeleteWorkspaceAction(_, _) => Some("delete_workspace")
    RefreshProblems => Some("list_workspace_problems")
    OpenConfigEditor(_) => Some("list_config_files")
    SignOut => None
    StopApp => Some("stop_app")
    OpenProject(_)
    | OpenWorkspace(_, _)
    | JumpToSymbol(..)
    | JumpToSpec(..)
    | JumpToKbDoc(..)
    | SelectStripItem(_)
    | SetPerspective(_)
    | SetKnowledgeView(_)
    | SetHomePersona(_)
    | SetHomeView(_)
    | SetProductsMode(_)
    | NavigateBack
    | NavigateForward
    | OpenSettings
    | ToggleDiagnostics(_)
    | ToggleProblems(_)
    | ToggleSectionReadingTime(_)
    | ToggleVoiceNarration(_)
    | GoToNextProblem
    | GoToPreviousProblem
    | OpenAgentSessions
    | ToggleAgentDrawer
    | EnlistAgent
    | EnlistDocument(..)
    | EnlistFinding(..)
    | EnlistDictionary(..)
    | EnlistRulePack(..)
    | NewRulePackWithAgent(..)
    | SetPrimarySidebar(_)
    | ToggleNavigationPane(_)
    | ToggleInspectorPane(_)
    | ToggleSecondarySidebar(_)
    | SetProjectHeader(_) => None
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
/// Full pure Unicode case folding for case-insensitive search and filtering
/// across all alphabets without JS FFI.
pub fn lower_case(text : String) -> String {
  @casefold.casefold(text)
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

///|
pub fn Model::can_delete(
  self : Model,
  project : @app.Project,
  workspace : @app.Workspace,
) -> Bool {
  guard self.workspace_load(project.id) is Some(Ready(Populated(set))) &&
    set.registration() is Some(info) else {
    return false
  }
  workspace.folder == Present &&
  set.default_id() != workspace.id &&
  info.linked.contains(workspace.id) &&
  self.active_workspace_id() != Some(workspace.id)
}
