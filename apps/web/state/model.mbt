// The pure state of the UI and its transition rules. `step` is pure: it gives the next
// model and the declarative effects to run at the imperative shell boundary.

///|
/// What the UI knows about its connection to the server.
#derive(Eq, Debug)
pub(all) enum ConnectionState {
  /// The first try is not complete.
  Connecting
  /// Calls and events work. The UI reads its data again after each change to this
  /// state, because the server does not repeat events.
  Connected
  /// The connection ended, or a try failed. The loop tries again.
  Reconnecting
  /// The server started again and does not know the session. The loop ended.
  Restarted
  /// A user stopped Mission Control. The loop ended.
  Stopped
}

///|
pub extend ConnectionState with Eq::{equal, not_equal}

///|
pub extend ConnectionState with @debug.Debug::{to_repr}

///|
/// The path of a new project.
#derive(Eq, Debug)
pub(all) enum AddState {
  /// The user types it.
  Typing
  /// The server refused it, or the folder dialog did not open. The text is for the user.
  Refused(String)
  /// The folder dialog of the system is open. Only a desktop window has one.
  Browsing
  /// The server has it and did not answer.
  Sending
}

///|
pub extend AddState with Eq::{equal, not_equal}

///|
pub extend AddState with @debug.Debug::{to_repr}

///|
/// What happens after the user asked to sign out.
#derive(Eq, Debug)
pub(all) enum SignOutState {
  /// The user decides.
  Asking
  /// The server has the request and did not answer.
  Ending
  /// The session can still be there. The text is for the user.
  NotEnded(String)
}

///|
pub extend SignOutState with Eq::{equal, not_equal}

///|
pub extend SignOutState with @debug.Debug::{to_repr}

///|
/// The dialog that is open. Two dialogs are never open at the same time.
#derive(Eq, Debug)
pub(all) enum Dialog {
  NoDialog
  FeedbackDialog(FeedbackDraft)
  /// The field for the path of a new project. `path` is the text of the user, and
  /// only the server knows its rules.
  AddDialog(path~ : String, state~ : AddState)
  /// The question before Mission Control stops.
  ConfirmStop
  /// The question before this browser or window signs out.
  ConfirmSignOut(SignOutState)
  /// The command palette, with the text of the user and the selected action. `step`
  /// keeps the selection in the results. Without a result it is `None`.
  Palette(query~ : String, selected~ : ActionId?)
  /// Floating access code / token entry dialog for reconnecting to the server.
  ReconnectDialog(ReconnectDraft)
  /// Modal dialog for Git worktree lifecycle mutations (create, rename, reset, delete).
  WorkspaceLifecycleDialog(WorkspaceDialogState)
}

///|
pub extend Dialog with Eq::{equal, not_equal}

///|
pub extend Dialog with @debug.Debug::{to_repr}

///|
/// The dialog that adds a project, with an empty field.
pub fn Dialog::add() -> Dialog {
  AddDialog(path="", state=Typing)
}

///|
/// An element of the page that shows a dialog.
#derive(Eq, Debug)
pub(all) enum DialogElement {
  AddElement
  FeedbackElement
  StopElement
  SignOutElement
  PaletteElement
  ReconnectElement
  WorkspaceLifecycleElement
  CampaignsModalElement
  CampaignsExplainModalElement
}

///|
pub extend DialogElement with Eq::{equal, not_equal}

///|
pub extend DialogElement with @debug.Debug::{to_repr}

///|
/// The ID of the element.
pub fn DialogElement::id(self : DialogElement) -> String {
  match self {
    AddElement => "add-project-dialog"
    FeedbackElement => "feedback-dialog"
    StopElement => "stop-dialog"
    SignOutElement => "sign-out-dialog"
    PaletteElement => "palette"
    ReconnectElement => "reconnect-dialog"
    WorkspaceLifecycleElement => "workspace-lifecycle-dialog"
    CampaignsModalElement => "mc-campaigns-triage-dialog"
    CampaignsExplainModalElement => "mc-campaigns-explain-dialog"
  }
}

///|
/// The ID of the field for the path in the dialog that adds a project.
pub let add_path_id : String = "add-path"

///|
/// The ID of the title of the main area. Each state of the view has one.
pub let main_title_id : String = "main-title"

///|
/// The element that shows the dialog.
fn Dialog::element(self : Dialog) -> DialogElement? {
  match self {
    NoDialog => None
    AddDialog(..) => Some(AddElement)
    FeedbackDialog(_) => Some(FeedbackElement)
    ConfirmStop => Some(StopElement)
    ConfirmSignOut(_) => Some(SignOutElement)
    Palette(..) => Some(PaletteElement)
    ReconnectDialog(_) => Some(ReconnectElement)
    WorkspaceLifecycleDialog(_) => Some(WorkspaceLifecycleElement)
  }
}

///|
/// The state of the primary sidebar, which is at the left of a wide window.
#derive(Eq, Debug)
pub(all) enum PrimarySidebar {
  Shown
  Hidden
}

///|
pub extend PrimarySidebar with Eq::{equal, not_equal}

///|
pub extend PrimarySidebar with @debug.Debug::{to_repr}

///|
/// The state from the text that the browser kept. Each text that the UI does not write
/// gives `Shown`, also the empty one of a browser that kept nothing.
pub fn PrimarySidebar::of_stored(text : String) -> PrimarySidebar {
  match text {
    "hidden" => Hidden
    _ => Shown
  }
}

///|
/// The text that the browser keeps.
pub fn PrimarySidebar::stored(self : PrimarySidebar) -> String {
  match self {
    Shown => "shown"
    Hidden => "hidden"
  }
}

///|
/// Returns the opposite primary sidebar visibility state.
pub fn PrimarySidebar::other(self : PrimarySidebar) -> PrimarySidebar {
  match self {
    Shown => Hidden
    Hidden => Shown
  }
}

///|
/// The ID of the control that the user sees in this state. It gives the other state.
pub fn PrimarySidebar::control_id(self : PrimarySidebar) -> String {
  match self {
    Shown => "hide-primary-sidebar"
    Hidden => "show-primary-sidebar"
  }
}

///|
/// The key of the state in the storage of the browser.
pub let primary_sidebar_key : String = "mission-control-primary-sidebar"

///|
/// The size of the window. A small one has no space for the primary sidebar, and shows
/// the same content in a sheet.
#derive(Eq, Debug)
pub(all) enum WindowSize {
  Wide
  Small
}

///|
pub extend WindowSize with Eq::{equal, not_equal}

///|
pub extend WindowSize with @debug.Debug::{to_repr}

///|
/// Live workspace loading state for one project.
#derive(Eq, Debug)
pub(all) enum WorkspaceLoad {
  Loading
  Ready(@app.ProjectWorkspaces)
  Failed(String)
}

///|
pub extend WorkspaceLoad with Eq::{equal, not_equal}

///|
pub extend WorkspaceLoad with @debug.Debug::{to_repr}

///|
/// Live composed workspace sources loading state for one workspace.
#derive(Eq, Debug)
pub(all) enum SourcesLoad {
  Idle
  Loading
  Ready(@app.WorkspaceSources)
  Failed(String)
}

///|
pub extend SourcesLoad with Eq::{equal, not_equal}

///|
pub extend SourcesLoad with @debug.Debug::{to_repr}

///|
/// Live canonical OpenSpec intent loading state for one workspace.
#derive(Eq, Debug)
pub(all) enum IntentLoad {
  Idle
  Loading
  Ready(@app.WorkspaceIntent)
  Failed(String)
}

///|
pub extend IntentLoad with Eq::{equal, not_equal}

///|
pub extend IntentLoad with @debug.Debug::{to_repr}

///|
/// Live RDF/SKOS Data Dictionary loading state for one workspace.
#derive(Eq, Debug)
pub(all) enum DictionaryLoad {
  Idle
  Loading
  Ready(@app.WorkspaceDictionary)
  Failed(String)
}

///|
pub extend DictionaryLoad with Eq::{equal, not_equal}

///|
pub extend DictionaryLoad with @debug.Debug::{to_repr}

///|
/// Live Knowledge Base loading state for one workspace.
#derive(Eq, Debug)
pub(all) enum KnowledgeLoad {
  Idle
  Loading
  Ready(@app.WorkspaceKnowledge)
  Failed(String)
}

///|
pub extend KnowledgeLoad with Eq::{equal, not_equal}

///|
pub extend KnowledgeLoad with @debug.Debug::{to_repr}

///|
/// Live scorecard and Rego SDLC gate evaluation state for one workspace.
#derive(Eq, Debug)
pub(all) enum SdlcLoad {
  Idle
  Loading
  Ready(@app.WorkspaceSdlc)
  Failed(String)
}

///|
pub extend SdlcLoad with Eq::{equal, not_equal}

///|
pub extend SdlcLoad with @debug.Debug::{to_repr}

///|
/// Loading state for server-resolved `moon-lander-config` UI layout settings.
#derive(Eq, Debug)
pub(all) enum UiConfigLoad {
  Idle
  Loading
  Ready(@app.WorkspaceUiConfig)
  Failed(String)
}

///|
pub extend UiConfigLoad with Eq::{equal, not_equal}

///|
pub extend UiConfigLoad with @debug.Debug::{to_repr}

///|
/// Feedback state for saving UI layout settings to a configuration scope.
#derive(Eq, Debug)
pub(all) enum UiConfigSaveState {
  UiConfigSaveIdle
  UiConfigSaving(@app.UiConfigScope)
  UiConfigSaved(@app.UiConfigScope, String)
  UiConfigSaveFailed(String)
}

///|
pub extend UiConfigSaveState with Eq::{equal, not_equal}

///|
pub extend UiConfigSaveState with @debug.Debug::{to_repr}

///|
/// Loading state for the Settings Config Editor multi-scope files snapshot.
#derive(Eq, Debug)
pub(all) enum ConfigFilesLoad {
  Idle
  Loading
  Ready(@app.WorkspaceConfigFiles)
  Failed(String)
}

///|
pub extend ConfigFilesLoad with Eq::{equal, not_equal}

///|
pub extend ConfigFilesLoad with @debug.Debug::{to_repr}

///|
/// Pending zero-based line jump for the configuration code editor triggered
/// from `Problems` navigation (design NAV-2).
#derive(Eq, Debug)
pub(all) struct FocusedConfigLine {
  scope : @app.ConfigFileScope
  line : Int32
  request_id : Int32
}

///|
pub extend FocusedConfigLine with Eq::{equal, not_equal}

///|
pub extend FocusedConfigLine with @debug.Debug::{to_repr}

///|
/// Pending configuration problem subject awaiting `ConfigFilesLoaded` to
/// confirm that `scope` resolves to the exact file named by `path` (design NAV-2).
#derive(Eq, Debug)
pub(all) struct PendingConfigProblem {
  scope : @app.ConfigFileScope
  path : String
}

///|
pub extend PendingConfigProblem with Eq::{equal, not_equal}

///|
pub extend PendingConfigProblem with @debug.Debug::{to_repr}

///|
/// Inline save feedback state for the Settings Config Editor.
#derive(Eq, Debug)
pub(all) enum ConfigFileSaveState {
  ConfigFileSaveIdle
  ConfigFileSaving(@app.ConfigFileScope)
  ConfigFileSaved(@app.ConfigFileScope, String)
  ConfigFileSaveFailed(String)
}

///|
pub extend ConfigFileSaveState with Eq::{equal, not_equal}

///|
pub extend ConfigFileSaveState with @debug.Debug::{to_repr}

///|
/// The typed location parsed from the URL hash fragment.
#derive(Eq, Debug)
pub(all) enum Route {
  NoRoute
  /// `#/home`: the strip item `Home`. It names no project (design UI-3).
  HomeRoute
  ProjectRoute(@app.ProjectId)
  WorkspaceRoute(@app.ProjectId, @app.WorkspaceId)
}

///|
pub extend Route with Eq::{equal, not_equal}

///|
pub extend Route with @debug.Debug::{to_repr}

///|
/// The project ID of a route, if any.
pub fn Route::project(self : Route) -> @app.ProjectId? {
  match self {
    NoRoute | HomeRoute => None
    ProjectRoute(id) | WorkspaceRoute(id, _) => Some(id)
  }
}

///|
/// The workspace ID of a route, if any.
pub fn Route::workspace(self : Route) -> @app.WorkspaceId? {
  match self {
    WorkspaceRoute(_, id) => Some(id)
    NoRoute | HomeRoute | ProjectRoute(_) => None
  }
}

///|
/// Which live OpenSpec document collection the Review perspective currently displays.
#derive(Eq, Debug)
pub(all) enum LiveReviewTarget {
  /// Reads the active change reading packet identified by `selected_live_intent`.
  ActiveChangePacket
  /// Reads the current requirements specifications of the workspace (`intent.specs`).
  CurrentSpecifications
}

///|
/// Whether the Change & Gate Inspector in Plan and Build floats as a pop-out
/// sheet or docks into the right secondary sidebar column.
#derive(Eq, Debug)
pub(all) enum InspectorDock {
  Floating
  Pinned
}

///|
pub extend InspectorDock with Eq::{equal, not_equal}

///|
pub extend InspectorDock with @debug.Debug::{to_repr}

///|
/// Discriminated union representing the live Change & Gate Inspector sheet state.
/// Makes impossible states (open without an item or focus-restore target) unrepresentable.
#derive(Eq, Debug)
pub(all) enum LiveInspector {
  LiveInspectorClosed
  LiveInspectorOpen(item_id~ : String, trigger~ : FocusTarget)
}

///|
/// The state of one view.

///|
/// Deferred navigation target from Today or Products while `list_products` or
/// `list_workspace_knowledge` is still loading for the target workspace.
#derive(Eq, Debug)
pub(all) enum PendingTodayNav {
  OpenProductPath(
    workspace~ : @app.WorkspaceId,
    path~ : String,
    prefer_capability~ : Bool,
  )
  OpenKnowledgePath(
    workspace~ : @app.WorkspaceId,
    bundle_label~ : String?,
    path~ : String,
  )
}

///|
pub extend PendingTodayNav with Eq::{equal, not_equal}

///|
pub extend PendingTodayNav with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug)
pub struct Model {
  connection : ConnectionState
  surface : @app.Surface
  /// The instance whose server gave the page.
  instance : @app.InstanceName
  /// The build identity reported by the running server.
  build : @contracts.BuildIdentity
  /// The HTTP origin of the loaded page (e.g. `http://127.0.0.1:3090`), captured
  /// once at the imperative shell boundary.
  origin : String
  /// Optional default brand icon URL captured once from `<link rel="icon">` at startup.
  default_icon_url : String?
  /// What the server tells about itself, after the first connection.
  info : @app.AppInfo?
  /// The list of the server, or `None` before the first one. It stays while the
  /// connection is lost.
  projects : ReadOnlyArray[@app.Project]?
  /// The open project, or the open project and workspace: the last place that a
  /// project route gave. It is never `HomeRoute`, so Home keeps the open project
  /// (design UI-3). The list can be without the project: see `Model::open_project`.
  open_place : Route
  /// Live workspace loading state per project ID.
  workspaces : ReadOnlyArray[(@app.ProjectId, WorkspaceLoad)]
  /// Live composed source loading state per workspace ID.
  sources : ReadOnlyArray[(@app.WorkspaceId, SourcesLoad)]
  /// Live canonical intent loading state per workspace ID.
  intents : ReadOnlyArray[(@app.WorkspaceId, IntentLoad)]
  /// Currently focused live intent item ID (when live OpenSpec items are loaded).
  selected_live_intent : String?
  /// The tab, diagram and inspection do not select a different work item.
  process_view : ProcessView
  workflow_origin : @app.WireStageId?
  workflow_diagram : WorkflowDiagram
  stage_inspection : StageInspection
  workflow_zoom : @diagrams.ZoomPercent
  /// Live Change & Gate Inspector sheet state in Plan or Build.
  live_inspector : LiveInspector
  /// Whether the Change & Gate Inspector floats or is pinned as a right sidebar.
  inspector_dock : InspectorDock
  /// Whether Review is focused on an active change packet or the current specifications.
  live_review_target : LiveReviewTarget
  /// Active surface inside live Review (`ReviewLanding` or `ReviewReader`).
  review_surface : ReviewSurface
  /// The local files of the open Review document.
  review_files : ReviewFilesState
  /// Search query on the live Review landing page.
  review_landing_query : String
  /// Selected specification domain filter on the live Review landing page (`None` = All).
  review_landing_domain : String?
  /// Currently selected 0-based document index inside the focused live reading packet.
  selected_live_doc : Int32
  /// Whether the inline active-change picker drawer is expanded in Review.
  review_change_picker_open : Bool
  /// Filter text for narrowing active changes or current specifications in Review.
  review_change_query : String
  /// Filter text for narrowing current specifications in the Plan → Specifications view.
  plan_specs_query : String
  /// Active display layout inside Plan → Specifications (`SmallCards`, `DataGrid`, `CardPanels`).
  plan_specs_layout : SpecsLayout
  /// Last selected column count (`1`, `2`, or `3`) for `CardPanels` mode in Specifications.
  plan_specs_panel_cols : SpecsPanelColumns
  /// Filter text for narrowing active intents and changes in the Plan → Intents view.
  plan_intents_query : String
  /// Active display layout inside Plan → Intents (`SmallCards`, `DataGrid`, `CardPanels`).
  plan_intents_layout : SpecsLayout
  /// Last selected column count (`1`, `2`, or `3`) for `CardPanels` mode in Intents.
  plan_intents_panel_cols : SpecsPanelColumns
  /// Live RDF/SKOS Data Dictionary loading state per workspace ID.
  dictionaries : ReadOnlyArray[(@app.WorkspaceId, DictionaryLoad)]
  /// Currently selected live dictionary concept IRI.
  selected_live_concept : String?
  /// Active live dictionary named graph ID filter (`None` = All graphs).
  selected_live_dict_graph : String?
  /// Live Knowledge Base loading state per workspace ID.
  knowledge : ReadOnlyArray[(@app.WorkspaceId, KnowledgeLoad)]
  /// Active surface inside the live Knowledge Base (`KbLanding` or `KbReader`).
  kb_surface : KbSurface
  /// Active live Knowledge Base bundle filter (`None` = All bundles).
  selected_live_kb_bundle : @app.SourceId?
  /// Active live Knowledge Base concept-type filter on the landing page (`None` = All types).
  selected_live_kb_type : String?
  /// Currently selected live Knowledge Base document ID.
  selected_live_kb_doc : String?
  /// Collapsed bundle or folder keys in the live Knowledge Base navigation sidebar.
  collapsed_kb_groups : ReadOnlyArray[String]
  /// Collapsed sections on the Knowledge Base and Review landing pages.
  collapsed_landing_sections : ReadOnlyArray[LandingSection]
  /// Live scorecard and Rego SDLC gate evaluation per workspace ID.
  sdlc : ReadOnlyArray[(@app.WorkspaceId, SdlcLoad)]
  /// Multi-workspace projects whose nested workspace list is collapsed in the sidebar.
  collapsed_projects : ReadOnlyArray[@app.ProjectId]
  dialog : Dialog
  /// The choice of the user for a wide window. It stays while the window is small.
  primary_sidebar : PrimarySidebar
  /// Transient panel in a narrow Home window.
  home_panel : HomePanel?
  /// The presentation of the navigation strip in every view.
  sidebar_presentation : SidebarPresentation
  /// Resized width of the desktop primary sidebar in pixels.
  sidebar_width : SidebarWidth
  /// Open/collapsed state of the inner-left Navigation Pane dock slot.
  navigation_pane : NavigationPane
  /// Resized width of the inner-left Navigation Pane in pixels.
  navigation_pane_width : NavigationPaneWidth
  /// Open/collapsed state of the secondary sidebar of the shell.
  secondary_sidebar : SecondarySidebar
  /// The panel of the secondary sidebar that the user selected.
  secondary_panel : SecondaryPanel
  /// Resized width of the secondary sidebar in pixels.
  secondary_sidebar_width : SecondarySidebarWidth
  /// Open/collapsed state of the inner-right Inspector dock slot.
  companion_panel : CompanionPanel
  /// Resized width of the inner-right Inspector dock slot in pixels.
  inspector_width : InspectorWidth
  /// Per-slot active panel role when 2+ panels share one dock slot.
  nav_slot_active : DockPanelRole?
  inspector_slot_active : DockPanelRole?
  secondary_slot_active : DockPanelRole?
  /// The selected panel of the inspector for each perspective, by panel id.
  /// It is in memory only. A missing id selects the first panel.
  inspector_panel_ids : ReadOnlyArray[(Perspective, String)]
  /// Active center-stage surface on the Main Canvas (`PerspectiveSurface` or `ConfigEditorSurface`).
  source_generation : Int32
  main_surface : MainCanvasSurface
  /// The choice of the user for the project header. A missing folder shows it expanded.
  project_header : ProjectHeader
  window : WindowSize
  /// A failure that has no other place, as text for the user.
  notice : String?
  /// Active activity perspective over the open project.
  perspective : Perspective
  /// The selected item of the left strip (design UI-1).
  strip : StripItem
  /// The last view of Delivery, which a return to Delivery opens.
  delivery_view : DeliveryView
  /// Active view inside the Plan perspective.
  plan_view : PlanView
  /// Active document reading mode inside the Review perspective.
  read_mode : ReadMode
  /// Active document ID inside the Review reading packet.
  review_doc : ReviewDocId
  /// Active view inside the Knowledge perspective (`Dictionary`, `KnowledgeBase`, or `Rules`).
  knowledge_view : KnowledgeView
  /// Active named graph filter in Data Dictionary.
  dict_graph : NamedGraphFilter
  /// Active serialization display format in Data Dictionary.
  dict_format : DictFormat
  /// Search query in Data Dictionary.
  dict_query : String
  /// Draft label for adding a local SKOS concept.
  dict_draft_label : String
  /// Draft definition for adding a local SKOS concept.
  dict_draft_def : String
  /// Validation message for the local concept form, if any.
  dict_draft_error : String?
  /// Active source filter in Knowledge Base.
  kb_source : KbSourceFilter
  /// Search query in Knowledge Base.
  kb_query : String
  /// Selected document in Knowledge Base.
  kb_doc : KbDocId
  /// Reading mode in Knowledge Base (`KbStructured`, `KbPreview` or `KbSource`).
  kb_read_mode : KbReadMode
  /// Persisted color scheme.
  color_scheme : ColorScheme
  /// Temporary layout and text choices.
  focus_mode : FocusMode
  reading_style : ReadingStyle
  /// Persisted light/dark/system appearance override.
  appearance : Appearance
  /// Requested contrast, independent of light or dark mode.
  contrast : Contrast
  /// Persisted word-wrap preference for code viewers and editors.
  word_wrap : WordWrap
  /// Persisted toggle for per-section reading time badges.
  section_reading_time : @ui.SectionReadingTime
  /// Persisted master toggle for browser voice narration.
  voice_narration : @ui.VoiceNarration
  /// Persisted playback speed for voice narration.
  speech_rate : @ui.SpeechRate
  /// Persisted browser voice preference for voice narration.
  voice_choice : @ui.VoiceChoice
  /// Browser primary language tag used to prioritize voices in Settings.
  browser_lang : @ui.LanguageTag
  /// Filter search query in Settings -> Reading & Narration voice picker.
  voice_query : String
  /// Active language filter in Settings -> Reading & Narration voice picker.
  voice_lang_filter : @ui.VoiceLangFilter
  /// Active browser voice narration runtime state.
  narration : NarrationState
  /// Cached Markdown reading-time and narration analysis for the open document.
  priv cached_reading : CachedDocumentReading?
  /// Per-diagram zoom levels keyed by diagram block ID (`Fit` when absent).
  diagram_zooms : ReadOnlyArray[(String, DiagramZoom)]
  /// Active full-viewport diagram lightbox overlay, if open.
  diagram_overlay : DiagramOverlay?
  /// Persisted configurable brand mark and display title.
  brand : BrandConfig
  /// Validation feedback from custom brand inputs or uploads.
  brand_error : String?
  /// Effective workbench navigation panel placement (legacy `[ui] nav_panel` mirror).
  nav_panel_placement : @app.NavPanelPlacement
  /// Effective per-panel dock slot assignments resolved under `[ui.panels]`.
  panel_docks : @app.PanelDockConfig
  /// Effective Data Dictionary display settings resolved under `[ui.dictionary]`.
  dictionary_display : @app.DictionaryDisplayConfig
  /// Per-workspace `list_products` replies for the `Products` strip view.
  products : ReadOnlyArray[(@app.WorkspaceId, ProductsLoad)]
  automation : AutomationState
  improvements : Workbench
  feedback_return : FeedbackReturn?
  /// Top-level browse mode in the `Products` strip view (`Catalog`, `Capabilities` or `Roadmap`).
  products_mode : ProductsMode
  /// The Roadmaps and Milestones views of Delivery.
  roadmap : RoadmapState
  /// Isolated `Delivery > Campaigns` state (`hunt-bundle.v1` triage slice).
  campaigns : CampaignsState
  /// Private workflow ledger health checks and the repair screen.
  ledger_repair : LedgerRepairState
  /// Active selection in the `Products` strip view (keyed by stable bundle label + doc path).
  products_selection : ProductsSelection
  /// Active Today role perspective on Home (default `Engineer`).
  setup : Setup
  repository : RepositoryDraft?
  repository_epoch : Int32
  issues : IssueDesk
  claude : ClaudeSettings
  home_persona : HomePersona
  /// Active Home sub-view (`Today` or `MyReviews`).
  home_view : HomeView
  /// Per-project `list_workspace_work` loading states for Today.
  work_loads : ReadOnlyArray[(@app.ProjectId, WorkLoad)]
  /// Per-project monotonic sequence counters guarding out-of-order `list_workspace_work` replies.
  work_epochs : ReadOnlyArray[(@app.ProjectId, Int32)]
  /// Per-project `list_workspace_reviews` loading states for `Home / My reviews`.
  reviews_loads : ReadOnlyArray[(@app.ProjectId, ReviewsLoad)]
  /// Per-project monotonic sequence counters guarding out-of-order `list_workspace_reviews` replies.
  reviews_epochs : ReadOnlyArray[(@app.ProjectId, Int32)]
  /// Composite reference of the selected review request in `Home / My reviews`.
  selected_review : ReviewRef?
  /// Currently selected review revision in `Home / My reviews`.
  selected_review_revision : String?
  /// Whether the Approval revision-comparison view is currently open in `Home / My reviews`.
  approval_view_open : Bool
  /// Whether the expandable `Assignment details` disclosure is open.
  review_details_expanded : Bool
  /// Draft decision/advice note preserved across `StaleRevision` and persona switches.
  review_draft_note : String
  /// Current submission feedback state for the active review request.
  review_submit_state : ReviewSubmitState
  /// Pending or retryable review response operation carrying its retained idempotency key.
  pending_review_submit : PendingReviewSubmit?
  /// Monotonic counter generating per-session operation IDs for review submissions.
  review_submit_seq : Int32
  /// Per-page-load unique client nonce supplied by the host (`crypto.randomUUID()`).
  client_nonce : String
  /// Tracked project filter. None includes the entire suite.
  today_project : @app.ProjectId?
  /// Explicit or retained selection across perspective changes and navigation.
  today_selection : TodayKey?
  /// Focused Today work item ID to return to when `< Back · <ID> in focus` is activated.
  return_to_today_work : String?
  /// Deferred product/capability/knowledge target while its workspace data loads.
  pending_today_nav : PendingTodayNav?
  /// Active detail tab (`Overview` or `Graph`) for a selected product, suite, or standalone component.
  product_detail_tab : ProductDetailTab
  /// Authoring studio, catalog filters, Archive, and Recycle Bin sub-state for `Products`.
  products_authoring : ProductsAuthoringState
  /// Server-resolved `moon-lander-config` UI layout configuration & provenance.
  ui_config : UiConfigLoad
  /// Workspace for which `ui_config` was last requested.
  ui_config_workspace : @app.WorkspaceRef?
  /// Target configuration scope currently selected in Settings for saving UI layout.
  ui_config_scope : @app.UiConfigScope
  /// Inline save status/feedback for UI layout persistence.
  ui_config_save : UiConfigSaveState
  /// Multi-scope editable configuration files for Settings -> Config Editor.
  config_files : ConfigFilesLoad
  /// Active scope selected in the Settings Config Editor.
  config_editor_scope : @app.ConfigFileScope
  /// Unsaved per-scope editor buffers in Settings -> Config Editor.
  config_editor_drafts : ReadOnlyArray[(@app.ConfigFileScope, String)]
  /// Monotonic counter incremented only on programmatic buffer changes (scope
  /// switch, load, revert, template insert) so typing never resets CodeMirror.
  config_editor_version : Int32
  /// Inline save feedback for Settings -> Config Editor.
  config_file_save : ConfigFileSaveState
  /// Pending line jump for the config editor triggered from `Problems`
  /// navigation (design NAV-2).
  focused_config_line : FocusedConfigLine?
  /// Pending configuration problem file path to recheck once `ConfigFilesLoaded`
  /// resolves the actual target file for its scope (design NAV-2).
  pending_config_problem : PendingConfigProblem?
  /// Monotonic counter for `focused_config_line` requests.
  next_config_line_request : Int32
  /// Full-page Settings overlay state.
  settings : SettingsSurface
  /// Immutable Back/Forward shell navigation history.
  history : NavHistory
  /// The page read the address that it opened with, or not yet. See
  /// `Model::visit`.
  start_address : StartAddress
  /// Isolated local preview state per project ID.
  mockups : ReadOnlyArray[(@app.ProjectId, MockupWorkspace)]
  /// Bounded server/client diagnostics monitor state.
  diagnostics : DiagnosticsState
  /// The problems of the workspaces, and the state of the `Problems` tab.
  problems : ProblemsState
  /// Active viewport-positioned hover detail popover for a primary sidebar card.
  sidebar_hover : SidebarHoverPopover?
  /// Monotonic correlation ID for in-flight workspace lifecycle dialog RPCs.
  next_mutation_id : Int64
  /// The comments of the workspaces, the text of the open document and the
  /// drafts of comments.
  comments : CommentsState
  /// Resource views of workspace documents for Structured mode (UI-2, UI-5).
  resource_views : ResourceViewsState
  /// Scorecards and `Scoring` tab state for workspace documents and items.
  scorecards : ScorecardsState
  /// Rule plans, selection, and filter state for the `Rules` view (UI-2).
  rule_plans : RulePlansState
  /// AI Agent Sessions drawer, composer, streaming transcript, and proposal state (`UI-1`, `UI-2`).
  agents : AgentsState
  /// Delivery -> Review `Delivery checks` state guarded by per-workspace request epochs.
  decision : DecisionState
  /// The profiles of the account item (design ACC-2).
  profiles : ProfilesLoad
  /// The profile that the user chose. The browser keeps it.
  chosen_profile : @app.ProfileId?
  /// The account menu is open. The page tells it after each change.
  account_menu_open : Bool
  /// The runs of each project for Home and Delivery (design UI-2, UI-4).
  read_epoch : Int32
  run_queue : ReadOnlyArray[@app.ProjectId]
  run_epoch : Int32
  discovery : @app.ProjectId?
  recent_workspaces : ReadOnlyArray[@app.WorkspaceId]
  runs : ReadOnlyArray[(@app.ProjectId, RunsLoad)]
  /// The page is in view or hidden, as the browser tells it.
  page_visibility : PageVisibility
  /// The run of the open project that the user selected in the list column of
  /// Delivery, when no workspace has its branch. Another open project or
  /// workspace clears it.
  selected_run : RunKey?
  /// The offset of the local time of the browser, for the times of Home.
  utc_offset : UtcOffset
  /// The folder of parked runs is open or closed. The browser keeps it.
  parked_folder : ParkedFolder
  /// Governance state for Attestations and Feature Flags in Settings.
  governance : GovernanceState
}

///|
pub extend Model with Eq::{equal, not_equal}

///|
pub extend Model with @debug.Debug::{to_repr}

///|
/// The state of a view before its first connection.
pub fn Model::Model(
  surface~ : @app.Surface,
  instance~ : @app.InstanceName,
  build~ : @contracts.BuildIdentity = @contracts.BuildIdentity::current(),
  origin~ : String = "",
  default_icon_url~ : String? = None,
  primary_sidebar~ : PrimarySidebar,
  sidebar_presentation~ : SidebarPresentation = IconsAndNames,
  sidebar_width~ : SidebarWidth = SidebarWidth::default(),
  navigation_pane~ : NavigationPane = NavigationShown,
  navigation_pane_width~ : NavigationPaneWidth = NavigationPaneWidth::default(),
  secondary_sidebar~ : SecondarySidebar = SecondaryByPerspective,
  secondary_panel~ : SecondaryPanel = PerspectivePanel,
  secondary_sidebar_width~ : SecondarySidebarWidth = SecondarySidebarWidth::default(),
  companion_panel~ : CompanionPanel = CompanionShown,
  inspector_width~ : InspectorWidth = InspectorWidth::default(),
  project_header~ : ProjectHeader = HeaderExpanded,
  window~ : WindowSize,
  color_scheme~ : ColorScheme = Moonrockz,
  appearance~ : Appearance = System,
  contrast~ : Contrast = System,
  word_wrap~ : WordWrap = WordWrap::default(),
  section_reading_time~ : @ui.SectionReadingTime = @ui.SectionReadingTime::default(),
  voice_narration~ : @ui.VoiceNarration = @ui.VoiceNarration::default(),
  speech_rate~ : @ui.SpeechRate = @ui.SpeechRate::default(),
  voice_choice~ : @ui.VoiceChoice = @ui.VoiceChoice::default(),
  browser_lang~ : @ui.LanguageTag = @ui.LanguageTag::default(),
  brand~ : BrandConfig = BrandConfig::default(),
  client_nonce~ : String = "default",
  chosen_profile~ : @app.ProfileId? = None,
  utc_offset~ : UtcOffset = UtcOffset::utc(),
  parked_folder~ : ParkedFolder = FolderClosed,
  bottom_panel~ : BottomPanelPrefs = BottomPanelPrefs::default(),
) -> Model {
  // The first page is Home (spec "Home opens on Today").
  let initial_target = NavTarget(
    route=NoRoute,
    strip=Home,
    perspective=Plan,
    plan_view=Board,
    review_doc=Spec,
  )
  {
    connection: Connecting,
    surface,
    instance,
    build,
    origin,
    default_icon_url,
    info: None,
    projects: None,
    open_place: NoRoute,
    workspaces: [],
    sources: [],
    intents: [],
    selected_live_intent: None,
    process_view: Automation,
    workflow_origin: None,
    workflow_diagram: StateMachine,
    workflow_zoom: @diagrams.ZoomPercent::clamped(100),
    stage_inspection: FollowWork,
    live_inspector: LiveInspectorClosed,
    inspector_dock: Floating,
    live_review_target: ActiveChangePacket,
    review_surface: ReviewLanding,
    review_landing_query: "",
    review_files: ReviewFilesState::initial(),
    review_landing_domain: None,
    selected_live_doc: 0,
    review_change_picker_open: false,
    review_change_query: "",
    plan_specs_query: "",
    plan_specs_layout: SmallCards,
    plan_specs_panel_cols: TwoCols,
    plan_intents_query: "",
    plan_intents_layout: SmallCards,
    plan_intents_panel_cols: TwoCols,
    dictionaries: [],
    selected_live_concept: None,
    selected_live_dict_graph: None,
    knowledge: [],
    kb_surface: KbLanding,
    selected_live_kb_bundle: None,
    selected_live_kb_type: None,
    selected_live_kb_doc: None,
    collapsed_kb_groups: [],
    collapsed_landing_sections: [],
    sdlc: [],
    collapsed_projects: [],
    dialog: NoDialog,
    primary_sidebar,
    sidebar_presentation,
    sidebar_width,
    navigation_pane,
    navigation_pane_width,
    secondary_sidebar,
    secondary_panel,
    secondary_sidebar_width,
    companion_panel,
    inspector_width,
    home_panel: None,
    nav_slot_active: None,
    inspector_slot_active: None,
    secondary_slot_active: None,
    inspector_panel_ids: [],
    main_surface: PerspectiveSurface,
    project_header,
    window,
    notice: None,
    perspective: Plan,
    strip: Home,
    delivery_view: DeliveryBuild,
    plan_view: Board,
    read_mode: Structured,
    review_doc: Spec,
    knowledge_view: Dictionary,
    dict_graph: AllGraphs,
    dict_format: DictStructured,
    dict_query: "",
    dict_draft_label: "",
    dict_draft_def: "",
    dict_draft_error: None,
    kb_source: AllKbSources,
    kb_query: "",
    kb_doc: KbPciRunbook,
    kb_read_mode: KbStructured,
    color_scheme,
    focus_mode: Work(Workspace),
    reading_style: ReadingStyle::initial(),
    appearance,
    contrast,
    word_wrap,
    section_reading_time,
    voice_narration,
    speech_rate,
    voice_choice,
    browser_lang,
    voice_query: "",
    voice_lang_filter: PreferredLanguage,
    narration: NarrationState::initial(),
    cached_reading: None,
    diagram_zooms: [],
    diagram_overlay: None,
    brand,
    brand_error: None,
    nav_panel_placement: @app.NavPanelPlacement::default(),
    panel_docks: @app.PanelDockConfig::default(),
    dictionary_display: @app.DictionaryDisplayConfig::default(),
    products: [],
    automation: AutomationState::initial(),
    improvements: Workbench::initial(),
    feedback_return: None,
    products_mode: Catalog,
    roadmap: RoadmapState::initial(),
    campaigns: CampaignsState::initial(),
    ledger_repair: LedgerRepairState::initial(),
    products_selection: LandscapeGraph,
    setup: Setup::initial(),
    repository: None,
    repository_epoch: 0,
    home_persona: Engineer,
    home_view: Today,
    issues: IssueDesk::initial(),
    claude: ClaudeSettings::initial(),
    work_loads: [],
    work_epochs: [],
    reviews_loads: [],
    reviews_epochs: [],
    selected_review: None,
    selected_review_revision: None,
    approval_view_open: false,
    review_details_expanded: false,
    review_draft_note: "",
    review_submit_state: SubmitIdle,
    pending_review_submit: None,
    review_submit_seq: 0,
    client_nonce,
    today_project: None,
    today_selection: None,
    return_to_today_work: None,
    pending_today_nav: None,
    product_detail_tab: Overview,
    products_authoring: ProductsAuthoringState::initial(),
    ui_config: Idle,
    ui_config_workspace: None,
    ui_config_scope: LocalProject,
    ui_config_save: UiConfigSaveIdle,
    config_files: Idle,
    config_editor_scope: Project,
    config_editor_drafts: [],
    config_editor_version: 0,
    config_file_save: ConfigFileSaveIdle,
    focused_config_line: None,
    pending_config_problem: None,
    source_generation: 0,
    next_config_line_request: 0,
    settings: Closed,
    history: NavHistory(initial_target),
    start_address: AddressAwaited,
    mockups: [],
    diagnostics: DiagnosticsState::restored(bottom_panel),
    problems: ProblemsState::initial(),
    sidebar_hover: None,
    next_mutation_id: 1L,
    comments: CommentsState::initial(),
    resource_views: ResourceViewsState::initial(),
    scorecards: ScorecardsState::initial(),
    rule_plans: RulePlansState::initial(),
    agents: AgentsState::initial(client_nonce~),
    decision: DecisionState::initial(),
    profiles: Idle,
    chosen_profile,
    account_menu_open: false,
    run_queue: [],
    read_epoch: 0,
    run_epoch: 0,
    discovery: None,
    recent_workspaces: [],
    runs: [],
    page_visibility: PageVisible,
    selected_run: None,
    utc_offset,
    parked_folder,
    governance: GovernanceState::initial(),
  }
}

///|
/// The project ID in the current route, if any.
pub fn Model::open_id(self : Model) -> @app.ProjectId? {
  self.open_place.project()
}

///|
/// The active workspace ID in the current route, if any.
pub fn Model::active_workspace_id(self : Model) -> @app.WorkspaceId? {
  self.open_place.workspace()
}

///|
/// The route of the address of the page: `HomeRoute` while the strip item `Home`
/// is selected, and the open place otherwise. The other strip items have no
/// route of their own (design UI-3).
pub fn Model::route(self : Model) -> Route {
  match self.strip {
    Home => HomeRoute
    Products | Intent | Delivery | Knowledge | Agents | Process | People =>
      self.open_place
  }
}

///|
/// Opening a place from Home reveals the perspective. The other views
/// follow the selected project or workspace.
fn Model::strip_for_place(self : Model) -> StripItem {
  match self.strip {
    Home => StripItem::of_perspective(self.perspective)
    Products | Intent | Delivery | Knowledge | Agents | Process | People =>
      self.strip
  }
}

///|
/// The current shell location captured as a `NavTarget`.
fn Model::nav_target(self : Model) -> NavTarget {
  NavTarget(
    route=self.open_place,
    planning=self.planning_location(),
    strip=self.strip,
    perspective=self.perspective,
    plan_view=self.plan_view,
    process_view=if self.strip is Process {
      self.process_view
    } else {
      Automation
    },
    review_doc=self.review_doc,
    knowledge_view=self.knowledge_view,
  )
}

///|
/// True when the selected item shows a perspective of the open place.
fn Model::strip_shows_place(self : Model) -> Bool {
  self.strip.perspective(self.delivery_view) is Some(_)
}

///|
/// The model with `target` in the history, as a step that opens a place sets it.
/// The target is a new entry, so Back goes to the place before it, also to Home.
/// Before the page read the address that it opened with, the target takes the
/// position of the first entry, because the user did not see that entry (design
/// UI-3).
fn Model::visit(self : Model, target : NavTarget) -> Model {
  let history = match self.start_address {
    AddressAwaited => self.history.replace_current(target)
    AddressRead => self.history.push(target)
  }
  { ..self, history, start_address: AddressRead, }
}

///|
/// Shows the open place again. From Home this returns to the perspective
/// and adds a history entry. Project-specific views keep their selection.
/// When the strip shows the place already, the step only closes the settings.
fn Model::show_place_again(self : Model) -> (Model, Array[Effect]) {
  guard !self.strip_shows_place() else {
    if self.settings is Open(_) {
      ({ ..self, settings: Closed, }, [])
    } else {
      (self, [])
    }
  }
  let moved = { ..self, strip: self.strip_for_place(), }
  let next = {
    ..moved.visit(moved.nav_target()),
    settings: Closed,
    diagram_overlay: None,
    live_inspector: LiveInspectorClosed,
  }
  let effects : Array[Effect] = if next.route() != self.route() {
    [PushHash(next.route())]
  } else {
    []
  }
  (next, effects)
}

///|
/// The model with this perspective, the strip item of the perspective and the last
/// view of Delivery (design UI-1). Each step that changes the perspective calls it.
fn Model::with_perspective(self : Model, perspective : Perspective) -> Model {
  {
    ..self,
    roadmap: { ..self.roadmap, planning: false, },
    perspective,
    strip: StripItem::of_perspective(perspective),
    delivery_view: DeliveryView::of_perspective(perspective).unwrap_or(
      self.delivery_view,
    ),
  }
}

///|
/// Returns true when the project's nested workspace tree is collapsed in the sidebar.
pub fn Model::is_project_collapsed(self : Model, id : @app.ProjectId) -> Bool {
  self.collapsed_projects.contains(id)
}

///|
/// Returns a new model with the project's sidebar collapse state flipped.
fn Model::toggle_project_collapsed(self : Model, id : @app.ProjectId) -> Model {
  let next : Array[@app.ProjectId] = []
  let mut removed = false
  for item in self.collapsed_projects {
    if item == id {
      removed = true
    } else {
      next.push(item)
    }
  }
  if !removed {
    next.push(id)
  }
  { ..self, collapsed_projects: ReadOnlyArray::from_array(next), }
}

///|
/// Returns true when the given project is currently open and has more than one
/// loaded workspace.
pub fn Model::is_open_multi_workspace(
  self : Model,
  id : @app.ProjectId,
) -> Bool {
  self.open_id() == Some(id) &&
  self.workspace_load(id) is Some(Ready(Populated(set))) &&
  set.length() > 1
}

///|
/// Converts the active brand mark into the UI emblem representation using the
/// startup default icon URL when available.
pub fn Model::brand_emblem(self : Model) -> @ui.BrandEmblemKind {
  self.brand.mark.emblem_kind(default_icon_url=self.default_icon_url)
}

///|
/// Returns the live workspace loading state for a project, if loaded or loading.
pub fn Model::workspace_load(
  self : Model,
  id : @app.ProjectId,
) -> WorkspaceLoad? {
  match self.workspaces.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => Some(load)
    None => None
  }
}

///|
/// Returns the live workspace loading state for the open project, if any.
pub fn Model::open_workspaces(self : Model) -> WorkspaceLoad? {
  self.open_id().bind(id => self.workspace_load(id))
}

///|
/// Returns the active `@app.Workspace` of the open project when populated.
pub fn Model::active_workspace_value(self : Model) -> @app.Workspace? {
  match self.open_workspaces() {
    Some(Ready(Populated(set))) =>
      match self.active_workspace_id().bind(id => set.get(id)) {
        Some(ws) => Some(ws)
        None => Some(set.default_workspace())
      }
    _ => None
  }
}

///|
/// Reports whether `workspace_id` is the primary (default) checkout of `project_id`
/// (failing closed to `true` until the workspace set has loaded).
pub fn Model::is_default_workspace(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
) -> Bool {
  match self.workspace_load(project_id) {
    Some(Ready(Populated(set))) => set.default_id() == workspace_id
    _ => true
  }
}

///|
/// The folder of the active workspace, or of the open project before its workspaces load.
fn Model::open_folder(self : Model) -> @app.FolderState {
  match (self.active_workspace_value(), self.open_project()) {
    (Some(workspace), _) => workspace.folder
    (None, Some(project)) => project.folder
    (None, None) => Present
  }
}

///|
/// The user can collapse and expand the project header: the main area shows it, and
/// its folder is there. A missing folder keeps the header expanded, because the header
/// has the warning and the control that removes the project.
pub fn Model::can_change_project_header(self : Model) -> Bool {
  self.shows_perspective() && self.open_folder() is Present
}

///|
/// The state of the project header that the user sees.
pub fn Model::shown_project_header(self : Model) -> ProjectHeader {
  if self.can_change_project_header() {
    self.project_header
  } else {
    HeaderExpanded
  }
}

///|
/// Reports whether perspective tabs should be shown and enabled for the open project.
/// Hidden when no project is open or when the open project has zero or unavailable
/// workspaces.
pub fn Model::has_perspectives(self : Model) -> Bool {
  guard self.open_project() is Some(_) else { return false }
  match self.open_workspaces() {
    Some(Ready(Empty)) | Some(Ready(Unavailable(..))) | Some(Failed(_)) => false
    None | Some(Loading) | Some(Ready(Populated(_))) => true
  }
}

///|
/// Reports whether the main area shows a perspective of the open project: the open
/// project has perspectives, and the strip item opens one.
pub fn Model::shows_perspective(self : Model) -> Bool {
  !self.delivery_planning() &&
  self.has_perspectives() &&
  self.strip.perspective(self.delivery_view) is Some(_)
}

///|
/// Updates or inserts the workspace loading state for one project purely.
fn Model::with_workspace_load(
  self : Model,
  id : @app.ProjectId,
  load : WorkspaceLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.ProjectId, WorkspaceLoad)] = []
  for pair in self.workspaces {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, workspaces: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the live composed source loading state for one workspace ID.
pub fn Model::sources_load(self : Model, id : @app.WorkspaceId) -> SourcesLoad {
  match self.sources.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// Returns the live composed source loading state for the active workspace, or
/// `Idle` when no populated workspace is active.
pub fn Model::active_sources_load(self : Model) -> SourcesLoad {
  match self.active_workspace_value() {
    Some(ws) => self.sources_load(ws.id)
    None => Idle
  }
}

///|
/// Updates or inserts the composed source loading state for one workspace purely.
fn Model::with_sources_load(
  self : Model,
  id : @app.WorkspaceId,
  load : SourcesLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.WorkspaceId, SourcesLoad)] = []
  for pair in self.sources {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, sources: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the live canonical intent loading state for one workspace ID.
pub fn Model::intent_load(self : Model, id : @app.WorkspaceId) -> IntentLoad {
  match self.intents.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// Returns the live canonical intent loading state for the active workspace.
pub fn Model::active_intent_load(self : Model) -> IntentLoad {
  match self.active_workspace_value() {
    Some(ws) => self.intent_load(ws.id)
    None => Idle
  }
}

///|
/// Returns the live `WorkspaceIntent` of the active workspace once loaded
/// (including empty workspaces so real workspaces never fall back to fake
/// mockup items).
pub fn Model::active_live_intent(self : Model) -> @app.WorkspaceIntent? {
  match self.active_intent_load() {
    Ready(intent) => Some(intent)
    Idle | Loading | Failed(_) => None
  }
}

///|
/// Returns `true` when the live Change & Gate Inspector sheet is open.
pub fn Model::is_live_inspector_open(self : Model) -> Bool {
  self.live_inspector is LiveInspectorOpen(..)
}

///|
/// Returns the inspected live change item ID when the live Change & Gate Inspector is open.
pub fn Model::live_inspector_item_id(self : Model) -> String? {
  match self.live_inspector {
    LiveInspectorOpen(item_id~, ..) => Some(item_id)
    LiveInspectorClosed => None
  }
}

///|
/// Returns the four concrete loading stages for a workspace so loading cards
/// can display determinate progress (`done / 4`) instead of a static message.
pub fn Model::workspace_loading_stages(
  self : Model,
  workspace_id : @app.WorkspaceId,
) -> ReadOnlyArray[@ui.LoadingStage] {
  let src_status : @ui.LoadingStageStatus = match
    self.sources_load(workspace_id) {
    Idle => StagePending
    Loading => StageActive
    Ready(_) => StageDone
    Failed(_) => StageFailed
  }
  let intent_status : @ui.LoadingStageStatus = match
    self.intent_load(workspace_id) {
    Idle => StagePending
    Loading => StageActive
    Ready(_) => StageDone
    Failed(_) => StageFailed
  }
  let sdlc_status : @ui.LoadingStageStatus = match
    self.sdlc_load(workspace_id) {
    Idle => StagePending
    Loading => StageActive
    Ready(_) => StageDone
    Failed(_) => StageFailed
  }
  let dict_status : @ui.LoadingStageStatus = match
    self.dictionary_load(workspace_id) {
    Idle => StagePending
    Loading => StageActive
    Ready(_) => StageDone
    Failed(_) => StageFailed
  }
  let kb_status : @ui.LoadingStageStatus = match
    self.knowledge_load(workspace_id) {
    Idle => StagePending
    Loading => StageActive
    Ready(_) => StageDone
    Failed(_) => StageFailed
  }
  [
    { label: "Workspace sources", status: src_status, },
    { label: "OpenSpec intent", status: intent_status, },
    { label: "SDLC gates", status: sdlc_status, },
    { label: "Data Dictionary", status: dict_status, },
    { label: "Knowledge Base", status: kb_status, },
  ]
}

///|
/// Clears any in-flight `Loading` flags when the server connection is lost so
/// reconnecting never skips re-issuing interrupted RPCs.
fn Model::clear_in_flight_loads(self : Model) -> Model {
  {
    ..self,
    workspaces: self.workspaces.filter(pair => !(pair.1 is Loading)),
    sources: self.sources.filter(pair => !(pair.1 is Loading)),
    intents: self.intents.filter(pair => !(pair.1 is Loading)),
    dictionaries: self.dictionaries.filter(pair => !(pair.1 is Loading)),
    knowledge: self.knowledge.filter(pair => !(pair.1 is Loading)),
    sdlc: self.sdlc.filter(pair => !(pair.1 is Loading)),
    runs: ReadOnlyArray::from_array(
      self.runs
      .iter()
      .filter_map(pair => {
        match pair.1 {
          Waiting(Some(reply)) => Some((pair.0, Received(reply)))
          Waiting(None) => None
          Received(_) => Some(pair)
        }
      })
      .collect(),
    ),
    profiles: if self.profiles is Loading {
      Idle
    } else {
      self.profiles
    },
    diagnostics: self.diagnostics.clear_in_flight(),
    problems: self.problems.disconnected(),
    comments: self.comments.clear_in_flight(),
    resource_views: self.resource_views.clear_in_flight(),
    scorecards: self.scorecards.clear_in_flight(),
    rule_plans: self.rule_plans.clear_in_flight(),
    agents: self.agents.on_transport_dropped(),
    roadmap: self.roadmap.on_connection_lost(),
    ledger_repair: self.ledger_repair.on_connection_lost(),
    decision: self.decision.clear_in_flight(),
  }
}

///|
/// Returns the selected live `WireIntentItem`, falling back to the first item.
pub fn Model::selected_live_intent_item(
  self : Model,
  intent : @app.WorkspaceIntent,
) -> @app.WireIntentItem? {
  match self.selected_live_intent {
    Some(id) =>
      match intent.items.iter().find_first(item => item.id == id) {
        Some(found) => Some(found)
        None if self.strip is Process || self.feedback_return is Some(_) => None
        None => intent.items.get(0)
      }
    None if self.feedback_return is Some(link) => link.resolve(intent)
    None => intent.items.get(0)
  }
}

///|
/// Returns `true` when Review should render the workspace's committed Main
/// Specifications rather than an active change reading packet.
pub fn Model::resolves_current_specs_review(
  self : Model,
  intent : @app.WorkspaceIntent,
) -> Bool {
  (self.live_review_target is CurrentSpecifications && !intent.specs.is_empty()) ||
  self.selected_live_intent_item(intent) is None
}

///|
/// Updates or inserts the canonical intent loading state for one workspace purely.
fn Model::with_intent_load(
  self : Model,
  id : @app.WorkspaceId,
  load : IntentLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.WorkspaceId, IntentLoad)] = []
  for pair in self.intents {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, intents: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the live RDF Data Dictionary loading state for one workspace ID.
pub fn Model::dictionary_load(
  self : Model,
  id : @app.WorkspaceId,
) -> DictionaryLoad {
  match self.dictionaries.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// Returns the live RDF Data Dictionary loading state for the active workspace.
pub fn Model::active_dictionary_load(self : Model) -> DictionaryLoad {
  match self.active_workspace_value() {
    Some(ws) => self.dictionary_load(ws.id)
    None => Idle
  }
}

///|
/// Returns the live `WorkspaceDictionary` of the active workspace once loaded
/// (including empty dictionaries so real workspaces never fall back to fake
/// mockup concepts).
pub fn Model::active_live_dictionary(self : Model) -> @app.WorkspaceDictionary? {
  match self.active_dictionary_load() {
    Ready(dict) => Some(dict)
    Idle | Loading | Failed(_) => None
  }
}

///|
/// Updates or inserts the live RDF Data Dictionary loading state purely.
fn Model::with_dictionary_load(
  self : Model,
  id : @app.WorkspaceId,
  load : DictionaryLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.WorkspaceId, DictionaryLoad)] = []
  for pair in self.dictionaries {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, dictionaries: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the live Knowledge Base loading state for one workspace ID.
pub fn Model::knowledge_load(
  self : Model,
  id : @app.WorkspaceId,
) -> KnowledgeLoad {
  match self.knowledge.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// Returns the live Knowledge Base loading state for the active workspace.
pub fn Model::active_knowledge_load(self : Model) -> KnowledgeLoad {
  match self.active_workspace_value() {
    Some(ws) => self.knowledge_load(ws.id)
    None => Idle
  }
}

///|
/// Returns the live `WorkspaceKnowledge` of the active workspace once loaded.
pub fn Model::active_live_knowledge(self : Model) -> @app.WorkspaceKnowledge? {
  match self.active_knowledge_load() {
    Ready(kb) => Some(kb)
    Idle | Loading | Failed(_) => None
  }
}

///|
/// Returns whether a bundle or folder group key is collapsed in the Knowledge Base sidebar.
pub fn Model::is_kb_group_collapsed(self : Model, key : String) -> Bool {
  self.collapsed_kb_groups.contains(key)
}

///|
/// Returns whether a section on the Knowledge Base or Review landing page is collapsed.
pub fn Model::is_landing_section_collapsed(
  self : Model,
  section : LandingSection,
) -> Bool {
  self.collapsed_landing_sections.contains(section)
}

///|
/// Updates or inserts the live Knowledge Base loading state purely.
fn Model::with_knowledge_load(
  self : Model,
  id : @app.WorkspaceId,
  load : KnowledgeLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.WorkspaceId, KnowledgeLoad)] = []
  for pair in self.knowledge {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, knowledge: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the live SDLC evaluation loading state for one workspace ID.
pub fn Model::sdlc_load(self : Model, id : @app.WorkspaceId) -> SdlcLoad {
  match self.sdlc.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// Returns the live SDLC evaluation loading state for the active workspace.
pub fn Model::active_sdlc_load(self : Model) -> SdlcLoad {
  match self.active_workspace_value() {
    Some(ws) => self.sdlc_load(ws.id)
    None => Idle
  }
}

///|
/// Returns the live `WorkspaceSdlc` of the active workspace when loaded.
pub fn Model::active_live_sdlc(self : Model) -> @app.WorkspaceSdlc? {
  match self.active_sdlc_load() {
    Ready(eval) => Some(eval)
    _ => None
  }
}

///|
/// Builds a `PersistWorkspaceWorkflow` server call when connected with an active
/// populated workspace so Settings workflow changes save to `.mission-control/workflow.toml`.
fn Model::persist_workflow_effect(self : Model) -> Array[Effect] {
  guard self.connection is Connected else { return [] }
  match (self.open_id(), self.active_workspace_value()) {
    (Some(project_id), Some(active_ws)) => {
      let ws = self.active_mockup()
      [
        Call(
          PersistWorkspaceWorkflow({
            workspace: { project: project_id, workspace: active_ws.id, },
            preset: ws.preset().id(),
            min_scorecard: ws.min_scorecard().value(),
            require_security_gate: ws.has_security_gate(),
          }),
        ),
      ]
    }
    _ => []
  }
}

///|
/// Updates or inserts the live SDLC loading state purely.
fn Model::with_sdlc_load(
  self : Model,
  id : @app.WorkspaceId,
  load : SdlcLoad,
) -> Model {
  let mut replaced = false
  let next : Array[(@app.WorkspaceId, SdlcLoad)] = []
  for pair in self.sdlc {
    if pair.0 == id {
      next.push((id, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((id, load))
  }
  { ..self, sdlc: ReadOnlyArray::from_array(next), }
}

///|
/// Returns the isolated mockup workspace for the currently open project, or the
/// default seed when no project-specific edits exist yet.
pub fn Model::active_mockup(self : Model) -> MockupWorkspace {
  match self.open_project() {
    Some(project) =>
      match self.mockups.iter().find_first(pair => pair.0 == project.id) {
        Some((_, ws)) => ws
        None => MockupWorkspace::seed()
      }
    None => MockupWorkspace::seed()
  }
}

///|
/// Updates the isolated mockup workspace for the currently open project purely.
fn Model::update_active_mockup(
  self : Model,
  f : (MockupWorkspace) -> MockupWorkspace,
) -> Model {
  guard self.open_project() is Some(project) else { self }
  let pid = project.id
  let current = self.active_mockup()
  let updated = f(current)
  let mut replaced = false
  let next_entries : Array[(@app.ProjectId, MockupWorkspace)] = []
  for pair in self.mockups {
    if pair.0 == pid {
      next_entries.push((pid, updated))
      replaced = true
    } else {
      next_entries.push(pair)
    }
  }
  if !replaced {
    next_entries.push((pid, updated))
  }
  { ..self, mockups: ReadOnlyArray::from_array(next_entries), }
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
  self.open_id().bind(id => self.find(id))
}

///|
/// The name of the instance, if it is not `stable`.
pub fn Model::other_instance(self : Model) -> String? {
  guard self.instance != @app.InstanceName::of_channel(Stable) else { None }
  Some(self.instance.to_string())
}

///|
/// The view ended: it does not connect again, and its state does not change.
pub fn Model::is_over(self : Model) -> Bool {
  self.connection is (Restarted | Stopped)
}

///|
/// The address of the strip item `Home`.
let home_hash : String = "#/home"

///|
/// The part of an address before the ID of a project.
let project_hash : String = "#/projects/"

///|
/// Decodes percent-encoded colons (`%3A` / `%3a`) in a URN hash segment.
fn decode_urn_segment(text : String) -> String {
  text.replace_all(old="%3A", new=":").replace_all(old="%3a", new=":")
}

///|
/// Parses a URL hash fragment into a typed `Route`:
/// - `#/home` -> `HomeRoute`
/// - `#/projects/<project-urn>` -> `ProjectRoute`
/// - `#/projects/<project-urn>/workspaces/<workspace-urn>` -> `WorkspaceRoute`
/// - anything else -> `NoRoute`
pub fn parse_route(hash : String) -> Route {
  let clean_hash = match hash.split_once("?") {
    Some((prefix, _)) => prefix.to_owned()
    None => hash
  }
  guard clean_hash != home_hash else { return HomeRoute }
  guard clean_hash.strip_prefix(project_hash) is Some(rest) else {
    return NoRoute
  }
  match rest.split_once("/workspaces/") {
    Some((proj_part, ws_part)) => {
      if proj_part.contains("/") || ws_part.contains("/") {
        return NoRoute
      }
      let proj_text = decode_urn_segment(proj_part.to_owned())
      let ws_text = decode_urn_segment(ws_part.to_owned())
      let proj = @app.ProjectId(proj_text) catch { _ => return NoRoute }
      let ws = @app.WorkspaceId(ws_text) catch { _ => return NoRoute }
      WorkspaceRoute(proj, ws)
    }
    None => {
      if rest.contains("/") {
        return NoRoute
      }
      let proj_text = decode_urn_segment(rest.to_owned())
      let proj = @app.ProjectId(proj_text) catch { _ => return NoRoute }
      ProjectRoute(proj)
    }
  }
}

///|
/// Formats a typed `Route` as its canonical URL hash fragment.
pub fn Route::to_hash(self : Route) -> String {
  match self {
    NoRoute => "#/"
    HomeRoute => home_hash
    ProjectRoute(id) => "\{project_hash}\{id}"
    WorkspaceRoute(proj, ws) => "\{project_hash}\{proj}/workspaces/\{ws}"
  }
}

///|
/// The project in the fragment of an address, such as `#/projects/urn:mc:proj:docs-01234567`.
pub fn project_of_hash(hash : String) -> @app.ProjectId? {
  parse_route(hash).project()
}

///|
/// The fragment of the address of a project, or of no project.
pub fn hash_of_project(project : @app.ProjectId?) -> String {
  match project {
    Some(id) => Route::ProjectRoute(id).to_hash()
    None => Route::NoRoute.to_hash()
  }
}

///|
/// What happens to a view.
pub(all) enum Msg {
  /// Enter, leave or adjust a focused layout.
  FocusChanged(FocusAction)
  Automation(AutomationMsg)
  /// Governance operations for Attestations and Feature Flags in Settings.
  Governance(GovernanceMsg)
  Improvements(WorkbenchMsg)
  SetupChanged(SetupEvent)
  RepositoryChanged(RepositoryEvent)
  ScopedReply(Int32, Msg)
  ActivityReply(Int32, Msg)
  DiscoverActivity(@app.ProjectId)
  ReturnToTracked
  TrackedListed(@app.ProjectId, @app.TrackedRuns)
  ConnectionChanged(ConnectionState)
  /// The view cannot try to connect. The text is for the user.
  ConnectionFailed(String)
  InfoRead(@app.AppInfo)
  /// The server gave its list, as a reply or as an event.
  ProjectsListed(ReadOnlyArray[@app.Project])
  /// The server gave the profiles of the account item.
  ProfilesListed(@app.Profiles)
  /// Reading the profiles failed.
  ProfilesFailed(String)
  /// The user chose a profile in the account menu.
  ProfileChosen(@app.ProfileId)
  /// The account menu opened or closed.
  AccountMenuChanged(Bool)
  /// The server gave the runs of a project.
  RunsListed(@app.ProjectId, @app.ProjectRuns)
  /// The call of the runs of a project failed. The text is for the user.
  RunsFailed(@app.ProjectId, String)
  /// The refresh timer of Home fired (design UI-4).
  HomeRefreshDue
  /// The page came into view or was hidden.
  PageVisibilityChanged(PageVisibility)
  /// The user selected a run in the list column of Delivery.
  RunSelected(RunKey)
  /// The user selected `Show` for a run of a project on Home.
  RunShown(@app.ProjectId, RunKey)
  /// The user opened or closed the folder of parked runs.
  SetParkedFolder(ParkedFolder)
  /// The server returned live workspaces for one project.
  WorkspacesListed(@app.ProjectId, @app.ProjectWorkspaces)
  /// Live workspaces for one project changed on the server.
  WorkspacesChanged(@app.WorkspacesChanged)
  /// Loading workspaces for one project failed.
  WorkspacesFailed(@app.ProjectId, String)
  /// The server returned live composed sources for one workspace.
  SourcesListed(@app.WorkspaceId, @app.WorkspaceSources)
  /// Loading composed sources for one workspace failed.
  SourcesFailed(@app.WorkspaceId, String)
  /// The server returned live canonical intent for one workspace.
  IntentListed(@app.WorkspaceId, @app.WorkspaceIntent)
  /// Loading canonical intent for one workspace failed.
  IntentFailed(@app.WorkspaceId, String)
  /// Selects one live OpenSpec intent item by ID.
  LiveIntentSelected(String)
  /// Selects a live OpenSpec change and opens the live Change & Gate Inspector sheet.
  LiveIntentOpened(String, String)
  /// Open the workflow from the Plan header or a lane.
  WorkflowOpened(@app.WireStageId?)
  /// Select a tab within Process.
  ProcessViewChosen(ProcessView)
  /// Switch diagrams without adding a history entry.
  WorkflowDiagramChosen(WorkflowDiagram)
  /// Change the size of the workflow diagram.
  WorkflowZoomChanged(@diagrams.ZoomPercent)
  /// Move keyboard focus without selecting a stage.
  FocusWorkflowStage(@app.WireStageId)
  /// Close the stage details and return focus to the stage.
  StageDismissed
  /// Inspect a stage without opening or selecting a work item.
  PlanStageChosen(@app.WireStageId)
  /// Closes the live Change & Gate Inspector sheet and restores focus to its trigger.
  CloseLiveInspector
  /// Toggles the Change & Gate Inspector between floating pop-out and pinned sidebar.
  InspectorDockToggled
  /// Jumps directly from a live change or artifact into the Review reading packet.
  LivePacketOpened(String, Int32)
  /// Selects a 0-based document index inside the active live reading packet.
  LiveDocSelected(Int32)
  /// Selects a 0-based live current specification and switches to Review.
  LiveSpecOpened(Int32)
  /// Toggles the inline active-change picker drawer in Review.
  ReviewChangePickerToggled
  /// Updates the filter query for active changes or current specifications in Review.
  ReviewChangeQueryTyped(String)
  /// Switches between the Review landing page and the three-pane document reader.
  ReviewSurfaceChosen(ReviewSurface)
  /// Updates the search query on the Review landing page.
  ReviewLandingQueryChanged(String)
  /// Filters specifications on the Review landing page by domain (`None` = All).
  ReviewLandingDomainSelected(String?)
  /// The server returned live RDF Data Dictionary state for one workspace.
  DictionaryListed(@app.WorkspaceId, @app.WorkspaceDictionary)
  /// Loading the live RDF Data Dictionary failed.
  DictionaryFailed(@app.WorkspaceId, String)
  /// Adding a local concept to `.mission-control/dictionary/local.ttl` succeeded.
  LiveConceptAdded(@app.WorkspaceId, String, @app.WorkspaceDictionary)
  /// Adding a local concept failed on the server.
  LiveConceptAddFailed(String)
  /// Selects one live dictionary concept by IRI.
  LiveConceptSelected(String)
  /// Filters live dictionary concepts by named graph ID (`None` = All).
  LiveDictGraphSelected(String?)
  /// The server returned live Knowledge Base bundles and documents for one workspace.
  KnowledgeListed(@app.WorkspaceId, @app.WorkspaceKnowledge)
  /// Loading the live Knowledge Base failed.
  KnowledgeFailed(@app.WorkspaceId, String)
  /// Filters live Knowledge Base documents by bundle source ID (`None` = All).
  LiveKbBundleSelected(@app.SourceId?)
  /// Opens a bundle from the Knowledge Base landing page directly into the reader.
  LiveKbBundleOpened(@app.SourceId)
  /// Filters live Knowledge Base landing page entries by concept type (`None` = All).
  LiveKbTypeSelected(String?)
  /// Switches between the Knowledge Base landing page and the document reader.
  KbSurfaceChosen(KbSurface)
  /// Selects one live Knowledge Base document by ID and opens the reader.
  LiveKbDocSelected(String)
  /// Collapses or expands one bundle or folder group in the Knowledge Base sidebar.
  LiveKbGroupToggled(String)
  /// Collapses or expands one section on the Knowledge Base or Review landing page.
  LandingSectionToggled(LandingSection)
  /// The server returned live scoring & Rego SDLC evaluation for one workspace.
  SdlcEvaluated(@app.WorkspaceId, @app.WorkspaceSdlc)
  /// Evaluating workspace SDLC failed on the server.
  SdlcFailed(@app.WorkspaceId, String)
  /// The UI could not decode the reply of `evaluate_workspace_sdlc` or
  /// `save_workspace_workflow` (WIRE-1).
  SdlcDecodeFailed(@app.WorkspaceId, SdlcWireCommand, String)
  /// A program asks the views of one kind to show a project.
  ProjectShown(@app.ShownProject)
  /// The server stops.
  AppStopping
  /// The address of the page changed, also because the view changed it.
  HashChanged(Route)
  /// The window has a new size, which can be of the same kind.
  WindowResized(WindowSize)
  /// The user selects an action, with a control on the screen, in the palette or with
  /// its shortcut.
  ActionChosen(Action)
  /// Toggles the expanded/collapsed state of an open multi-workspace project's
  /// sidebar tree without closing the mobile project sheet.
  ProjectTreeToggled(@app.ProjectId)
  /// The user presses a shortcut of the palette, or its control.
  PaletteOpened
  /// The user changed the text in the palette.
  PaletteTyped(String)
  /// The user selects the next result or the one before it.
  PaletteMoved(Direction)
  /// The user moved the pointer over an action of the palette.
  PalettePointed(ActionId)
  /// The user presses Enter in the palette. `seen` has the actions of the page at that
  /// moment.
  PaletteEntered(seen~ : ReadOnlyArray[Action])
  /// The user cancels the dialog that is open.
  CloseDialog
  /// The browser closed the element, because the user pressed Escape or because the
  /// view closed it. The browser tells it late: another dialog can be open.
  DialogClosed(DialogElement)
  /// Opens the floating Reconnect access code dialog when disconnected or reconnecting.
  ReconnectOpened
  /// Switches between segmented 8-digit code entry and raw access token / link input.
  ReconnectModeChosen(ReconnectMode)
  /// User typed or pasted into segmented digit slot `index` (`0`..`7`).
  ReconnectDigitTyped(Int32, String)
  /// User pressed Backspace inside segmented digit slot `index` (`0`..`7`).
  ReconnectDigitBackspace(Int32)
  /// User moved keyboard focus to segmented digit slot `index` (`0`..`7`).
  ReconnectDigitFocused(Int32)
  /// User edited the raw access token / launch URL field.
  ReconnectRawTyped(String)
  /// User submitted the Reconnect dialog.
  ReconnectSubmitted
  /// Reconnect code/token redemption failed with a message for the user.
  ReconnectFailed(String)
  /// The user changed the text of the path.
  PathTyped(String)
  /// The user asks for the folder dialog of the system.
  BrowseChosen
  /// The folder dialog of the system closed.
  FolderChosen(@app.ChosenFolder)
  /// The folder dialog of the system did not open.
  BrowseFailed(String)
  /// The user sends the path to the server.
  AddSubmitted
  /// The server has the project of this path.
  ProjectAdded(path~ : String, @app.AddedProject)
  /// The server did not add this path.
  AddFailed(path~ : String, String)
  ProjectRemoved(@app.ProjectId)
  RemoveFailed(@app.ProjectId, String)
  /// The user confirms in the dialog `ConfirmStop`.
  StopConfirmed
  /// The user confirms in the dialog `ConfirmSignOut`.
  SignOutConfirmed
  /// The page does not know if the session ended. The text is for the user.
  SignOutFailed(String)
  /// A call or an event failed, and the user did not wait for it.
  CallFailed(String)
  /// The user closes the notice.
  NoticeDismissed
  /// Switches perspective via tablist keyboard navigation and moves focus to the chosen tab.
  PerspectiveTabMoved(Perspective)
  /// Switches the view inside the Plan perspective.
  PlanViewChosen(PlanView)
  /// Updates the filter query inside the Plan → Specifications view.
  PlanSpecsQueryTyped(String)
  /// Switches the Plan → Specifications layout (`SmallCards`, `DataGrid`, or `CardPanels(1|2|3)`).
  PlanSpecsLayoutChosen(SpecsLayout)
  /// Updates the filter query inside the Plan → Intents view.
  PlanIntentsQueryTyped(String)
  /// Switches the Plan → Intents layout (`SmallCards`, `DataGrid`, or `CardPanels(1|2|3)`).
  PlanIntentsLayoutChosen(SpecsLayout)
  /// Switches document reading mode inside Review.
  ReadModeChosen(ReadMode)
  /// Selects a document in the Review reading packet.
  ReviewDocChosen(ReviewDocId)
  /// Filters Data Dictionary concepts by named graph.
  DictGraphChosen(NamedGraphFilter)
  /// Switches Data Dictionary reader format (`Structured`, `Turtle`, `JSON-LD`).
  DictFormatChosen(DictFormat)
  /// Updates the Data Dictionary concept search filter.
  DictQueryChanged(String)
  /// Updates the local concept draft label input.
  DictDraftLabelChanged(String)
  /// Updates the local concept draft definition input.
  DictDraftDefChanged(String)
  /// Validates and creates a new local SKOS concept in preview state.
  DictConceptSubmitted
  /// Resolves a Prose Term Audit item (normalizing `CC#` or accepting an unlinked term).
  TermAuditResolved(TermAuditId)
  /// Jumps straight to `Knowledge -> Data Dictionary` focused on one concept.
  OpenConceptInDictionary(ConceptId)
  /// Jumps from a Dictionary backlink straight to the workflow item and document in Review.
  OpenBacklinkInReview(WorkflowItemId, ReviewDocId)
  /// Filters Knowledge Base documents by source (`All`, `Local OKF`, `Mounted RO`).
  KbSourceChosen(KbSourceFilter)
  /// Updates the Knowledge Base search query.
  KbQueryChanged(String)
  /// Selects a Knowledge Base document.
  KbDocChosen(KbDocId)
  /// Switches Knowledge Base document reading mode (`Preview` or `Source`).
  KbReadModeChosen(KbReadMode)
  /// Toggles the read marker on a Review reading packet document.
  ToggleDocRead(ReviewDocId)
  /// Switches the right Reading Companion tab in Review.
  ReviewTabChosen(ReviewTab)
  /// Selects an inline dictionary concept to peek in Review.
  ConceptSelected(ConceptId)
  /// Normalizes the deprecated `CC#` term in the preview workspace.
  NormalizeDeprecatedTerm
  /// Approves the active Review packet and advances it when unblocked.
  ReviewApproved
  /// Requests changes on the active Review packet, sending it back.
  ReviewRequestedChanges
  /// Selects a workflow item and opens the on-demand gate inspector.
  ItemSelected(WorkflowItemId)
  /// Dismisses the on-demand gate inspector.
  CloseInspector
  /// Resolves open preview gates on one workflow item.
  ResolveOpenGates(WorkflowItemId)
  /// Advances one workflow item when its gates pass.
  AdvanceWorkflowItem(WorkflowItemId)
  /// Sends one workflow item back along its rework transition.
  SendBackWorkflowItem(WorkflowItemId)
  /// Opens full-page Settings directly on a chosen section tab.
  OpenSettingsTab(SettingsTab)
  /// Switches the active tab inside full-page Settings.
  SettingsTabChosen(SettingsTab)
  /// Closes the full-page Settings overlay.
  CloseSettings
  /// Cycles appearance (`System -> Light -> Dark`) from the top-bar quick toggle.
  AppearanceCycled
  /// Updates the configurable brand display title when valid.
  BrandTitleChanged(String)
  /// Selects a brand mark (`Moonrockz`, `Monogram`, `Emoji`, or `CustomImage`).
  BrandMarkChosen(BrandMark)
  /// Updates the monogram letters when valid.
  BrandMonogramChanged(String)
  /// Updates the emoji mark when valid.
  BrandEmojiChanged(String)
  /// Validates and applies an uploaded custom raster `data:image/` URL.
  BrandImageSelected(String)
  /// Resets brand mark and display title back to Mission Control defaults.
  BrandReset
  /// Picks a canned workflow preset for the active project preview.
  PresetChosen(WorkflowPreset)
  /// Updates the Verify Gate minimum scorecard floor.
  MinScorecardChosen(Score)
  /// Switches Mermaid vs BPMN rendering inside Workflow Studio.
  StudioDiagramChosen(StudioDiagramKind)
  /// Switches Mermaid/BPMN/YAML source tab inside Workflow Studio.
  StudioFormatChosen(StudioFormat)
  /// Selects a stage node inside Workflow Studio to inspect its contract.
  StudioStageChosen(StageId)
  /// Toggles an optional input artifact requirement on a Workflow Studio stage.
  StudioExtraInputToggled(StageId, ExtraArtifactInput)
  /// Updates the editable Workflow Studio diagram source draft.
  StudioSourceEdited(String)
  /// Toggles the Security Gate stage inside Workflow Studio.
  ToggleSecurityGate
  /// Selects a color scheme and persists it in browser storage.
  ColorSchemeChosen(ColorScheme)
  /// Selects a light/dark/system appearance override and persists it.
  AppearanceChosen(Appearance)
  /// Select the contrast preference.
  ContrastChosen(Contrast)
  /// Server returned resolved `moon-lander-config` UI layout configuration.
  UiConfigLoaded(@app.WorkspaceUiConfig)
  /// Loading UI layout configuration failed.
  UiConfigFailed(String)
  /// Server saved UI layout configuration to a target scope.
  UiConfigSaved(@app.UiConfigScope, @app.WorkspaceUiConfig)
  /// Saving UI layout configuration failed.
  UiConfigSaveFailed(String)
  /// User selected a navigation panel placement in Settings (legacy mirror).
  NavPanelPlacementChosen(@app.NavPanelPlacement)
  /// User assigned one dockable panel role (`Navigation`, `Inspector`, `Project`) to a slot in Settings.
  PanelDockSlotChosen(DockPanelRole, @app.DockSlot)
  /// Closes a center-stage surface (such as Config Editor) and returns to the active perspective.
  MainSurfaceClosed
  /// Opens or closes the inner-left Navigation Pane dock slot.
  NavigationPaneSet(NavigationPane)
  /// Resizes the inner-left Navigation Pane and persists its pixel width.
  NavigationPaneResized(NavigationPaneWidth)
  /// Resizes the inner-right Inspector and persists its pixel width.
  InspectorResized(InspectorWidth)
  /// Switches the active panel tab inside a shared dock slot.
  DockSlotTabChosen(@app.DockSlot, DockPanelRole)
  /// Selects a panel of the inspector, by its id, in the slot of the inspector.
  InspectorPanelChosen(@app.DockSlot, String)
  /// User selected a target save scope (`LocalProject`, `User`, or `Global`) in Settings.
  UiConfigScopeChosen(@app.UiConfigScope)
  /// User requested saving the current navigation panel placement to the selected scope.
  SaveUiConfigRequested
  /// User toggled `Show intrinsic concepts` in Settings -> Data Dictionary.
  ShowIntrinsicConceptsToggled(Bool)
  /// User requested saving `[ui.dictionary]` independently to the selected scope.
  SaveDictionaryDisplayConfig
  /// User clicked the quick `Show intrinsic (N)` toggle inside Knowledge -> Data Dictionary.
  QuickToggleIntrinsicConcepts
  /// Server returned `list_products` for one workspace.
  ProductsListed(@app.WorkspaceId, @app.WorkspaceProducts)
  /// Loading `list_products` for one workspace failed at the transport layer.
  ProductsFailed(@app.WorkspaceId, String)
  /// Server returned `list_workspace_work` for one project and per-project sequence number.
  WorkListed(@app.ProjectId, Int32, @app.WorkspaceWorkReport)
  /// Loading `list_workspace_work` failed for one project and per-project sequence number.
  WorkFailed(@app.ProjectId, Int32, String)
  /// Filter the tracked Today projection without changing membership.
  TodayProjectChosen(@app.ProjectId?)
  /// Select a row in the action list.
  TodayActionChosen(TodayKey)
  IssuePlan(IssueEvent)
  ClaudePreference(ClaudeEvent)
  /// Reveal the run table from the Today summary.
  TodayRunsRequested
  /// User navigated from a focused Today work item to a linked product or component in Products.
  TodayOpenWorkProduct(@app.ProjectId, @app.WorkspaceId, String, String)
  /// User navigated from a focused Today work item to a linked capability in Products.
  TodayOpenWorkCapability(@app.ProjectId, @app.WorkspaceId, String, String)
  /// User navigated from a focused Today work item to a linked PRD/ADR/charter in Knowledge.
  TodayOpenWorkDocument(@app.ProjectId, @app.WorkspaceId, String, String)
  /// User navigated from a focused Today work item directly to Delivery -> Review `Delivery checks`.
  TodayOpenWorkDecision(
    @app.ProjectId,
    @app.WorkspaceId,
    String,
    DecisionSubTab,
  )
  /// Server returned `read_workspace_decision` for one workspace and sequence number.
  DecisionLoaded(@app.WorkspaceId, Int32, @app.WorkspaceDecisionReport)
  /// Loading `read_workspace_decision` failed for one workspace and sequence number.
  DecisionFailed(@app.WorkspaceId, Int32, String)
  /// User clicked one sub-tab (`Results`, `Repeated code`, or `Compare source`) in `Delivery checks`.
  DecisionSubTabChosen(DecisionSubTab)
  /// User moved across `Delivery checks` sub-tabs via keyboard arrows and shifted focus.
  DecisionSubTabMoved(DecisionSubTab)
  /// User picked an intent item slug (or `None` for workspace rollup) in `Delivery checks`.
  DecisionItemSelected(String?)
  /// User picked a DRY finding by ID in `Delivery checks`.
  DecisionFindingSelected(String)
  /// User refreshed `read_workspace_decision` for the active workspace.
  DecisionRefreshRequested
  /// User activated `< Back · <ID> in focus` to return to Today with focus restored.
  ReturnToFocusedTodayWork
  /// User opened a linked document path from Products directly into Knowledge.
  /// Opens a linked Knowledge document `(bundle_label, document_path)` from Products or Capabilities.
  ProductsOpenLinkedDocument(String?, String)
  /// Moves the Home view sub-tab (`Today` / `My reviews`) via keyboard and focuses it.
  HomeSubTabMoved(HomeView)
  /// Server returned `list_workspace_reviews` for one project and sequence number.
  ReviewsListed(@app.ProjectId, Int32, @app.WorkspaceReviewsReport)
  /// Loading `list_workspace_reviews` failed for one project and sequence number.
  ReviewsFailed(@app.ProjectId, Int32, String)
  /// User selected a review request `(target, revision)` in `Home / My reviews`.
  ReviewSelected(ReviewRef, String)
  /// User opened the Approval revision-comparison view for `(target, revision)`.
  ReviewComparisonOpened(ReviewRef, String)
  /// User clicked `< All reviews` to return to the `My reviews` list.
  ReviewComparisonClosed
  /// User toggled the expandable `Assignment details` disclosure.
  ReviewDetailsToggled
  /// User typed in the review decision note textarea.
  ReviewDraftChanged(String)
  /// User submitted a response on the active review request.
  ReviewResponseSubmitted(ReviewRef, String, @app.ReviewResponseKindDto)
  /// Server returned a correlated reply `(op_id, target, reply)` to `submit_review_response`.
  ReviewResponseReplied(Int32, ReviewRef, @app.SubmitReviewResponseReply)
  /// Calling `submit_review_response` failed at the transport layer.
  ReviewResponseFailed(Int32, ReviewRef, String)
  /// User clicked a linked Capability (`is_capability=true`) or Component card from a review.
  ReviewOpenLinkedProduct(@app.ProjectId, @app.WorkspaceId, String, Bool)
  /// Moves the Products mode tab via keyboard and focuses the target tab.
  ProductsModeTabMoved(ProductsMode)
  /// A message from Roadmaps or Milestones in Delivery.
  Roadmap(RoadmapMsg)
  Campaigns(CampaignsMsg)
  /// A message from private workflow ledger checks or the repair screen.
  LedgerRepair(LedgerRepairMsg)
  /// Live push update from the server after an automatic check, repair, or undo.
  LedgerCheckChanged(@app.WireLedgerCheck)
  /// User selected Landscape Graph, a product/suite, or a standalone component in `Products`.
  ProductsSelectionChosen(ProductsSelection)
  /// User switched between `Overview` and `Graph` inside the `Products` detail canvas.
  ProductDetailTabChosen(ProductDetailTab)
  /// User requested refreshing `list_products` for the active workspace.
  ProductsRefreshRequested
  /// User interacted with `Products` authoring studio, filters, Archive, or Recycle Bin.
  ProductsAction(ProductsMsg)
  /// Server returned `preview_product_draft` for one workspace and preview sequence.
  ProductPreviewReplied(@app.WorkspaceId, Int32, @app.ProductDraftPreview)
  /// Calling `preview_product_draft` failed at the transport layer.
  ProductPreviewFailed(@app.WorkspaceId, Int32, String)
  /// User interacted with Products Studio `Assist form`.
  FormAssistAction(FormAssistMsg)
  /// Lazy read of read-only capable providers for Products Studio `Assist form`.
  FormAssistProvidersLoaded(Int32, ReadOnlyArray[@app.AgentProviderStatus])
  /// Lazy provider read for Products Studio `Assist form` failed.
  FormAssistProvidersFailed(Int32, String)
  /// Conditional subset `preview_product_draft` reply for Studio `Assist form`.
  ProductAssistSubsetPreviewReplied(
    @app.WorkspaceId,
    Int32,
    @app.ProductDraftPreview,
  )
  /// Conditional subset `preview_product_draft` transport failure.
  ProductAssistSubsetPreviewFailed(@app.WorkspaceId, Int32, String)
  /// Server returned a reply for save, archive, restore, bin, or purge product mutation.
  ProductMutationReplied(@app.WorkspaceId, @app.ProductMutationReply)
  /// Calling a product mutation RPC failed at the transport layer.
  ProductMutationFailed(@app.WorkspaceId, String)
  /// Server returned all resolved configuration files for the Config Editor,
  /// tagged with the originating workspace reference so stale replies are ignored.
  ConfigFilesLoaded(@app.WorkspaceRef?, @app.WorkspaceConfigFiles)
  /// Loading configuration files failed for the originating workspace reference.
  ConfigFilesFailed(@app.WorkspaceRef?, String)
  /// Server validated and saved one scope configuration file, tagged with the
  /// originating workspace reference and the exact submitted content so newer
  /// edits typed while the save was in flight are preserved.
  ConfigFileSaved(
    @app.WorkspaceRef?,
    @app.ConfigFileScope,
    String,
    @app.WorkspaceConfigFiles,
  )
  /// Saving a configuration file failed for the originating workspace reference.
  ConfigFileSaveFailed(@app.WorkspaceRef?, String)
  /// Switches the active scope tab in Settings -> Config Editor.
  ConfigEditorScopeChosen(@app.ConfigFileScope)
  /// User edited text in the Settings Config Editor CodeMirror instance.
  ConfigEditorEdited(String)
  /// Reverts unsaved draft edits for the active scope in Settings -> Config Editor.
  ConfigEditorReverted
  /// Inserts a commented starter configuration template into an empty scope buffer.
  ConfigEditorTemplateInserted
  /// Saves the active scope buffer via `save_config_file`.
  SaveConfigFileRequested
  /// Preview the navigation strip choice in Settings.
  SidebarPresentationChosen(SidebarPresentation)
  /// Resizes the desktop primary sidebar and persists its pixel width.
  SidebarResized(SidebarWidth)
  /// The control of the top bar for the secondary sidebar of the shell, which
  /// opens or closes the sidebar for each perspective.
  SecondarySidebarSet(SecondarySidebar)
  /// A tab of the open secondary sidebar, which shows this panel.
  SecondaryPanelChosen(SecondaryPanel)
  /// Resizes the secondary sidebar and persists its pixel width.
  SecondarySidebarResized(SecondarySidebarWidth)
  /// Collapses or expands the right companion panel in Review and Knowledge.
  CompanionPanelToggled
  /// Toggles word wrap across all code viewers and editors and persists it.
  WordWrapToggled
  /// Sets word wrap explicitly across all code viewers and editors and persists it.
  WordWrapChosen(WordWrap)
  /// Selects a voice narration playback speed.
  SpeechRateChosen(@ui.SpeechRate)
  /// Selects a browser speech synthesis voice.
  VoiceChoiceChosen(@ui.VoiceChoice)
  /// Updates the voice picker search query in Settings -> Reading & Narration.
  VoiceQueryChanged(String)
  /// Switches between preferred-language and all-language voice filtering.
  VoiceLangFilterChosen(@ui.VoiceLangFilter)
  /// Browser adapter reported speech synthesis availability and voice list.
  SpeechAvailabilityReported(@ui.SpeechAvailability)
  /// Starts reading a document script aloud from `target`.
  NarrationStartRequested(@ui.SpeechScript, NarrationStartTarget)
  /// Pauses active voice narration.
  NarrationPauseRequested
  /// Resumes paused voice narration.
  NarrationResumeRequested
  /// Stops active voice narration.
  NarrationStopRequested
  /// Moves active narration backward or forward by one speakable section.
  NarrationStepSection(@ui.SectionStep)
  /// Browser adapter reported that a spoken chunk finished cleanly.
  SpeechChunkEnded(@ui.SpeechSessionId, @ui.ChunkIndex)
  /// Browser adapter reported a non-fatal speech synthesis failure for a chunk.
  SpeechChunkFailed(@ui.SpeechSessionId, @ui.ChunkIndex, @ui.SpeechFailure)
  /// Updates the zoom level for a single rendered diagram card.
  DiagramZoomChanged(String, DiagramZoom)
  /// Opens the large lightbox overlay for a rendered diagram.
  DiagramOverlayOpened(DiagramOverlay)
  /// Closes the diagram lightbox overlay.
  DiagramOverlayClosed
  /// Updates the zoom level inside the open diagram lightbox overlay.
  DiagramOverlayZoomChanged(DiagramZoom)
  /// Requests the browser file picker to select a custom brand image.
  PickBrandImageRequested
  /// Requests copying code text to the clipboard with feedback on `button_id`.
  CopyCodeRequested(String, String)
  /// The server returned a `list_diagnostics` snapshot.
  DiagnosticsLoaded(@app.DiagnosticsSnapshot)
  /// Loading the server diagnostics snapshot failed.
  DiagnosticsFailed(String)
  /// The server pushed a live `diagnostic_recorded` entry.
  DiagnosticRecorded(@app.DiagnosticEntry)
  /// Closes the Diagnostics Monitor drawer.
  DiagnosticsClosed
  /// Requests a fresh server diagnostics snapshot.
  DiagnosticsRefreshRequested
  /// Selects a filter category inside the Diagnostics Monitor drawer.
  DiagnosticsFilterChosen(DiagnosticFilter)
  /// Updates the text search query inside the Diagnostics Monitor drawer.
  DiagnosticsQueryChanged(String)
  /// Pauses or resumes live rendering inside the Diagnostics Monitor drawer.
  DiagnosticsPauseToggled
  /// Clears client-side diagnostic entries.
  DiagnosticsCleared
  /// Resizes the Diagnostics Monitor drawer to a validated docked height and exits maximized mode.
  DiagnosticsResized(DiagnosticsHeight)
  /// Resets the Diagnostics Monitor drawer to its default docked height.
  DiagnosticsHeightReset
  /// Toggles the Diagnostics Monitor drawer between docked and maximized layout.
  DiagnosticsMaximizeToggled
  /// Selects a tab of the bottom drawer.
  DiagnosticsTabChosen(DiagnosticsTab)
  /// Selects a tab of the bottom drawer with a key of the tab list, and puts
  /// the focus on it.
  DiagnosticsTabKeyMoved(DiagnosticsTab)
  /// The server returned the problems of a workspace, for the call with this
  /// number.
  ProblemsLoaded(@app.WorkspaceId, Int32, @app.WorkspaceProblems)
  /// The call of `list_workspace_problems` with this number failed.
  ProblemsFailed(@app.WorkspaceId, Int32, String)
  /// The timer of the `Problems` tab fired.
  ProblemsRefreshDue
  /// Sets the toggle of a severity in the `Problems` tab to its other state.
  ProblemsSeverityToggled(@app.WireFindingSeverity)
  /// Updates the text filter of the `Problems` tab.
  ProblemsQueryChanged(String)
  /// Sets each toggle of the `Problems` tab to on, and removes the text of its
  /// filter.
  ProblemsFiltersCleared
  /// Collapses (`true`) or expands a group of the `Problems` tab, and puts the
  /// focus on its header.
  ProblemsGroupCollapseSet(@app.WireFindingSubject, Bool)
  /// Collapses each group of the `Problems` tab.
  ProblemsAllCollapsed
  /// Moves the focus of the list of the `Problems` tab to an item.
  ProblemsFocusMoved(ProblemsTreeItem)
  /// Activates a finding row in `Knowledge -> Rules -> Findings` through the
  /// shared problem destination resolver.
  FindingActivated(@app.WireProblem)
  /// The server returned (or refused) the text of a read-only workspace source file.
  WorkspaceSourceRead(SourceRequest, Result[String, String])
  /// Closes the read-only workspace source view and returns to the active perspective.
  CloseWorkspaceSource
  /// Selects a problem and opens its document or its view.
  ProblemActivated(ProblemKey)
  /// Clicked a rule source pill on a `Problems` row to jump straight to `Knowledge -> Rules`.
  ProblemRuleOpened(RuleName, @app.WireFindingSubject)
  /// The server returned an Activity Monitor snapshot of running instances and clients.
  ActivityLoaded(@app.ActivityMonitorSnapshot)
  ActivityPaneChosen(ActivityPane)
  /// A failed read carries no server error text.
  ProcessesRead(Int32, @app.ProcessActivity?)
  ProcessRefresh(Int32)
  /// Loading the Activity Monitor snapshot failed.
  ActivityFailed(String)
  /// User requested an Activity Monitor refresh.
  ActivityRefreshRequested
  /// User clicked Stop on an instance (confirms inline when stopping current instance).
  StopInstancePrompted(@app.InstanceName)
  /// User cancelled an inline stop confirmation in Activity Monitor.
  StopInstanceCancelled
  /// User confirmed stopping a running server instance from Activity Monitor.
  StopInstanceConfirmed(@app.InstanceName)
  /// The server returned the outcome of stopping a running server instance.
  InstanceStopped(@app.StopInstanceResult)
  /// Stopping a running server instance failed at transport/RPC level.
  InstanceStopFailed(@app.InstanceName, String)
  /// User clicked a running instance's link in Activity Monitor to launch a web client.
  InstanceLaunchRequested(@app.InstanceName)
  /// The server minted a short-lived authenticated browser launch URL for the instance.
  InstanceLaunchLinkReady(@app.LaunchInstanceLinkResult)
  /// Minting a browser launch URL for the instance failed.
  InstanceLaunchFailed(@app.InstanceName, String)
  /// Browser blocked opening the launched instance tab; show a clickable fallback link.
  InstanceTabBlocked(@app.InstanceName, LocalLaunchUrl)
  /// Clears a displayed popup-blocked fallback launch link after click or dismissal.
  InstanceLaunchLinkDismissed
  /// Updates the worktree path input in `CreateWorktree`.
  WorkspaceDialogPathTyped(String)
  ChoicesRead(Int64, @app.ProjectId, @app.WorkspaceChoices)
  ChooseCheckout(@app.WorkspaceChoice)
  ChooseLocalBranch(@app.LocalBranch?)
  ToggleSaved(String)
  BrowseCheckouts(@app.Project)
  /// Updates the branch name input in `CreateWorktree`.
  WorkspaceDialogBranchTyped(String)
  /// Updates the optional start-point input in `CreateWorktree`.
  WorkspaceDialogStartPointTyped(String)
  /// Updates the new branch name input in `RenameBranch`.
  WorkspaceDialogNewBranchTyped(String)
  /// Updates the optional target ref input in `ResetWorktree`.
  WorkspaceDialogTargetTyped(String)
  /// Toggles the `hard` reset opt-in flag in `ResetWorktree`.
  WorkspaceDialogHardToggled(Bool)
  /// Toggles the `force` delete opt-in flag in `DeleteWorktree`.
  WorkspaceDialogForceToggled(Bool)
  /// Submits the open workspace lifecycle modal dialog.
  WorkspaceDialogSubmitted
  /// The server completed a workspace lifecycle mutation (`create`, `rename`, `reset`, `delete`).
  WorkspaceMutated(Int64, @app.WorkspaceMutation)
  /// The server refused a workspace lifecycle mutation.
  WorkspaceMutationFailed(Int64, String)
  /// Displays the floating primary sidebar card detail popover at measured viewport coords.
  SidebarHoverShown(SidebarHoverPopover)
  /// Dismisses the floating primary sidebar card detail popover.
  SidebarHoverCleared
  /// The server returned the comments of one workspace (`list_workspace_comments`).
  CommentsListed(@app.WorkspaceId, @app.WorkspaceComments)
  /// Loading the comments of one workspace failed.
  CommentsFailed(@app.WorkspaceId, String)
  /// The server did a comments command that writes, and returned the comments.
  CommentsWritten(@app.WorkspaceId, CommentWrite, @app.WorkspaceComments)
  /// The server refused a comments command that writes.
  CommentWriteFailed(@app.WorkspaceId, CommentWrite, String)
  /// The server returned the text of a document (`read_document_text`).
  DocumentTextRead(CommentDocKey, @app.DocumentText)
  /// A reply for one generation of the selected Review document.
  ReviewFilesRead(Int32, Result[@app.ReviewFiles, String])
  /// Retry file discovery after a live change.
  RefreshReviewFiles
  OpenReviewAttachment(String)
  CloseReviewAttachment
  ToggleAttachmentSource
  TogglePreviewSize
  StartReviewInteraction
  StopReviewInteraction
  ReviewInteractionReply(Int32, Result[Unit, String])
  RecheckReviewInteraction(Int32)
  ReviewAccessExpired(Int32)
  /// The server refused `read_document_text` for a document.
  DocumentTextFailed(CommentDocKey, String)
  /// The server returned the resource view of a document (`read_resource_view`).
  ResourceViewRead(CommentDocKey, @app.ResourceViewReply)
  /// The server refused `read_resource_view` for a document.
  ResourceViewFailed(CommentDocKey, String)
  /// The UI could not decode the reply to `read_resource_view`.
  ResourceViewDecodeFailed(CommentDocKey, String)
  /// The server returned the scorecard of a document (`read_scorecard`).
  ScorecardRead(CommentDocKey, @app.ScorecardReply)
  /// The server refused `read_scorecard` for a document.
  ScorecardFailed(CommentDocKey, String)
  /// The UI could not decode the reply to `read_scorecard` for a document.
  ScorecardDecodeFailed(CommentDocKey, String)
  /// The server returned the scorecard of a live intent item (`read_scorecard`).
  ItemScorecardRead(@app.WorkspaceId, String, @app.ScorecardReply)
  /// The server refused `read_scorecard` for a live intent item.
  ItemScorecardFailed(@app.WorkspaceId, String, String)
  /// The UI could not decode the reply to `read_scorecard` for a live intent item.
  ItemScorecardDecodeFailed(@app.WorkspaceId, String, String)
  /// The person activated an interactive control in the `Scoring` tab.
  ScoringActionTaken(@ui.ScoringAction)
  /// The person did something with the comments.
  CommentActionTaken(@ui.CommentAction)
  /// The browser read the selection of the Source view.
  SourceSelectionRead(@ui.SourceSelectionPoints?)
  /// Opens a Knowledge Base document in the Knowledge Base reader, also from
  /// another perspective.
  LiveKbDocOpened(String)
  /// The server returned a `read_rule_plan` reply for `(workspace, scope, generation)`.
  RulePlanRead(
    @app.WorkspaceId,
    @app.WireRuleScope,
    Int32,
    @app.WireRulePlanReply,
  )
  /// The server refused `read_rule_plan` for `(workspace, scope, generation)`.
  RulePlanFailed(@app.WorkspaceId, @app.WireRuleScope, Int32, String)
  /// The UI could not decode the reply to `read_rule_plan`.
  RulePlanDecodeFailed(@app.WorkspaceId, @app.WireRuleScope, Int32, String)
  /// The server returned a `read_rule_definition` reply for `(workspace, target, generation)`.
  RuleDefinitionRead(
    @app.WorkspaceId,
    @app.WireRuleDefinitionTarget,
    Int32,
    @app.WireRuleDefinitionReply,
  )
  /// The server refused `read_rule_definition` for `(workspace, target, generation)`.
  RuleDefinitionFailed(
    @app.WorkspaceId,
    @app.WireRuleDefinitionTarget,
    Int32,
    String,
  )
  /// The UI could not decode the reply to `read_rule_definition`.
  RuleDefinitionDecodeFailed(
    @app.WorkspaceId,
    @app.WireRuleDefinitionTarget,
    Int32,
    String,
  )
  /// Selected a policy (or `All rules`) in the `Rules` view list or picker.
  RulesPolicyChosen(PolicyChoice)
  /// Selected a scope in the `Rules` view header scope picker.
  RulesScopeChosen(@app.WireRuleScope)
  /// Requested a fresh `read_rule_plan` for the active scope of the `Rules` view.
  RulesRefreshRequested
  /// Selected a filter chip in the `Rules` view rule list.
  RulesFilterChosen(RuleFilter)
  /// Selected a rule row in the `Rules` view rule list.
  RulesRuleSelected(SelectedRule)
  /// Selected a gate row in the `Rules` view gate list.
  RulesGateSelected(GateName)
  /// Selected a detail tab (`Rule`, `Definition`, `Layers`, `Findings`) in the `Rules` view.
  RulesTabChosen(RuleTab)
  /// Selected a gate detail tab (`Gate`, `Definition`) in the `Rules` view.
  RulesGateTabChosen(GateTab)
  /// Moved selection and focus in the `Rules` view policy listbox via keyboard.
  RulesPolicyKeyMoved(PolicyChoice)
  /// Moved selection and focus in the `Rules` view rule listbox via keyboard.
  RulesRuleKeyMoved(SelectedRule)
  /// Moved selection and focus in the `Rules` view gate listbox via keyboard.
  RulesGateKeyMoved(GateName)
  /// Pressed Enter on a rule or gate row to focus the detail heading.
  RulesDetailFocused
  /// Moved selection and focus in the `Rules` view detail tablist via keyboard.
  RulesTabKeyMoved(RuleTab)
  /// Moved selection and focus in the `Rules` view gate detail tablist via keyboard.
  RulesGateTabKeyMoved(GateTab)
  /// Tracked which listbox in the `Rules` view currently holds keyboard focus.
  RulesListFocused(RulesListFocus)
  /// Closes the Agent Sessions drawer and restores focus to the invoking control.
  AgentDrawerClosed
  AgentCatalogReply(Int32, Msg)
  AgentSearchTyped(String)
  AgentArchivedTab(Bool)
  AgentArchiveLoaded(String, Int32, ReadOnlyArray[String])
  AgentArchiveChanged(String, Bool)
  AgentEditTarget(Bool)
  AgentMenuChanged(Bool)
  AgentReplaceDraft(Bool)
  AgentModelChosen(String, Bool)
  AgentEffortChosen(@app.AgentEffortDto?)
  /// Switches the active sub-view inside the Agent Sessions drawer.
  AgentViewChosen(AgentDrawerView)
  /// Refreshes the Agent Sessions provider, action, and session lists.
  AgentRefreshRequested
  /// The server returned `list_agent_providers`.
  AgentProvidersLoaded(ReadOnlyArray[@app.AgentProviderStatus])
  /// Loading `list_agent_providers` failed.
  AgentProvidersFailed(String)
  /// The server returned `list_agent_actions`.
  AgentActionsLoaded(ReadOnlyArray[@app.AgentActionDescriptorDto])
  /// Loading `list_agent_actions` failed.
  AgentActionsFailed(String)
  /// The server returned `list_agent_sessions`.
  AgentSessionsLoaded(ReadOnlyArray[@app.AgentSessionSummaryDto])
  /// Loading `list_agent_sessions` failed.
  AgentSessionsFailed(String)
  /// Selects an existing agent session to inspect in the transcript view.
  AgentSessionSelected(String)
  /// The server returned `read_agent_session` for `(session_id, read_generation)`.
  AgentSessionRead(String, Int32, @app.AgentSessionDetailDto)
  /// Reading `read_agent_session` failed for `(session_id, read_generation)`.
  AgentSessionReadFailed(String, Int32, String)
  /// The server pushed one live `agent_session_event` over SignalR.
  AgentSessionEventReceived(@app.AgentSessionEvent)
  /// Selects a provider in the Agent Sessions composer.
  AgentComposerProviderSelected(String)
  /// Selects an authoring action in the Agent Sessions composer.
  AgentComposerActionSelected(AgentAuthoringAction)
  /// Selects an existing rule pack or new rule file preset in the Agent Sessions composer.
  AgentComposerRuleTargetChoiceSelected(RulePackTargetChoice)
  /// Updates the workspace-relative rule pack or `.rego` target path input.
  AgentComposerRuleTargetPathTyped(String)
  /// Selects a mutation policy in the Agent Sessions composer.
  AgentComposerPolicySelected(@app.AgentMutationPolicyDto)
  /// Updates the optional model override in the Agent Sessions composer.
  AgentComposerModelTyped(String)
  /// Updates the prompt text in the Agent Sessions composer.
  AgentComposerPromptTyped(String)
  /// Submits `start_agent_session` from the composer.
  AgentStartSubmitted
  /// `start_agent_session` succeeded for `client_request_id`.
  AgentStartSucceeded(String, @app.StartAgentSessionReply)
  /// `start_agent_session` failed for `client_request_id` with typed failure cause.
  AgentStartFailed(String, AgentRpcFailure)
  /// Updates the follow-up turn prompt inside a session transcript.
  AgentFollowUpPromptTyped(String)
  /// Submits a follow-up turn to `session_id`.
  AgentTurnSubmitted(String)
  /// Retries a failed or interrupted turn's prompt as a new follow-up turn in `session_id`.
  AgentTurnRetryRequested(session_id~ : String, turn_id~ : String)
  /// `send_agent_turn` succeeded for `client_request_id`.
  AgentTurnSucceeded(String, @app.SendAgentTurnReply)
  /// `send_agent_turn` failed for `client_request_id` with typed failure cause.
  AgentTurnFailed(String, AgentRpcFailure)
  /// Retries an unconfirmed dropped submission safely with the same frozen request and `client_request_id`.
  AgentRetrySubmit
  /// Discards a `ReconciledMissing` frozen submission so the user can edit a fresh request.
  AgentSubmitDiscardRequested
  /// Requests cancellation of the active turn in `session_id`.
  AgentCancelRequested(String)
  /// `cancel_agent_session` succeeded.
  AgentCancelSucceeded(@app.CancelAgentSessionReply)
  /// `cancel_agent_session` failed.
  AgentCancelFailed(String)
  /// Requests atomic application of one verified `ReadOnly` single-file proposal.
  AgentProposalApplyRequested(
    session_id~ : String,
    turn_id~ : String,
    proposal_id~ : String,
    expected_fingerprint~ : String?,
  )
  /// `apply_agent_proposal` returned a typed `ApplyAgentProposalReply`.
  AgentProposalApplied(@app.ApplyAgentProposalReply)
  /// `apply_agent_proposal` failed at transport/RPC level.
  AgentProposalApplyFailed(String)
  /// Prepares a rebase follow-up prompt after a `StaleConflict` apply outcome.
  AgentProposalRebaseRequested(target_path~ : String)
  /// Toggles expanded/collapsed tool activity and reasoning details for one turn.
  AgentTurnToolsToggled(String, String)
}

///|
/// A call of the server.
#derive(Eq, Debug)
pub(all) enum ServerCall {
  AutomationCall(Int32, AutomationOperation)
  GovernanceCall(Int32, GovernanceRpc)
  ImprovementCall(@app.ImprovementRequest)
  GuidedSetup(Int32, @app.SetupRequest)
  RepositorySetup(Int32, @app.RepositorySetupRequest)
  AssistSetup(Int32, @app.SetupAssistRequest)
  PlanIssue(Int32, @app.IssuePlanRequest)
  ClaudeSettingsCall(Int32, @app.ClaudePreferenceAction)
  GitHub(Int32, @app.GitHubIntent)
  ReadInfo
  ReadProjects
  ReadProfiles
  ReadRuns(@app.ProjectId)
  ReadRepositoryRuns(@app.ProjectId)
  ReadWorkspaces(@app.ProjectId)
  ReadWorkspaceSources(@app.WorkspaceRef)
  ReadWorkspaceIntent(@app.WorkspaceRef)
  ReadWorkspaceDictionary(@app.WorkspaceRef)
  ReadWorkspaceKnowledge(@app.WorkspaceRef)
  ReadWorkspaceProducts(@app.WorkspaceRef)
  /// Reads the roadmaps and the milestones. The number names the request.
  ReadPlanning(Int32, @app.ListPlanningRequest)
  RefreshMapped(Int32, @app.RefreshCounterpartsRequest)
  MappingChoices(Int32, @app.ListCounterpartChoicesRequest)
  PreviewMapping(Int32, @app.MilestoneMappingRequest)
  SaveMapping(Int32, @app.SaveMilestoneMappingRequest)
  CreateGitHubMilestone(Int32, @app.CreateGitHubMilestone)
  ReadMilestoneWork(Int32, @app.ReadMilestoneWorkRequest)
  ChangeMilestoneWork(Int32, @app.ChangeMilestoneWorkRequest)
  RecordMilestoneResult(Int32, @app.RecordMilestoneResultRequest)
  CheckLedgerRecords(Int32, @app.ProjectId)
  PreviewLedgerRepair(Int32, @app.PreviewLedgerRepairRequest)
  ConfirmLedgerRepair(Int32, @app.ConfirmLedgerRepairRequest)
  UndoLedgerRepair(Int32, @app.UndoLedgerRepairRequest)
  PrepareRepairRecordsPrompt(
    Int32,
    @app.ProjectId,
    @app.WorkspaceRef?,
    @app.PrepareRepairRecordsPromptRequest,
  )
  ApplyRepairSuggestion(Int32, @app.ApplyRepairSuggestionRequest)
  /// Reads connected personal work sources for a workspace, guarded by a per-project sequence.
  ReadWorkspaceWork(@app.WorkspaceRef, Int32)
  /// Reads routed review requests and notices for a workspace, guarded by a per-project sequence.
  ReadWorkspaceReviews(@app.WorkspaceRef, Int32)
  /// Reads per-item Rego decision replay and optional DRY snapshot explanation, guarded by a per-workspace sequence.
  ReadWorkspaceDecision(@app.WorkspaceRef, Int32)
  /// Submits a revision-bound, idempotent response to a routed review request,
  /// tagged with `(op_id, target)` for delayed-reply correlation.
  SubmitReviewResponse(Int32, ReviewRef, @app.SubmitReviewResponse)
  PreviewProductDraft(Int32, @app.PreviewProductDraftRequest)
  PreviewProductAssistSubset(Int32, @app.PreviewProductDraftRequest)
  ListFormAssistProviders(Int32, @app.ListAgentProvidersRequest)
  SaveProductResource(@app.SaveProductResourceRequest)
  ArchiveProductResource(@app.ArchiveProductResourceRequest)
  RestoreProductResource(@app.RestoreProductResourceRequest)
  BinProductResource(@app.BinProductResourceRequest)
  PurgeProductTrash(@app.PurgeProductTrashRequest)
  CreateDictionaryConcept(@app.AddDictionaryConcept)
  EvaluateWorkspaceSdlc(@app.WorkspaceRef)
  /// Reads the problems of a workspace. The number is of this call: a reply
  /// with an older number is ignored.
  ReadWorkspaceProblems(@app.WorkspaceRef, Int32)
  PersistWorkspaceWorkflow(@app.SaveWorkspaceWorkflow)
  Add(String)
  /// Records that the user opens the project.
  RecordOpen(@app.ProjectId)
  /// Records that the user opens a specific peer workspace.
  RecordOpenWorkspace(@app.WorkspaceRef)
  Remove(@app.ProjectId)
  ReadDiagnostics
  ReadActivity
  ReadProcesses(Int32)
  StopInstance(@app.InstanceName)
  LaunchInstanceLink(@app.InstanceName)
  ReadChoices(Int64, @app.ReadWorkspaceChoices)
  BindCheckout(Int64, @app.BindWorkspace)
  BindBranch(Int64, @app.BindExistingBranch)
  ConfirmSaved(Int64, @app.ConfirmWorkspaces)
  ForgetCheckout(Int64, @app.ForgetWorkspace)
  CreateWorkspace(Int64, @app.CreateWorkspace)
  RenameWorkspace(Int64, @app.RenameWorkspace)
  ResetWorkspace(Int64, @app.ResetWorkspace)
  DeleteWorkspace(Int64, @app.DeleteWorkspace)
  ReadUiConfig(@app.UiConfigRequest)
  SaveUiConfig(@app.SaveUiConfigRequest)
  ReadConfigFiles(@app.ListConfigFilesRequest)
  SaveConfigFile(@app.SaveConfigFileRequest)
  ReadWorkspaceComments(@app.WorkspaceRef)
  ReadWorkspaceSource(SourceRequest)
  ReadDocumentText(@app.ReadDocumentText)
  ReadReviewFiles(Int32, @app.ReadReviewFiles)
  ReadResourceView(@app.ReadResourceView)
  ReadScorecard(@app.ReadScorecardRequest)
  ReadRulePlan(@app.WorkspaceRef, @app.WireRuleScope, Int32)
  ReadRuleDefinition(@app.WorkspaceRef, @app.WireRuleDefinitionTarget, Int32)
  AddComment(@app.AddComment, CommentWrite)
  SetThreadState(@app.SetThreadState)
  AttachResource(@app.AttachResource)
  ConvertNotesLog(@app.WorkspaceRef)
  ListAgentProviders(Int32, @app.ListAgentProvidersRequest)
  ListAgentActions(Int32, @app.ListAgentActionsRequest)
  ListAgentSessions(Int32, @app.ListAgentSessionsRequest)
  ReadAgentSession(String, Int32, @app.ReadAgentSessionRequest)
  StartAgentSession(String, @app.StartAgentSessionRequest)
  SendAgentTurn(String, @app.SendAgentTurnRequest)
  CancelAgentSession(@app.CancelAgentSessionRequest)
  ApplyAgentProposal(@app.ApplyAgentProposalRequest)
  Stop
}

///|
pub extend ServerCall with Eq::{equal, not_equal}

///|
pub extend ServerCall with @debug.Debug::{to_repr}

///|
/// Closed set of page controls that receive explicit focus after render.
#derive(Eq, Debug)
pub(all) enum FocusTarget {
  PerspectiveTab(Perspective)
  WorkflowItemTrigger(Perspective, PlanView, WorkflowItemId)
  LiveItemTrigger(String)
  ReaderListenButton
  SettingsTestVoiceButton
  RulesPolicyOption(PolicyChoice)
  RulesRuleOption(SelectedRule)
  RulesGateOption(GateName)
  RulesListHeading
  RulesDetailHeading
  RulesDetailTab(RuleTab)
  RulesGateTab(GateTab)
  AgentDrawerHeading
  AgentComposerPrompt
  AgentDrawerToggle
  /// A tab of the bottom drawer.
  BottomPanelTab(DiagnosticsTab)
  /// The header or the row at a place of the list of the `Problems` tab.
  ProblemsTreeItemAt(ProblemsTreePlace)
  /// The selected row on Today and its narrow-screen detail target.
  TodaySelection
  TodayDetail
  /// A Home sub-view tab button (`Today` / `My reviews`).
  HomeSubTab(HomeView)
  /// A selectable review request card in `Home / My reviews`.
  ReviewItem(ReviewRef)
  /// A Products browse mode tab button (`Catalog` / `Capabilities` / `Roadmap`).
  ProductsModeTab(ProductsMode)
  /// The control that opens the links of the open milestone in `Roadmap`.
  MilestoneLinkButton
}

///|
pub extend FocusTarget with Eq::{equal, not_equal}

///|
pub extend FocusTarget with @debug.Debug::{to_repr}

///|
/// Returns the DOM element ID for this focus target.
pub fn FocusTarget::id(self : FocusTarget) -> String {
  match self {
    PerspectiveTab(perspective) => perspective.tab_id()
    WorkflowItemTrigger(perspective, plan_view, item_id) =>
      workflow_item_trigger_id(perspective, plan_view, item_id)
    LiveItemTrigger(trigger_id) => trigger_id
    ReaderListenButton => @ui.reader_listen_button_id
    SettingsTestVoiceButton => @ui.settings_test_voice_button_id
    RulesPolicyOption(choice) => rules_policy_option_id(choice)
    RulesRuleOption(selected) => rules_rule_option_id(selected)
    RulesGateOption(name) => rules_gate_option_id(name)
    RulesListHeading => rules_list_heading_id
    RulesDetailHeading => rules_detail_heading_id
    RulesDetailTab(tab) => rules_detail_tab_id(tab)
    RulesGateTab(tab) => rules_gate_tab_id(tab)
    AgentDrawerHeading => agent_drawer_heading_id
    AgentComposerPrompt => agent_composer_prompt_id
    AgentDrawerToggle => agent_drawer_toggle_id
    BottomPanelTab(tab) => tab.tab_id()
    ProblemsTreeItemAt(place) => place.id()
    TodaySelection => "mc-today-selection"
    TodayDetail => "mc-today-detail"
    HomeSubTab(view) => "mc-home-tab-\{view.key()}"
    ReviewItem(request_id) => review_item_dom_id(request_id)
    ProductsModeTab(mode) => mode.tab_id()
    MilestoneLinkButton => roadmap_link_button_id
  }
}

///|
/// What a step asks of the server and of the page.
#derive(Eq, Debug)
pub(all) enum Effect {
  Call(ServerCall)
  CampaignsCall(CampaignsRequest)
  ScheduleProcessRefresh(Int32)
  /// Opens the folder dialog of the system, with the desktop app and not the server.
  ChooseFolder
  ShowDialog(DialogElement)
  HideDialog(DialogElement)
  /// Scrolls the list of the palette, so that the user sees the action.
  ShowEntry(ActionId)
  /// Sets the address. The browser can go back to the old one.
  PushHash(Route)
  /// Sets the address. The browser cannot go back to the old one.
  ReplaceHash(Route)
  /// Puts the focus in the field for the path of a new project.
  FocusPath
  /// Puts the focus in the Back to Workspace button when Settings opens.
  FocusSettingsBack
  /// Moves focus to a DOM element by ID after render.
  FocusElementId(String)
  /// Redeems an access code/token on this origin or navigates to a local launch URL.
  RedeemReconnect(ReconnectSubmission)
  /// Opens a validated local Mission Control launch URL in a new browser tab.
  OpenLocalTab(@app.InstanceName, LocalLaunchUrl)
  /// Moves focus to a typed control target after render, falling back to the
  /// active visible surface.
  Focus(FocusTarget)
  /// Puts the focus in the title of the main area, if the control that had it is gone.
  KeepFocus
  /// Puts the focus in a typed control target (or its visible surface fallback)
  /// only if focus was lost or landed on an inert container.
  KeepFocusOn(FocusTarget)
  /// Puts the focus in the control that the user sees in this state of the primary
  /// sidebar, if the control that had it is gone.
  FocusPrimarySidebarControl(PrimarySidebar)
  /// Puts the focus in the control of the project header, if the control that had it
  /// is gone.
  FocusProjectHeaderControl
  /// Keeps the state for the next page of the same browser.
  StorePrimarySidebar(PrimarySidebar)
  /// Keeps the chosen profile for the next page of the same browser.
  StoreProfile(@app.ProfileId)
  /// Keeps the choice of the folder of parked runs for the next page.
  StoreParkedFolder(ParkedFolder)
  /// Keep the strip choice for the next page in this browser.
  StoreSidebarPresentation(SidebarPresentation)
  /// Keeps the resized primary sidebar width for the next page of the same browser.
  StoreSidebarWidth(SidebarWidth)
  /// Puts the focus in the top-bar Navigation Pane toggle control.
  FocusNavigationPaneControl
  /// Puts the focus in the top-bar Inspector toggle control.
  FocusInspectorPaneControl
  /// Keeps the Navigation Pane open/collapsed state.
  StoreNavigationPane(NavigationPane)
  /// Keeps the resized Navigation Pane width.
  StoreNavigationPaneWidth(NavigationPaneWidth)
  /// Keeps the resized Inspector width.
  StoreInspectorWidth(InspectorWidth)
  /// Puts the focus in the control of the top bar for the secondary sidebar, if the
  /// control that had it is gone.
  FocusSecondarySidebarControl
  /// Puts the focus in the tab of this panel of the secondary sidebar, if the control
  /// that had it is gone.
  FocusSecondaryPanelControl(SecondaryPanel)
  /// Keeps the secondary sidebar open/collapsed state.
  StoreSecondarySidebar(SecondarySidebar)
  /// Keeps the selected panel of the secondary sidebar.
  StoreSecondaryPanel(SecondaryPanel)
  /// Keeps the resized secondary sidebar width.
  StoreSecondarySidebarWidth(SecondarySidebarWidth)
  /// Keeps the right companion panel open/collapsed state.
  StoreCompanionPanel(CompanionPanel)
  /// Keeps the open state, the tab and the docked height of the bottom drawer.
  StoreBottomPanel(BottomPanelPrefs)
  LoadAgentArchive(String, Int32)
  StoreAgentArchive(String, ReadOnlyArray[String])
  FocusSessions
  /// Keeps the project header expanded/collapsed state.
  StoreProjectHeader(ProjectHeader)
  /// Keeps the color scheme for the next page of the same browser.
  StoreColorScheme(ColorScheme)
  /// Keeps the appearance choice for the next page of the same browser.
  StoreAppearance(Appearance)
  /// Save the requested contrast.
  StoreContrast(Contrast)
  /// Keeps the word-wrap preference for the next page of the same browser.
  StoreWordWrap(WordWrap)
  /// Keeps the per-section reading time preference for the next page.
  StoreSectionReadingTime(@ui.SectionReadingTime)
  /// Keeps the master voice narration preference for the next page.
  StoreVoiceNarration(@ui.VoiceNarration)
  /// Keeps the voice narration playback speed for the next page.
  StoreSpeechRate(@ui.SpeechRate)
  /// Keeps the selected browser voice preference for the next page.
  StoreVoiceChoice(@ui.VoiceChoice)
  /// Speaks one validated chunk through the guarded browser Web Speech adapter.
  SpeakChunk(
    session_id~ : @ui.SpeechSessionId,
    chunk_index~ : @ui.ChunkIndex,
    chunk~ : @ui.SpeechChunk,
    rate~ : @ui.SpeechRate,
    voice~ : @ui.VoiceChoice,
  )
  /// Cancels any active browser speech synthesis utterance.
  StopSpeech
  /// Scrolls the currently spoken document section into view after render.
  ScrollToSpeechSection(@ui.SectionIndex)
  /// Scrolls the Source view to the 0-based `data-line` index after render.
  ScrollToSourceLine(Int32)
  /// Keeps the configurable brand identity for the next page of the same browser.
  StoreBrand(BrandConfig)
  /// Opens the browser file picker to upload a custom brand image.
  PickBrandImage
  /// Copies text to the clipboard and updates feedback on the given button element ID.
  CopyText(String, String)
  /// Copy only the current GitHub prompt. No code travels in this effect.
  CopyGitHubCode(GitHubCopy)
  /// Ends the connection for good. It does not know why the server went away.
  EndConnection
  /// Ends the session of this browser or window on the server. Then each of its
  /// pages forgets its key and its state, and shows how to come back.
  EndSession
  /// Reads the selection of the browser in the Source view whose body has
  /// this DOM id.
  ReadSourceSelection(String)
  /// Scrolls the Source view whose body has the first DOM id to the mark
  /// with the second id.
  ShowSourceMark(String, String)
  /// Scrolls the element with this DOM id into view after render.
  ShowElement(String)
}

///|
pub extend Effect with Eq::{equal, not_equal}

///|
pub extend Effect with @debug.Debug::{to_repr}

///|
/// Ensures workspaces for `id` are requested when connected and the project is listed.
/// Marks `Loading` only when no `Ready` snapshot is cached yet.
fn Model::ensure_workspaces(
  self : Model,
  id : @app.ProjectId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(id) is Some(_) else {
    return (self, [])
  }
  match self.workspace_load(id) {
    Some(Ready(_)) if !force => (self, [])
    Some(Ready(_)) => (self, [Call(ReadWorkspaces(id))])
    Some(Loading) if !force => (self, [])
    _ => (self.with_workspace_load(id, Loading), [Call(ReadWorkspaces(id))])
  }
}

///|
fn Model::ensure_intent(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceIntent({ project: project_id, workspace: workspace_id, }),
  )
  match self.intent_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_intent_load(workspace_id, Loading), [call])
  }
}

///|
fn Model::ensure_dictionary(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceDictionary({ project: project_id, workspace: workspace_id, }),
  )
  match self.dictionary_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_dictionary_load(workspace_id, Loading), [call])
  }
}

///|
fn Model::ensure_knowledge(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceKnowledge({ project: project_id, workspace: workspace_id, }),
  )
  match self.knowledge_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_knowledge_load(workspace_id, Loading), [call])
  }
}

///|
fn Model::ensure_sdlc(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    EvaluateWorkspaceSdlc({ project: project_id, workspace: workspace_id, }),
  )
  match self.sdlc_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_sdlc_load(workspace_id, Loading), [call])
  }
}

///|
/// Only the visible consumers schedule their reads. Explicit refresh retries failures.
fn Model::ensure_sources(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
  revisit~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    self.find(project_id) is Some(_) &&
    self.workspace_load(project_id) is Some(Ready(Populated(set))) &&
    set.get(workspace_id) is Some({ folder: Present, .. }) else {
    return (self, [])
  }
  // Navigation may have just issued a cold read. Refresh only ready snapshots
  // on return, leaving in-flight reads and explicit retries alone.
  let refresh = force || revisit
  let active = self.settings is Closed
  let docs = self.dialog is Palette(query~, ..) && query.trim().has_prefix("#")
  let symbols = self.dialog is Palette(query~, ..) &&
    query.trim().has_prefix("@")
  let runs = self.strip is Delivery && !self.delivery_planning()
  let review = active && runs && self.perspective is Review
  let workflow = active &&
    self.strip is Process &&
    self.process_view is Workflow
  let plan = active && (self.strip is Intent || runs || workflow)
  let knowledge = active && self.strip is Knowledge
  let mut next = self
  let effects : Array[Effect] = []
  if (
      self.settings is Open(Mounts) ||
      (knowledge && self.knowledge_view is KnowledgeBase)
    ) &&
    (
      force ||
      self.sources_load(workspace_id) is Idle ||
      (revisit && self.sources_load(workspace_id) is Ready(_))
    ) {
    effects.push(
      Call(
        ReadWorkspaceSources({ project: project_id, workspace: workspace_id, }),
      ),
    )
    if !(self.sources_load(workspace_id) is Ready(_)) {
      next = next.with_sources_load(workspace_id, Loading)
    }
  }
  if (plan || docs) &&
    (
      force ||
      self.intent_load(workspace_id) is Idle ||
      (revisit && self.intent_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_intent(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if (
      (
        active &&
        runs &&
        (self.perspective is Build || self.selected_live_intent is Some(_))
      ) ||
      (active && self.is_live_inspector_open()) ||
      workflow ||
      (
        active &&
        self.strip is Intent &&
        self.intent_load(workspace_id) is Ready(_)
      ) ||
      self.settings is Open(Workflow | Scorecards)
    ) &&
    (
      force ||
      self.sdlc_load(workspace_id) is Idle ||
      (revisit && self.sdlc_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_sdlc(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if review &&
    (
      force ||
      self.comments_load(workspace_id) is Idle ||
      (revisit && self.comments_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_comments(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if (symbols || (knowledge && self.knowledge_view is Dictionary)) &&
    (
      force ||
      self.dictionary_load(workspace_id) is Idle ||
      (revisit && self.dictionary_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_dictionary(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if (docs || (knowledge && self.knowledge_view is KnowledgeBase)) &&
    (
      force ||
      self.knowledge_load(workspace_id) is Idle ||
      (revisit && self.knowledge_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_knowledge(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if ((active && self.strip is Products) || self.diagnostics.shows_problems()) &&
    (
      force ||
      self.products_load(workspace_id) is Idle ||
      (revisit && self.products_load(workspace_id) is Ready(_))
    ) {
    let (loaded, calls) = next.ensure_products(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if self.diagnostics.shows_problems() &&
    (
      force ||
      self.problems.load_of(workspace_id) is None ||
      (revisit && self.problems.load_of(workspace_id) is Some(Ready(_)))
    ) {
    let (loaded, calls) = next.ensure_problems(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    effects.append(calls)
  }
  if review &&
    self.review_surface is ReviewDecision &&
    (
      force ||
      self.decision_load(workspace_id) is None ||
      (revisit && self.decision_load(workspace_id) is Some(DecisionReady(_, _)))
    ) {
    let (loaded, calls) = next.ensure_workspace_decision(
      project_id,
      workspace_id,
      force=refresh,
    )
    next = loaded
    for fx in calls {
      effects.push(fx)
    }
  }
  let target = Some(@app.WorkspaceRef::{
    project: project_id,
    workspace: workspace_id,
  })
  if force || self.ui_config_workspace != target || self.ui_config is Idle {
    let (loaded, calls) = next.ensure_ui_config(workspace=target, force~)
    next = loaded
    effects.append(calls)
  }
  (next, effects)
}

///|
/// Whether intrinsic `mc:` vocabulary concepts are shown in Knowledge -> Data
/// Dictionary and the `@` Command Palette search.
pub fn Model::show_intrinsic_concepts(self : Model) -> Bool {
  self.dictionary_display.show_intrinsic
}

///|
/// Target scope used by the quick `Show intrinsic` toggle in Knowledge -> Data
/// Dictionary: `LocalProject` when an active workspace has a writable local
/// config path, or `User` otherwise.
pub fn Model::quick_dictionary_save_scope(self : Model) -> @app.UiConfigScope {
  guard self.active_workspace_ref() is Some(_) else { return User }
  match self.ui_config {
    Ready(cfg) =>
      match cfg.scopes.iter().find_first(s => s.scope == LocalProject) {
        Some(info) =>
          if info.writable && info.target_path is Some(_) {
            LocalProject
          } else {
            User
          }
        None => User
      }
    Idle | Loading | Failed(_) => LocalProject
  }
}

///|
/// Clears selected graph/concept pointers if they point to an `Intrinsic`
/// resource while intrinsic concepts are hidden.
fn Model::cleared_hidden_intrinsic_selection(self : Model) -> Model {
  if self.show_intrinsic_concepts() {
    return self
  }
  let mut next_graph = self.selected_live_dict_graph
  let mut next_concept = self.selected_live_concept
  match self.active_live_dictionary() {
    Some(dict) => {
      if next_graph is Some(gid) {
        let is_intrinsic_graph = dict.graphs
          .iter()
          .any(g => g.id == gid && g.origin == Intrinsic)
        if is_intrinsic_graph {
          next_graph = None
        }
      }
      if next_concept is Some(iri) {
        let is_intrinsic_concept = dict.concepts
          .iter()
          .any(c => c.iri == iri && c.origin == Intrinsic)
        if is_intrinsic_concept {
          next_concept = None
        }
      }
    }
    None => if next_graph == Some("urn:mc:dict:intrinsic") { next_graph = None }
  }
  if next_graph == self.selected_live_dict_graph &&
    next_concept == self.selected_live_concept {
    self
  } else {
    {
      ..self,
      selected_live_dict_graph: next_graph,
      selected_live_concept: next_concept,
    }
  }
}

///|
/// Requests resolved UI layout config (`moon-lander-config`) for the optional workspace.
fn Model::ensure_ui_config(
  self : Model,
  workspace~ : @app.WorkspaceRef?,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let same_target = self.ui_config_workspace == workspace
  let call : Effect = Call(ReadUiConfig({ workspace, }))
  match self.ui_config {
    Ready(_) if same_target && !force => (self, [])
    Ready(_) => ({ ..self, ui_config_workspace: workspace, }, [call])
    Loading if same_target && !force => (self, [])
    _ =>
      ({ ..self, ui_config: Loading, ui_config_workspace: workspace, }, [call])
  }
}

///|
/// Active `WorkspaceRef` for the currently open project and workspace, if any.
pub fn Model::active_workspace_ref(self : Model) -> @app.WorkspaceRef? {
  match (self.open_id(), self.active_workspace_value()) {
    (Some(project), Some(ws)) => Some({ project, workspace: ws.id, })
    _ => None
  }
}

///|
/// Returns the pending line jump for the configuration code editor, if any
/// (design NAV-2).
pub fn Model::focused_config_line(self : Model) -> FocusedConfigLine? {
  self.focused_config_line
}

///|
/// Returns the loaded `ConfigFileEntry` for `scope`, if config files have loaded.
pub fn Model::config_file_entry(
  self : Model,
  scope : @app.ConfigFileScope,
) -> @app.ConfigFileEntry? {
  match self.config_files {
    Ready(files) => files.entries.iter().find_first(e => e.scope == scope)
    Idle | Loading | Failed(_) => None
  }
}

///|
/// Returns the active editor buffer text for `scope` (unsaved draft if present,
/// otherwise the loaded file text from disk).
pub fn Model::config_editor_text(
  self : Model,
  scope : @app.ConfigFileScope,
) -> String {
  for pair in self.config_editor_drafts {
    if pair.0 == scope {
      return pair.1
    }
  }
  match self.config_file_entry(scope) {
    Some(entry) => entry.content
    None => ""
  }
}

///|
/// True when `scope` has unsaved edits differing from its loaded disk content.
pub fn Model::config_editor_is_dirty(
  self : Model,
  scope : @app.ConfigFileScope,
) -> Bool {
  for pair in self.config_editor_drafts {
    if pair.0 == scope {
      let disk = match self.config_file_entry(scope) {
        Some(entry) => entry.content
        None => ""
      }
      return pair.1 != disk
    }
  }
  false
}

///|
/// True when `scope` is currently editable in the Config Editor.
pub fn Model::config_editor_can_edit(
  self : Model,
  scope : @app.ConfigFileScope,
) -> Bool {
  guard self.connection is Connected else { return false }
  match self.config_file_entry(scope) {
    Some(entry) => entry.writable
    None => false
  }
}

///|
fn Model::with_config_draft(
  self : Model,
  scope : @app.ConfigFileScope,
  text : String,
) -> Model {
  let disk = match self.config_file_entry(scope) {
    Some(entry) => entry.content
    None => ""
  }
  let next : Array[(@app.ConfigFileScope, String)] = []
  for pair in self.config_editor_drafts {
    if pair.0 != scope {
      next.push(pair)
    }
  }
  if text != disk {
    next.push((scope, text))
  }
  { ..self, config_editor_drafts: ReadOnlyArray::from_array(next), }
}

///|
fn Model::without_config_draft(
  self : Model,
  scope : @app.ConfigFileScope,
) -> Model {
  let next : Array[(@app.ConfigFileScope, String)] = []
  for pair in self.config_editor_drafts {
    if pair.0 != scope {
      next.push(pair)
    }
  }
  { ..self, config_editor_drafts: ReadOnlyArray::from_array(next), }
}

///|
/// Drops workspace-scoped config editor drafts (`Project` and `LocalOverride`)
/// and invalidates cached `config_files` whenever the active workspace changes
/// so edits from one workspace can never overwrite another workspace's config.
fn Model::reset_workspace_config_state(self : Model) -> Model {
  let kept : Array[(@app.ConfigFileScope, String)] = []
  for pair in self.config_editor_drafts {
    if pair.0 != Project && pair.0 != LocalOverride {
      kept.push(pair)
    }
  }
  {
    ..self,
    config_files: Idle,
    config_editor_drafts: ReadOnlyArray::from_array(kept),
    config_file_save: ConfigFileSaveIdle,
    config_editor_version: self.config_editor_version + 1,
    focused_config_line: None,
    pending_config_problem: None,
    rule_plans: { ..self.rule_plans, pending_target: None, },
    agents: self.agents.clear_workspace_scoped_composer(),
  }
}

///|
fn Model::ensure_config_files(
  self : Model,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let call : Effect = Call(
    ReadConfigFiles({ workspace: self.active_workspace_ref(), }),
  )
  match self.config_files {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => ({ ..self, config_files: Loading, }, [call])
  }
}

///|
fn starter_config_template(
  scope : @app.ConfigFileScope,
  format : @app.ConfigFileFormat,
) -> String {
  match format {
    Yaml =>
      "# Mission Control configuration (\{scope.label()})\nui:\n  panels:\n    # navigation | inspector | secondary\n    navigation: navigation\n    inspector: inspector\n    project: secondary\n"
    Toml =>
      "# Mission Control configuration (\{scope.label()})\n\n[ui.panels]\n# Assign each panel to: \"navigation\" | \"inspector\" | \"secondary\"\nnavigation = \"navigation\"\ninspector = \"inspector\"\nproject = \"secondary\"\n\n# [logging]\n# level = \"information\"\n\n# [kb]\n# use = [\"./docs\"]\n"
  }
}

///|
/// Requests composed sources for the currently active populated workspace.
fn Model::ensure_active_sources(
  self : Model,
  force~ : Bool = false,
  revisit~ : Bool = false,
) -> (Model, Array[Effect]) {
  match (self.open_id(), self.active_workspace_value()) {
    (Some(project_id), Some(ws)) =>
      self.ensure_sources(project_id, ws.id, force~, revisit~)
    _ => (self, [])
  }
}

///|
/// Applies a fresh workspace state for `id`, reconciling the active workspace and URL hash
/// when `id` is the open project.
fn Model::apply_workspaces(
  self : Model,
  id : @app.ProjectId,
  result : @app.ProjectWorkspaces,
) -> (Model, Array[Effect]) {
  let updated = self.with_workspace_load(id, Ready(result))
  guard updated.open_id() == Some(id) else { return (updated, []) }
  match result {
    Populated(set) =>
      match updated.active_workspace_id() {
        Some(ws_id) if set.get(ws_id) is Some(_) =>
          updated.ensure_sources(id, ws_id)
        Some(_) => {
          // Hash named a workspace that no longer exists: fall back to the default
          // workspace and update the URL hash.
          let fallback = set.default_id()
          let next_route = Route::WorkspaceRoute(id, fallback)
          let target : NavTarget = {
            ..updated.nav_target(),
            route: next_route,
          }
          let history = updated.history.replace_current(target)
          let next = {
            ..updated,
            open_place: next_route,
            live_inspector: LiveInspectorClosed,
            history,
          }
          let (next, src_effects) = next.ensure_sources(id, fallback)
          (next, [ReplaceHash(next_route), ..src_effects])
        }
        None => {
          let def = set.default_id()
          let next_route = Route::WorkspaceRoute(id, def)
          let target : NavTarget = {
            ..updated.nav_target(),
            route: next_route,
          }
          let history = updated.history.replace_current(target)
          let next = {
            ..updated,
            open_place: next_route,
            live_inspector: LiveInspectorClosed,
            history,
          }
          next.ensure_sources(id, def)
        }
      }
    Empty | Unavailable(..) =>
      if updated.active_workspace_id() is Some(_) {
        let next_route = Route::ProjectRoute(id)
        let target : NavTarget = { ..updated.nav_target(), route: next_route, }
        let history = updated.history.replace_current(target)
        (
          {
            ..updated,
            open_place: next_route,
            live_inspector: LiveInspectorClosed,
            history,
          },
          [ReplaceHash(next_route)],
        )
      } else {
        ({ ..updated, live_inspector: LiveInspectorClosed, }, [])
      }
  }
}

///|
/// Opens a project and sets the address of the page.
fn Model::show(
  self : Model,
  id : @app.ProjectId,
  workspace~ : @app.WorkspaceId? = None,
  record~ : Bool,
) -> (Model, Array[Effect]) {
  guard self.open_id() != Some(id) ||
    (workspace is Some(w) && Some(w) != self.active_workspace_id()) else {
    self.show_place_again()
  }
  let resolved_route : Route = match workspace {
    Some(w) => WorkspaceRoute(id, w)
    None =>
      match self.workspace_load(id) {
        Some(Ready(Populated(set))) => WorkspaceRoute(id, set.default_id())
        _ => ProjectRoute(id)
      }
  }
  let strip = self.strip_for_place()
  let target : NavTarget = {
    ..self.nav_target(),
    route: resolved_route,
    strip,
  }
  let next = {
    ..self.visit(target).reset_workspace_config_state(),
    open_place: resolved_route,
    strip,
    settings: Closed,
    diagram_overlay: None,
    live_inspector: LiveInspectorClosed,
    products_selection: if self.active_workspace_id() ==
      resolved_route.workspace() {
      self.products_selection
    } else {
      LandscapeGraph
    },
    products_authoring: if self.active_workspace_id() ==
      resolved_route.workspace() {
      self.products_authoring
    } else {
      self.products_authoring.reset_for_workspace_switch()
    },
  }
  let (next, ws_effects) = next.ensure_workspaces(id, force=true)
  let hash_route : Route = match workspace {
    Some(w) => WorkspaceRoute(id, w)
    None => ProjectRoute(id)
  }
  let effects : Array[Effect] = [PushHash(hash_route)]
  if record {
    match workspace {
      Some(ws_id) =>
        if self.connection is Connected && self.find(id) is Some(_) {
          effects.push(
            Call(RecordOpenWorkspace({ project: id, workspace: ws_id, })),
          )
        }
      None => effects.append(self.record_open(id))
    }
  }
  effects.append(ws_effects)
  if self.loses_control(next) {
    effects.push(KeepFocus)
  }
  (next, effects)
}

///|
/// Switches to a specific peer workspace of a project, updating the URL hash and
/// recording the workspace open on the server when connected.
fn Model::show_workspace(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  record~ : Bool,
) -> (Model, Array[Effect]) {
  let next_route = Route::WorkspaceRoute(project_id, workspace_id)
  guard self.open_place != next_route else { self.show_place_again() }
  let strip = self.strip_for_place()
  let target : NavTarget = { ..self.nav_target(), route: next_route, strip, }
  let next = {
    ..self.visit(target).reset_workspace_config_state(),
    open_place: next_route,
    strip,
    settings: Closed,
    diagram_overlay: None,
    live_inspector: LiveInspectorClosed,
    products_selection: if self.active_workspace_id() == Some(workspace_id) {
      self.products_selection
    } else {
      LandscapeGraph
    },
    products_authoring: if self.active_workspace_id() == Some(workspace_id) {
      self.products_authoring
    } else {
      self.products_authoring.reset_for_workspace_switch()
    },
  }
  let (next, ws_effects) = if self.open_id() != Some(project_id) {
    next.ensure_workspaces(project_id, force=true)
  } else {
    (next, [])
  }
  let (next, src_effects) = next.ensure_sources(project_id, workspace_id)
  let effects : Array[Effect] = [PushHash(next_route)]
  if record && self.connection is Connected && self.find(project_id) is Some(_) {
    effects.push(
      Call(
        RecordOpenWorkspace({ project: project_id, workspace: workspace_id, }),
      ),
    )
  }
  effects.append(ws_effects)
  effects.append(src_effects)
  if self.loses_control(next) {
    effects.push(KeepFocus)
  }
  (next, effects)
}

///|
/// Reconciles `route` against cached workspaces so a disappeared workspace URN
/// falls back to the project's default workspace (or `ProjectRoute` if empty or
/// unavailable). Returns `(resolved_route, changed)`.
fn Model::reconcile_route(self : Model, route : Route) -> (Route, Bool) {
  match route {
    NoRoute | HomeRoute => (route, false)
    ProjectRoute(pid) =>
      match self.workspace_load(pid) {
        Some(Ready(Populated(set))) =>
          (WorkspaceRoute(pid, set.default_id()), true)
        _ => (ProjectRoute(pid), false)
      }
    WorkspaceRoute(pid, wid) =>
      match self.workspace_load(pid) {
        Some(Ready(Populated(set))) =>
          match set.get(wid) {
            Some(_) => (route, false)
            None => (WorkspaceRoute(pid, set.default_id()), true)
          }
        Some(Ready(Empty | Unavailable(..))) => (ProjectRoute(pid), true)
        _ => (route, false)
      }
  }
}

///|
/// Applies a `NavTarget` popped from `NavHistory` (via Back or Forward),
/// reconciling stale workspace URNs against cached project workspaces.
fn Model::apply_history(
  self : Model,
  history : NavHistory,
  target : NavTarget,
) -> (Model, Array[Effect]) {
  let (resolved_route, reconciled) = self.reconcile_route(target.route)
  let next_history = if reconciled {
    history.replace_current({ ..target, route: resolved_route, })
  } else {
    history
  }
  let place_changed = resolved_route != self.open_place
  let workspace_changed = resolved_route.project() != self.open_id() ||
    resolved_route.workspace() != self.active_workspace_id()
  let main_surface = match self.main_surface {
    WorkspaceSource(_, _) | ResolvingDocument(_, _) => PerspectiveSurface
    other => other
  }
  let next = {
    ..self,
    open_place: resolved_route,
    perspective: target.perspective,
    roadmap: self.roadmap.restore_location(target.planning),
    strip: target.strip,
    delivery_view: DeliveryView::of_perspective(target.perspective).unwrap_or(
      self.delivery_view,
    ),
    plan_view: target.plan_view,
    process_view: target.process_view,
    review_doc: target.review_doc,
    knowledge_view: target.knowledge_view,
    main_surface,
    settings: Closed,
    diagram_overlay: None,
    live_inspector: LiveInspectorClosed,
    history: next_history,
    agents: if workspace_changed {
      self.agents.clear_workspace_scoped_composer()
    } else {
      self.agents
    },
  }
  let effects : Array[Effect] = []
  if self.strip is Process && target.strip is Intent && !place_changed {
    effects.push(
      FocusElementId(
        match self.workflow_origin {
          Some(id) if target.plan_view is Board => lane_trigger_id(id)
          _ => workflow_trigger_id
        },
      ),
    )
  } else if target.strip is Process && target.process_view is Workflow {
    effects.push(FocusElementId("mc-process-workflow"))
  }
  let mut final_model = next
  // The address follows the place and the strip, so Back from Delivery to Home
  // writes `#/home` (design UI-3).
  if next.route() != self.route() {
    effects.push(
      if reconciled {
        ReplaceHash(next.route())
      } else {
        PushHash(next.route())
      },
    )
  }
  if place_changed {
    match resolved_route {
      WorkspaceRoute(pid, wid) => {
        if self.connection is Connected && self.find(pid) is Some(_) {
          effects.push(
            Call(RecordOpenWorkspace({ project: pid, workspace: wid, })),
          )
        }
        let (loaded, ws_effects) = final_model.ensure_workspaces(pid)
        final_model = loaded
        effects.append(ws_effects)
        let (loaded, src_effects) = final_model.ensure_sources(pid, wid)
        final_model = loaded
        effects.append(src_effects)
      }
      ProjectRoute(pid) => {
        effects.append(self.record_open(pid))
        let (loaded, ws_effects) = final_model.ensure_workspaces(pid)
        final_model = loaded
        effects.append(ws_effects)
      }
      NoRoute | HomeRoute => ()
    }
    if self.loses_control(final_model) {
      effects.push(KeepFocus)
    }
  }
  (final_model, effects)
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
/// The model with this dialog, if no other dialog is open.
fn Model::open_dialog(self : Model, dialog : Dialog) -> (Model, Array[Effect]) {
  guard self.dialog is NoDialog && dialog.element() is Some(element) else {
    (self, [])
  }
  ({ ..self, dialog, sidebar_hover: None, }, [ShowDialog(element)])
}

///|
/// The model with no notice. The button that closes the notice can have the focus.
fn Model::dismiss_notice(self : Model) -> (Model, Array[Effect]) {
  guard self.notice is Some(_) else { (self, []) }
  ({ ..self, notice: None, }, [KeepFocus])
}

///|
/// The model with no dialog. The browser gives the focus back to the control that had
/// it before the dialog, but that control can be gone.
fn Model::close_dialog(self : Model) -> (Model, Array[Effect]) {
  match self.dialog.element() {
    Some(element) =>
      ({ ..self, dialog: NoDialog, }, [HideDialog(element), KeepFocus])
    None => (self, [])
  }
}

///|
/// The model of a view that ended. Keeps an already-open `ReconnectDialog` open
/// so typing a code is not interrupted when the session check completes.
fn Model::end(
  self : Model,
  connection : ConnectionState,
) -> (Model, Array[Effect]) {
  let (model, effects) = match self.dialog {
    ReconnectDialog(_) => (self, [])
    _ => {
      let (closed, close_effects) = self.close_dialog()
      // The controls of the page go away, also without a dialog.
      let effects = if close_effects.is_empty() {
        [KeepFocus]
      } else {
        close_effects
      }
      (closed, effects)
    }
  }
  (
    {
      ..model.clear_in_flight_loads(),
      connection,
      notice: None,
      diagram_overlay: None,
      sidebar_hover: None,
      live_inspector: LiveInspectorClosed,
    },
    effects,
  )
}

///|
/// The change of the list or of the open project removes a control from the page, or
/// moves it. Both take the focus from the control. An open project and an empty list
/// have a button in the main area, and each project has its own one.
fn Model::loses_control(self : Model, next : Model) -> Bool {
  guard self.projects is Some(projects) else { false }
  let rows = next.projects.unwrap_or([])
  if self.open_project() is Some(project) &&
    !(next.open_project() is Some(other) && other.id == project.id) {
    true
  } else if projects.is_empty() {
    !rows.is_empty()
  } else {
    // New projects after the old ones move no row.
    projects.length() > rows.length() ||
    !projects.iter().zip(rows.iter()).all(pair => pair.0.id == pair.1.id)
  }
}

///|
/// The model that shows a failure. The status bar shows a lost connection, so a
/// failure that comes from the loss has no text.
fn Model::show_failure(self : Model, message : String) -> Model {
  guard self.connection is Connected else { self }
  { ..self, notice: Some(message), }
}

///|
/// Does an action that is enabled, with no open dialog.
fn Model::do_action(self : Model, action : Action) -> (Model, Array[Effect]) {
  match action {
    OpenProject(project) => {
      let (next, effects) = self.show(project.id, record=true)
      ({ ..next, main_surface: PerspectiveSurface, }, effects)
    }
    OpenWorkspace(project, workspace) => {
      let (next, effects) = self.show_workspace(
        project.id,
        workspace.id,
        record=true,
      )
      ({ ..next, main_surface: PerspectiveSurface, }, effects)
    }
    JumpToSymbol(iri~, ..) => {
      let moved = self.with_perspective(Knowledge)
      let history = if self.perspective != Knowledge {
        self.history.push(moved.nav_target())
      } else {
        self.history
      }
      (
        {
          ..moved,
          knowledge_view: Dictionary,
          selected_live_concept: Some(iri),
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          history,
        },
        [],
      )
    }
    JumpToSpec(index~, ..) => {
      let moved = self.with_perspective(Review)
      let history = if self.perspective != Review {
        self.history.push(moved.nav_target())
      } else {
        self.history
      }
      (
        {
          ..moved,
          live_review_target: CurrentSpecifications,
          review_surface: ReviewReader,
          selected_live_doc: index,
          live_inspector: LiveInspectorClosed,
          review_change_picker_open: false,
          review_change_query: "",
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          history,
        },
        [],
      )
    }
    JumpToKbDoc(doc_id~, ..) => {
      let moved = self.with_perspective(Knowledge)
      let history = if self.perspective != Knowledge {
        self.history.push(moved.nav_target())
      } else {
        self.history
      }
      (
        {
          ..moved,
          knowledge_view: KnowledgeBase,
          kb_surface: KbReader,
          selected_live_kb_doc: Some(doc_id),
          selected_live_kb_bundle: None,
          kb_query: "",
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          history,
        },
        [],
      )
    }
    AddWorkspaceAction(project) =>
      if self.discovery == Some(project.id) &&
        self.selected_run is Some(BranchRun(_)) {
        self.read_choices(project, None, Discover)
      } else {
        self.open_dialog(WorkspaceLifecycleDialog(manual_registration(project)))
      }
    ForgetWorkspaceAction(project, workspace) =>
      self.read_choices(project, Some(workspace), Saved)
    DiscoverAction(project) =>
      (
        {
          ..self,
          strip: Delivery,
          roadmap: { ..self.roadmap, planning: false, },
          discovery: Some(project.id),
          settings: Closed,
        },
        [],
      )
    CreateWorkspaceAction(project) => {
      let (next, effects) = self.open_dialog(
        WorkspaceLifecycleDialog(WorkspaceDialogState::create(project)),
      )
      (next, [..effects, FocusElementId(workspace_dialog_primary_input_id)])
    }
    RenameWorkspaceAction(project, workspace) => {
      let (next, effects) = self.open_dialog(
        WorkspaceLifecycleDialog(
          WorkspaceDialogState::rename(project, workspace),
        ),
      )
      (next, [..effects, FocusElementId(workspace_dialog_primary_input_id)])
    }
    ResetWorkspaceAction(project, workspace) => {
      let (next, effects) = self.open_dialog(
        WorkspaceLifecycleDialog(
          WorkspaceDialogState::reset(project, workspace),
        ),
      )
      (next, [..effects, FocusElementId(workspace_dialog_primary_input_id)])
    }
    DeleteWorkspaceAction(project, workspace) =>
      self.open_dialog(
        WorkspaceLifecycleDialog(
          WorkspaceDialogState::delete(project, workspace),
        ),
      )
    AddProject => self.open_dialog(Dialog::add())
    CaptureFeedback => self.open_dialog(FeedbackDialog(self.feedback_draft()))
    RemoveProject(project) => {
      let (model, effects) = self.dismiss_notice()
      (model, [Call(Remove(project.id)), ..effects])
    }
    SelectStripItem(Knowledge) if self.demo_project() is Some(_) =>
      self.do_action(SetKnowledgeView(KnowledgeBase))
    SelectStripItem(Delivery) | SetProductsMode(Roadmap) =>
      self.show_delivery_plans(false)
    SelectStripItem(Process) =>
      (
        self.show_process(
          if self.demo_project() is Some(_) {
            Workflow
          } else {
            Automation
          },
        ),
        [],
      )
    SelectStripItem(item) =>
      match item.perspective(self.delivery_view) {
        // With an open project, the item opens its perspective.
        Some(perspective) if self.has_perspectives() =>
          self.do_action(SetPerspective(perspective))
        // Without one, the strip marks the item, and the main area asks for a
        // project (spec "Strip items open views", "No open project").
        _ => {
          let base = { ..self, strip: item, }
          let next_model = {
            ..base,
            main_surface: PerspectiveSurface,
            settings: Closed,
            sidebar_hover: None,
            live_inspector: LiveInspectorClosed,
            history: self.history.push(base.nav_target()),
          }
          if item is Products {
            match next_model.active_workspace_ref() {
              Some({ project, workspace, }) =>
                next_model.ensure_products(project, workspace)
              None => (next_model, [])
            }
          } else {
            (next_model, [])
          }
        }
      }
    SetPerspective(perspective) => {
      let keep_pinned = self.inspector_dock is Pinned &&
        (perspective is Plan || perspective is Build)
      let base = if keep_pinned {
        self
      } else {
        self.update_active_mockup(ws => ws.close_inspector())
      }
      let moved = base.with_perspective(perspective)
      let history = base.history.push(moved.nav_target())
      (
        {
          ..moved,
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          live_inspector: if keep_pinned {
            base.live_inspector
          } else {
            LiveInspectorClosed
          },
          history,
        },
        [],
      )
    }
    SetKnowledgeView(knowledge_view) => {
      let base = self.update_active_mockup(ws => ws.close_inspector())
      let moved = { ..base.with_perspective(Knowledge), knowledge_view, }
      let history = base.history.push(moved.nav_target())
      (
        {
          ..moved,
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          live_inspector: LiveInspectorClosed,
          history,
        },
        [],
      )
    }
    SetHomePersona(home_persona) => {
      // Keep even an implicit first selection when the new perspective reorders the list.
      let selection = self.today().selection()
      let moved = if self.strip is Home {
        { ..self, home_persona, settings: Closed, sidebar_hover: None, }
      } else {
        let with_strip = {
          ..self,
          strip: Home,
          home_persona,
          settings: Closed,
          sidebar_hover: None,
          live_inspector: LiveInspectorClosed,
        }
        { ..with_strip, history: self.history.push(with_strip.nav_target()), }
      }
      let moved = { ..moved, today_selection: selection, }
      moved.request_setup(Persona(home_persona.key()), None)
    }
    SetHomeView(home_view) => {
      let moved = if self.strip is Home {
        {
          ..self,
          home_view,
          main_surface: PerspectiveSurface,
          approval_view_open: if home_view is Today {
            false
          } else {
            self.approval_view_open
          },
          settings: Closed,
          sidebar_hover: None,
        }
      } else {
        let with_strip = {
          ..self,
          strip: Home,
          home_view,
          main_surface: PerspectiveSurface,
          settings: Closed,
          sidebar_hover: None,
          live_inspector: LiveInspectorClosed,
        }
        { ..with_strip, history: self.history.push(with_strip.nav_target()), }
      }
      // An explicit tab selection outranks a delayed first-use reply.
      let setup = moved.setup
      let moved = {
        ..moved,
        setup: {
          ..setup,
          return_view: if home_view is Setup && !(self.home_view is Setup) {
            self.home_view
          } else {
            setup.return_view
          },
          destination: if setup.destination is Outside {
            Overview
          } else {
            setup.destination
          },
        },
      }
      let moved = moved.repository_tab(self.home_view)
      let (loaded, rev_fx) = if home_view is MyReviews {
        moved.ask_home_reviews(moved.project_ids(), force=false)
      } else {
        (moved, [])
      }
      // Re-read current membership when reopening the checklist. Keep a
      // parked editor intact and never restart a provider or Account session.
      let (loaded, refresh) = if home_view is Setup &&
        !(self.home_view is Setup) &&
        self.strip is Home &&
        loaded.connection is Connected &&
        loaded.repository is None &&
        !setup.pending &&
        !setup.panel.visible() &&
        (
          setup.screen is (None | Some(ReviewSetup)) ||
          (
            setup.screen is Some(Catalog) &&
            setup.draft.association.page is SavedLinks
          )
        ) &&
        setup.report is Some({ project: Some(_), .. }) {
        loaded.request_setup(Status, setup.screen)
      } else {
        (loaded, [])
      }
      (loaded, [..rev_fx, ..refresh, Focus(HomeSubTab(home_view))])
    }
    SetProductsMode(mode) => {
      let mut moved = if self.strip is Products {
        { ..self, products_mode: mode, settings: Closed, sidebar_hover: None, }
      } else {
        let with_strip = {
          ..self,
          strip: Products,
          products_mode: mode,
          settings: Closed,
          sidebar_hover: None,
          live_inspector: LiveInspectorClosed,
        }
        { ..with_strip, history: self.history.push(with_strip.nav_target()), }
      }
      let next_sel : ProductsSelection = match mode {
        Capabilities =>
          match moved.products_selection {
            SelectedCapability(_, _) => moved.products_selection
            _ =>
              match moved.active_products_report() {
                Some(report) if !report.capabilities.is_empty() =>
                  SelectedCapability(
                    report.capabilities[0].bundle_label,
                    report.capabilities[0].document_path,
                  )
                _ => moved.products_selection
              }
          }
        Catalog =>
          match moved.products_selection {
            SelectedCapability(_, _) => LandscapeGraph
            other => other
          }
        // The selection of the catalog stays for the way back.
        Roadmap => moved.products_selection
      }
      moved = { ..moved, products_selection: next_sel, }
      let (moved, prod_fx) = match moved.active_workspace_ref() {
        Some({ project, workspace, }) =>
          moved.ensure_products(project, workspace)
        None => (moved, [])
      }
      (moved, prod_fx)
    }
    NavigateBack if self.strip is Home && self.home_view is Setup =>
      if self.repository is Some(_) {
        self.repository_step(Cancel)
      } else {
        self.setup_event(Close)
      }
    NavigateBack =>
      match self.history.go_back() {
        Some((history, target)) => self.apply_history(history, target)
        None => (self, [])
      }
    NavigateForward =>
      match self.history.go_forward() {
        Some((history, target)) => self.apply_history(history, target)
        None => (self, [])
      }
    OpenSettings => {
      let initial_tab = match self.open_project() {
        Some(_) => SettingsTab::Workflow
        None => Appearance
      }
      let base = {
        ..self,
        settings: Open(initial_tab),
        diagram_overlay: None,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
        ui_config_save: UiConfigSaveIdle,
      }
      let (next, ui_effects) = base.ensure_ui_config(
        workspace=base.active_workspace_ref(),
        force=true,
      )
      (next, [FocusSettingsBack, ..ui_effects])
    }
    OpenConfigEditor(scope) => {
      let base = {
        ..self,
        settings: Closed,
        main_surface: ConfigEditorSurface(scope),
        config_editor_scope: scope,
        config_editor_version: self.config_editor_version + 1,
        config_file_save: ConfigFileSaveIdle,
        focused_config_line: None,
        pending_config_problem: None,
        diagram_overlay: None,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      base.ensure_config_files(force=true)
    }
    ToggleNavigationPane(state) => {
      let effects : Array[Effect] = []
      if state != self.navigation_pane {
        effects.push(StoreNavigationPane(state))
      }
      effects.push(FocusNavigationPaneControl)
      ({ ..self, navigation_pane: state, sidebar_hover: None, }, effects)
    }
    ToggleInspectorPane(state) => {
      let effects : Array[Effect] = []
      if self.strip is Home {
        let open = state is CompanionShown
        let panel = HomePanel::Activity
        effects.push(panel.focus_control(open))
        if self.window is Small {
          return (
            { ..self, home_panel: if open { Some(panel) } else { None }, },
            effects,
          )
        }
      } else {
        effects.push(FocusInspectorPaneControl)
      }
      if state != self.companion_panel {
        effects.push(StoreCompanionPanel(state))
      }
      ({ ..self, companion_panel: state, sidebar_hover: None, }, effects)
    }
    ToggleSecondarySidebar(state) => {
      let effects : Array[Effect] = []
      if self.strip is Home {
        let open = state is SecondaryShown
        let panel = HomePanel::YourSetup
        effects.push(panel.focus_control(open))
        if self.window is Small {
          return (
            { ..self, home_panel: if open { Some(panel) } else { None }, },
            effects,
          )
        }
      } else {
        effects.push(FocusSecondarySidebarControl)
      }
      if state != self.secondary_sidebar {
        effects.push(StoreSecondarySidebar(state))
      }
      ({ ..self, secondary_sidebar: state, sidebar_hover: None, }, effects)
    }
    // The control shows the diagnostics tab that the user selected last, also
    // when the drawer is open on `Problems` (design UI-3).
    ToggleDiagnostics(open) =>
      if open {
        let should_fetch = self.connection is Connected
        let tab = self.diagnostics.monitor_tab.tab()
        let fetch_activity = should_fetch && tab is ActivityMonitor
        let next_diag : DiagnosticsState = {
          ..self.diagnostics,
          open: true,
          tab,
          loading: should_fetch,
          activity_loading: fetch_activity,
        }
        let effects : Array[Effect] = if should_fetch {
          if fetch_activity {
            [Call(ReadDiagnostics), Call(ReadActivity)]
          } else {
            [Call(ReadDiagnostics)]
          }
        } else {
          []
        }
        ({ ..self, sidebar_hover: None, diagnostics: next_diag, }, effects)
      } else {
        self.close_bottom_drawer()
      }
    ToggleProblems(show) =>
      if show {
        let shown = {
          ..self,
          sidebar_hover: None,
          diagnostics: {
            ..self.diagnostics,
            open: true,
            tab: Problems,
            instance_action: NoInstanceAction,
          },
        }
        // A list that is not current, or that the UI does not have, loads now,
        // along with destination indexes (design NAV-1).
        match (shown.open_id(), shown.active_workspace_value()) {
          (Some(project_id), Some(ws)) => {
            let (m1, e1) = shown.ensure_problems(project_id, ws.id)
            let (m2, e2) = m1.ensure_problem_destinations(project_id, ws.id)
            (m2, [..e1, ..e2])
          }
          _ => (shown, [])
        }
      } else {
        self.close_bottom_drawer()
      }
    GoToNextProblem => self.go_to_problem(forward=true)
    GoToPreviousProblem => self.go_to_problem(forward=false)
    RefreshProblems => self.refresh_problems()
    OpenAgentSessions =>
      self.open_agent_sessions(return_focus_id=Some(agent_drawer_toggle_id))
    EnlistAgent => {
      if self.strip is Agents {
        return step_alone(self, AgentViewChosen(ComposerView))
      }
      let (action, target, target_label) = self.active_contextual_enlist_target()
      self.open_agent_composer(
        action~,
        target~,
        target_label~,
        return_focus_id=Some(agent_drawer_toggle_id),
      )
    }
    ToggleAgentDrawer => self.toggle_agent_drawer()
    EnlistDocument(workspace_id~, path~, label~, trigger_id~) =>
      self.open_agent_composer(
        action=AuthorDocument,
        target=Some(DocumentPath(workspace_id~, path~)),
        target_label=Some(label),
        return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
      )
    EnlistFinding(
      workspace_id~,
      document_path~,
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
      label~,
      trigger_id~,
    ) =>
      self.open_agent_composer(
        action=ResolveFindings,
        target=Some(
          FindingRef(
            workspace_id~,
            document_path~,
            document_fingerprint~,
            rule_id~,
            part_id_or_ordinal~,
            occurrence_index~,
          ),
        ),
        target_label=Some(label),
        prompt="Resolve finding \{rule_id} in \{document_path}.",
        return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
      )
    EnlistDictionary(workspace_id~, graph_id~, label~, trigger_id~) =>
      self.open_agent_composer(
        action=AuthorDataDictionary,
        target=Some(DictionaryTarget(workspace_id~, graph_id~)),
        target_label=Some(label),
        return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
      )
    EnlistRulePack(workspace_id~, pack_path~, label~, trigger_id~) =>
      match (Some(RulePackTargetPath(pack_path)) catch { _ => None }) {
        Some(clean) =>
          self.open_agent_composer(
            action=AuthorRegoRule,
            target=Some(RulePackTarget(workspace_id~, pack_path=clean.as_str())),
            target_label=Some(label),
            rule_target_choice=Some(ExistingRulePack(clean)),
            rule_target_input=Some(clean.as_str()),
            return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
          )
        None =>
          self.open_agent_composer(
            action=AuthorRegoRule,
            target=None,
            target_label=None,
            rule_target_choice=Some(CustomRulePackPath),
            rule_target_input=Some(pack_path),
            return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
          )
      }
    NewRulePackWithAgent(workspace_id~, trigger_id~) =>
      self.open_agent_composer(
        action=AuthorRegoRule,
        target=Some(
          RulePackTarget(workspace_id~, pack_path=canonical_yaml_rule_pack_path),
        ),
        target_label=Some("New rule pack (\{canonical_yaml_rule_pack_path})"),
        rule_target_choice=Some(NewYamlRulePack),
        rule_target_input=Some(canonical_yaml_rule_pack_path),
        return_focus_id=Some(trigger_id.unwrap_or(agent_drawer_toggle_id)),
      )
    SetPrimarySidebar(state) => {
      guard state != self.primary_sidebar else { (self, []) }
      (
        { ..self, primary_sidebar: state, },
        [StorePrimarySidebar(state), FocusPrimarySidebarControl(state)],
      )
    }
    SetProjectHeader(state) => {
      guard state != self.project_header else { (self, []) }
      (
        { ..self, project_header: state, },
        [StoreProjectHeader(state), FocusProjectHeaderControl],
      )
    }
    ToggleSectionReadingTime(section_reading_time) =>
      if section_reading_time == self.section_reading_time {
        (self, [])
      } else {
        (
          { ..self, section_reading_time, },
          [StoreSectionReadingTime(section_reading_time)],
        )
      }
    ToggleVoiceNarration(voice_narration) =>
      if voice_narration == self.voice_narration {
        (self, [])
      } else {
        let updated = { ..self, voice_narration, }
        if !voice_narration.is_enabled() {
          let (stopped, stop_effects) = updated.stop_narration(clear_error=true)
          let focus_effects : Array[Effect] = if stop_effects.is_empty() {
            []
          } else {
            [stopped.narration_stop_keep_focus()]
          }
          (
            stopped,
            [
              StoreVoiceNarration(voice_narration),
              ..stop_effects,
              ..focus_effects,
            ],
          )
        } else {
          (updated, [StoreVoiceNarration(voice_narration)])
        }
      }
    SignOut => self.open_dialog(ConfirmSignOut(Asking))
    StopApp => self.open_dialog(ConfirmStop)
  }
}

///|
/// Does an action that the user selected with a control or in the palette.
fn Model::choose(self : Model, action : Action) -> (Model, Array[Effect]) {
  guard action.enabled(self) else { (self, []) }
  match self.dialog {
    NoDialog => self.do_action(action)
    Palette(..) => {
      // The palette closes first, so it gives the focus back before a dialog takes it.
      // The title gets the focus last, only if the action has no better place for it.
      let closed = { ..self, dialog: NoDialog, }
      let (next, effects) = closed.do_action(action)
      (next, [HideDialog(PaletteElement), ..effects, KeepFocus])
    }
    // These dialogs are over each control.
    AddDialog(..)
    | FeedbackDialog(_)
    | ConfirmStop
    | ConfirmSignOut(_)
    | ReconnectDialog(_)
    | WorkspaceLifecycleDialog(_) => (self, [])
  }
}

///|
/// The model with the bottom drawer closed.
fn Model::close_bottom_drawer(self : Model) -> (Model, Array[Effect]) {
  (
    {
      ..self,
      diagnostics: {
        ..self.diagnostics,
        open: false,
        instance_action: NoInstanceAction,
      },
    },
    [KeepFocus],
  )
}

///|
fn is_reconnect_msg(msg : Msg) -> Bool {
  match msg {
    ReconnectOpened
    | ReconnectModeChosen(_)
    | ReconnectDigitTyped(_, _)
    | ReconnectDigitBackspace(_)
    | ReconnectDigitFocused(_)
    | ReconnectRawTyped(_)
    | ReconnectSubmitted
    | ReconnectFailed(_)
    | CloseDialog
    | DialogClosed(ReconnectElement) => true
    _ => false
  }
}

///|
fn is_diagnostics_msg(msg : Msg) -> Bool {
  match msg {
    ActionChosen(ToggleDiagnostics(_))
    | ActionChosen(ToggleProblems(_))
    | DiagnosticsLoaded(_)
    | DiagnosticsFailed(_)
    | DiagnosticRecorded(_)
    | DiagnosticsClosed
    | DiagnosticsRefreshRequested
    | DiagnosticsFilterChosen(_)
    | DiagnosticsQueryChanged(_)
    | DiagnosticsPauseToggled
    | DiagnosticsCleared
    | DiagnosticsResized(_)
    | DiagnosticsHeightReset
    | DiagnosticsMaximizeToggled
    | DiagnosticsTabChosen(_)
    | DiagnosticsTabKeyMoved(_)
    | ActivityLoaded(_)
    | ActivityPaneChosen(_)
    | ProcessesRead(_, _)
    | ProcessRefresh(_)
    | ActivityFailed(_)
    | ActivityRefreshRequested
    | StopInstancePrompted(_)
    | StopInstanceCancelled
    | StopInstanceConfirmed(_)
    | InstanceStopped(_)
    | InstanceStopFailed(_, _)
    | InstanceLaunchRequested(_)
    | InstanceLaunchLinkReady(_)
    | InstanceLaunchFailed(_, _)
    | InstanceTabBlocked(_, _)
    | InstanceLaunchLinkDismissed => true
    _ => false
  }
}

///|
fn connection_state_label(state : ConnectionState) -> String {
  match state {
    Connecting => "Connecting"
    Connected => "Connected"
    Reconnecting => "Reconnecting"
    Restarted => "Restarted"
    Stopped => "Stopped"
  }
}

///|
fn plan_view_label(view : PlanView) -> String {
  match view {
    Board => "Board"
    Intents => "Intents"
    Specs => "Specifications"
    StateMachine => "State Machine"
    Bpmn => "BPMN"
  }
}

///|
fn read_mode_label(mode : ReadMode) -> String {
  match mode {
    Structured => "Structured"
    Preview => "Preview"
    Source => "Source"
  }
}

///|
fn review_doc_label(doc : ReviewDocId) -> String {
  match doc {
    Proposal => "Proposal"
    Design => "Design"
    Spec => "Spec"
    Adr => "ADR"
    Kb => "Knowledge Base"
    Tasks => "Tasks"
  }
}

///|
fn review_tab_label(tab : ReviewTab) -> String {
  match tab {
    ConceptPeek => "Concept Peek"
    ScoreReview => "Score Review"
  }
}

///|
fn settings_tab_label(tab : SettingsTab) -> String {
  match tab {
    Workflow => "Workflow"
    Studio => "Studio"
    Adapters => "Adapters"
    Scorecards => "Scorecards"
    Attestations => "Attestations"
    FeatureFlags => "Feature Flags"
    Mounts => "Mounts"
    Appearance => "Appearance"
    Dictionary => "Data Dictionary"
    Reading => "Reading"
    Perspectives => "Perspectives"
    ClaudeCode => "Claude Code"
  }
}

///|
fn studio_diagram_label(kind : StudioDiagramKind) -> String {
  match kind {
    MermaidState => "Mermaid State"
    BpmnFlow => "BPMN Flow"
  }
}

///|
fn studio_format_label(format : StudioFormat) -> String {
  match format {
    Mermaid => "Mermaid"
    BpmnXml => "BPMN XML"
    ArtifactYaml => "Artifact YAML"
  }
}

///|
fn dialog_label(dialog : Dialog) -> String {
  match dialog {
    NoDialog => "dialog"
    AddDialog(..) => "Add project"
    FeedbackDialog(_) => "Feedback"
    ConfirmStop => "Confirm stop"
    ConfirmSignOut(_) => "Confirm sign-out"
    Palette(..) => "Command palette"
    ReconnectDialog(_) => "Reconnect"
    WorkspaceLifecycleDialog(_) => "Workspace lifecycle"
  }
}

///|
/// Appends a bounded high-signal client diagnostic entry for semantic state
/// transitions, skipping per-keystroke input messages, hover/resize chatter,
/// diagnostics self-traffic, and disabled no-op actions, and never recording
/// raw credentials or tokens.
fn record_client_diagnostic(
  before : Model,
  next : Model,
  effects : Array[Effect],
  msg : Msg,
  at~ : @app.UnixMillis? = None,
) -> Model {
  let changed = next != before || !effects.is_empty()
  guard changed else { return next }
  let rec = (
    source : @app.DiagnosticSource,
    severity : @app.DiagnosticSeverity,
    name : String,
    summary : String,
    ok : Bool,
  ) => {
    Some(
      next.diagnostics.record_client(
        source~,
        severity~,
        name~,
        summary~,
        ok~,
        at~,
      ),
    )
  }
  let diag = match msg {
    ConnectionChanged(state) =>
      if state != before.connection {
        let severity : @app.DiagnosticSeverity = match state {
          Connected | Connecting => Info
          Reconnecting => Warn
          Restarted | Stopped => Error
        }
        let label = connection_state_label(state)
        rec(
          ClientConnection,
          severity,
          "connection.\{lower_case(label)}",
          "Connection state changed to \{label}",
          !(state is (Restarted | Stopped)),
        )
      } else {
        None
      }
    ConnectionFailed(err) =>
      rec(ClientConnection, Error, "connection.failed", err, false)
    AppStopping =>
      rec(
        ClientConnection,
        Warn,
        "connection.stopping",
        "Mission Control server is stopping",
        true,
      )
    ActionChosen(SetKnowledgeView(knowledge_view)) =>
      if Action::SetKnowledgeView(knowledge_view).enabled(before) &&
        before.dialog is (NoDialog | Palette(..)) {
        rec(
          ClientAction,
          Info,
          "ui.knowledge_view",
          "Switched Knowledge view to \{knowledge_view.label()}",
          true,
        )
      } else {
        None
      }
    ActionChosen(action) =>
      if action.enabled(before) && before.dialog is (NoDialog | Palette(..)) {
        rec(
          ClientAction,
          Info,
          "action.\{action.id().key()}",
          action.title(),
          true,
        )
      } else {
        None
      }
    PaletteOpened =>
      rec(
        ClientAction,
        Info,
        "ui.palette_opened",
        "Opened command palette",
        true,
      )
    PaletteEntered(seen~) =>
      match before.dialog {
        Palette(selected=Some(selected), ..) =>
          match
            seen
            .iter()
            .find_first(action => {
              action.id() == selected && action.enabled(before)
            }) {
            Some(action) =>
              rec(
                ClientAction,
                Info,
                "action.\{action.id().key()}",
                action.title(),
                true,
              )
            None => None
          }
        _ => None
      }
    Roadmap(DeliveryTabChosen(tab)) =>
      rec(
        ClientAction,
        Info,
        "action.\{tab.id()}",
        "Switch to \{tab.label()}",
        true,
      )
    PerspectiveTabMoved(perspective) => {
      let action = Action::SetPerspective(perspective)
      rec(
        ClientAction,
        Info,
        "action.\{action.id().key()}",
        action.title(),
        true,
      )
    }
    HashChanged(route) =>
      rec(
        ClientAction,
        Info,
        "nav.route",
        "Navigated to \{route.to_hash()}",
        true,
      )
    CloseDialog | DialogClosed(_) =>
      if !(before.dialog is NoDialog) && next.dialog is NoDialog {
        rec(
          ClientAction,
          Info,
          "ui.dialog_closed",
          "Closed \{dialog_label(before.dialog)} dialog",
          true,
        )
      } else {
        None
      }
    AddSubmitted =>
      if next.dialog is AddDialog(state=Sending, ..) {
        rec(
          ClientAction,
          Info,
          "ui.add_project_submitted",
          "Submitted project path",
          true,
        )
      } else {
        None
      }
    BrowseChosen =>
      rec(
        ClientAction,
        Info,
        "ui.browse_folder",
        "Opened system folder picker",
        true,
      )
    BrowseFailed(err) =>
      rec(ClientAction, Error, "ui.browse_folder", err, false)
    StopConfirmed =>
      rec(
        ClientAction,
        Warn,
        "ui.stop_confirmed",
        "Confirmed stopping Mission Control",
        true,
      )
    SignOutFailed(_) =>
      rec(
        AuthSession,
        Error,
        "auth.sign_out_failed",
        "The server did not confirm the sign-out",
        false,
      )
    WorkspaceDialogSubmitted =>
      if next.dialog is WorkspaceLifecycleDialog(_) && !effects.is_empty() {
        rec(
          ClientAction,
          Info,
          "ui.workspace_action_submitted",
          "Submitted workspace lifecycle action",
          true,
        )
      } else {
        None
      }
    ProjectsListed(projects) =>
      rec(
        ClientAction,
        Info,
        "client.projects_loaded",
        "Loaded \{projects.length()} projects",
        true,
      )
    WorkspacesListed(_, result) => {
      let summary = match result {
        Populated(set) => "Loaded \{set.length()} workspaces"
        Empty => "Project has no workspaces"
        Unavailable(reason~, ..) =>
          match reason {
            StoreMissing => "Workspaces unavailable: repository store missing"
            BackendNotKnown(id) =>
              "Workspaces unavailable: unknown backend \{id}"
            ToolMissing => "Workspaces unavailable: VCS tool missing"
            TimedOut => "Workspaces unavailable: timed out"
            Failed(msg) => "Workspaces unavailable: \{msg}"
          }
      }
      rec(ClientAction, Info, "client.workspaces_loaded", summary, true)
    }
    SourcesListed(_, sources) =>
      rec(
        ClientAction,
        Info,
        "client.sources_loaded",
        "Loaded \{sources.sources.length()} workspace sources",
        true,
      )
    IntentListed(_, intent) =>
      rec(
        ClientAction,
        Info,
        "client.intent_loaded",
        "Loaded \{intent.items.length()} changes and \{intent.specs.length()} specs",
        true,
      )
    DictionaryListed(_, dict) =>
      rec(
        ClientAction,
        Info,
        "client.dictionary_loaded",
        "Loaded \{dict.concepts.length()} dictionary concepts",
        true,
      )
    KnowledgeListed(_, kb) =>
      rec(
        ClientAction,
        Info,
        "client.knowledge_loaded",
        "Loaded \{kb.bundles.length()} bundles and \{kb.documents.length()} knowledge documents",
        true,
      )
    UiConfigLoaded(cfg) =>
      rec(
        ClientAction,
        Info,
        "client.ui_config_loaded",
        "Loaded UI layout config (nav_panel=\{cfg.nav_panel.wire_name()}, source=\{cfg.source_kind.wire_name()})",
        true,
      )
    UiConfigSaved(scope, cfg) =>
      rec(
        ClientAction,
        Info,
        "client.ui_config_saved",
        "Saved UI layout config to \{scope.wire_name()} (nav_panel=\{cfg.nav_panel.wire_name()})",
        true,
      )
    UiConfigSaveFailed(reason) =>
      rec(
        ClientAction,
        Warn,
        "client.ui_config_save_failed",
        "Failed saving UI layout config: \{reason}",
        false,
      )
    ConfigFileSaved(_, scope, _, _) =>
      rec(
        ClientAction,
        Info,
        "client.config_file_saved",
        "Saved configuration file for \{scope.wire_name()}",
        true,
      )
    ConfigFileSaveFailed(_, reason) =>
      rec(
        ClientAction,
        Warn,
        "client.config_file_save_failed",
        "Failed saving configuration file: \{reason}",
        false,
      )
    SdlcEvaluated(_, eval) => {
      let score_text = match eval.rollup_outcome {
        Scored(score~, grade~) => "\{grade} \{format_shown_score(score)}"
        Unscored => "No score"
      }
      rec(
        ClientAction,
        Info,
        "client.sdlc_evaluated",
        "Evaluated SDLC gates (\{eval.evaluations.length()} items, \{score_text})",
        true,
      )
    }
    ProjectAdded(added, ..) =>
      rec(
        ClientAction,
        Info,
        "client.project_added",
        "Added project \{added.project.name}",
        true,
      )
    ProjectRemoved(id) =>
      rec(
        ClientAction,
        Info,
        "client.project_removed",
        "Removed project \{id}",
        true,
      )
    LiveConceptAdded(_, pref_label, _) =>
      rec(
        ClientAction,
        Info,
        "client.concept_added",
        "Added dictionary concept \{pref_label}",
        true,
      )
    CallFailed(err) => rec(ClientAction, Error, "rpc.failed", err, false)
    AddFailed(err, ..) =>
      rec(ClientAction, Error, "rpc.add_project", err, false)
    RemoveFailed(_, err) =>
      rec(ClientAction, Error, "rpc.remove_project", err, false)
    WorkspacesFailed(_, err) =>
      rec(ClientAction, Error, "rpc.list_workspaces", err, false)
    SourcesFailed(_, err) =>
      rec(ClientAction, Error, "rpc.list_workspace_sources", err, false)
    IntentFailed(_, err) =>
      rec(ClientAction, Error, "rpc.list_workspace_intent", err, false)
    DictionaryFailed(_, err) =>
      rec(ClientAction, Error, "rpc.list_workspace_dictionary", err, false)
    KnowledgeFailed(_, err) =>
      rec(ClientAction, Error, "rpc.list_workspace_knowledge", err, false)
    SdlcFailed(_, err) =>
      rec(ClientAction, Error, "rpc.evaluate_workspace_sdlc", err, false)
    SdlcDecodeFailed(_, command, err) =>
      rec(ClientAction, Error, "rpc.\{command.wire_name()}", err, false)
    LiveConceptAddFailed(err) =>
      rec(ClientAction, Error, "rpc.add_dictionary_concept", err, false)
    DiagnosticsFailed(err) =>
      rec(ClientAction, Error, "rpc.list_diagnostics", err, false)
    ProblemsFailed(_, _, err) =>
      rec(ClientAction, Error, "rpc.list_workspace_problems", err, false)
    WorkspaceMutated(_, mutation) =>
      rec(
        ClientAction,
        Info,
        "workspace.\{mutation.action}",
        mutation.detail,
        true,
      )
    WorkspaceMutationFailed(_, err) =>
      rec(ClientAction, Error, "rpc.workspace_lifecycle", err, false)
    ReconnectOpened =>
      rec(
        AuthSession,
        Info,
        "auth.reconnect_opened",
        "Opened reconnect dialog",
        true,
      )
    ReconnectSubmitted =>
      rec(
        AuthSession,
        Info,
        "auth.reconnect_submitted",
        "Submitted reconnect credentials",
        true,
      )
    ReconnectFailed(_) =>
      rec(
        AuthSession,
        Error,
        "auth.reconnect_failed",
        "Reconnect credentials were rejected",
        false,
      )
    LiveIntentSelected(item_id) =>
      rec(
        ClientAction,
        Info,
        "ui.select_intent",
        "Selected change \{item_id}",
        true,
      )
    LiveIntentOpened(item_id, _) =>
      rec(
        ClientAction,
        Info,
        "ui.open_live_inspector",
        "Opened change inspector for \{item_id}",
        true,
      )
    FocusWorkflowStage(_)
    | WorkflowOpened(_)
    | ProcessViewChosen(_)
    | WorkflowDiagramChosen(_)
    | StageDismissed
    | WorkflowZoomChanged(_) => None
    PlanStageChosen(stage) =>
      rec(
        ClientAction,
        Info,
        "ui.workflow_stage",
        "Selected stage \{stage} in the workflow diagram",
        true,
      )
    CloseLiveInspector =>
      rec(
        ClientAction,
        Info,
        "ui.close_live_inspector",
        "Closed change inspector",
        true,
      )
    InspectorDockToggled =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_inspector_dock",
        if before.inspector_dock is Pinned {
          "Unpinned inspector to floating sheet"
        } else {
          "Pinned inspector to secondary sidebar"
        },
        true,
      )
    LivePacketOpened(item_id, doc_idx) =>
      rec(
        ClientAction,
        Info,
        "ui.open_live_packet",
        "Opened Review packet for \{item_id} (doc #\{doc_idx + 1})",
        true,
      )
    LiveDocSelected(doc_idx) =>
      rec(
        ClientAction,
        Info,
        "ui.select_live_doc",
        "Selected Review document #\{doc_idx + 1}",
        true,
      )
    LiveSpecOpened(doc_idx) =>
      rec(
        ClientAction,
        Info,
        "ui.open_current_spec",
        "Opened current specification #\{doc_idx + 1}",
        true,
      )
    ReviewChangePickerToggled =>
      rec(
        ClientAction,
        Info,
        "ui.review_change_picker",
        if next.review_change_picker_open {
          "Opened Review change picker"
        } else {
          "Closed Review change picker"
        },
        true,
      )
    PlanViewChosen(plan_view) =>
      rec(
        ClientAction,
        Info,
        "ui.plan_view",
        "Switched Plan view to \{plan_view_label(plan_view)}",
        true,
      )
    ReadModeChosen(read_mode) =>
      rec(
        ClientAction,
        Info,
        "ui.review_mode",
        "Switched Review mode to \{read_mode_label(read_mode)}",
        true,
      )
    ReviewDocChosen(review_doc) =>
      rec(
        ClientAction,
        Info,
        "ui.review_doc",
        "Selected Review document \{review_doc_label(review_doc)}",
        true,
      )
    LiveConceptSelected(iri) =>
      rec(
        ClientAction,
        Info,
        "ui.select_concept",
        "Selected dictionary concept \{iri}",
        true,
      )
    LiveDictGraphSelected(graph_id) =>
      rec(
        ClientAction,
        Info,
        "ui.filter_dict_graph",
        match graph_id {
          Some(id) => "Filtered Data Dictionary graph to \{id}"
          None => "Cleared Data Dictionary graph filter"
        },
        true,
      )
    DictGraphChosen(graph) =>
      rec(
        ClientAction,
        Info,
        "ui.dict_graph",
        "Filtered Data Dictionary to \{graph.label()}",
        true,
      )
    DictFormatChosen(format) =>
      rec(
        ClientAction,
        Info,
        "ui.dict_format",
        "Switched Data Dictionary format to \{format.label()}",
        true,
      )
    DictConceptSubmitted =>
      if next.dict_draft_error is None {
        rec(
          ClientAction,
          Info,
          "ui.dict_concept_submitted",
          "Submitted local dictionary concept",
          true,
        )
      } else {
        None
      }
    TermAuditResolved(_) =>
      rec(
        ClientAction,
        Info,
        "ui.term_audit_resolved",
        "Resolved prose term audit item",
        true,
      )
    OpenConceptInDictionary(_) =>
      rec(
        ClientAction,
        Info,
        "ui.open_concept",
        "Opened concept in Data Dictionary",
        true,
      )
    OpenBacklinkInReview(_, doc) =>
      rec(
        ClientAction,
        Info,
        "ui.open_backlink",
        "Opened \{review_doc_label(doc)} backlink in Review",
        true,
      )
    KbSourceChosen(source) =>
      rec(
        ClientAction,
        Info,
        "ui.kb_source",
        "Filtered Knowledge Base source to \{source.label()}",
        true,
      )
    KbDocChosen(_) =>
      rec(
        ClientAction,
        Info,
        "ui.kb_doc",
        "Selected Knowledge Base document",
        true,
      )
    KbReadModeChosen(mode) =>
      rec(
        ClientAction,
        Info,
        "ui.kb_read_mode",
        "Switched Knowledge Base mode to \{mode.label()}",
        true,
      )
    ToggleDocRead(doc) =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_doc_read",
        "Toggled read marker on \{review_doc_label(doc)}",
        true,
      )
    ReviewTabChosen(tab) =>
      rec(
        ClientAction,
        Info,
        "ui.review_companion_tab",
        "Switched Review companion to \{review_tab_label(tab)}",
        true,
      )
    ConceptSelected(_) =>
      rec(
        ClientAction,
        Info,
        "ui.select_concept",
        "Selected dictionary concept",
        true,
      )
    NormalizeDeprecatedTerm =>
      rec(
        ClientAction,
        Info,
        "ui.normalize_term",
        "Normalized deprecated term",
        true,
      )
    ReviewApproved =>
      rec(
        ClientAction,
        Info,
        "ui.review_approved",
        "Approved Review packet",
        true,
      )
    ReviewRequestedChanges =>
      rec(
        ClientAction,
        Info,
        "ui.review_changes_requested",
        "Requested changes on Review packet",
        true,
      )
    ItemSelected(_) =>
      rec(
        ClientAction,
        Info,
        "ui.open_inspector",
        "Opened workflow gate inspector",
        true,
      )
    CloseInspector =>
      rec(
        ClientAction,
        Info,
        "ui.close_inspector",
        "Closed workflow gate inspector",
        true,
      )
    ResolveOpenGates(_) =>
      rec(
        ClientAction,
        Info,
        "ui.resolve_gates",
        "Resolved open workflow gates",
        true,
      )
    AdvanceWorkflowItem(_) =>
      rec(ClientAction, Info, "ui.advance_item", "Advanced workflow item", true)
    SendBackWorkflowItem(_) =>
      rec(
        ClientAction,
        Info,
        "ui.send_back_item",
        "Sent workflow item back",
        true,
      )
    OpenSettingsTab(tab) =>
      rec(
        ClientAction,
        Info,
        "ui.open_settings",
        "Opened Settings (\{settings_tab_label(tab)})",
        true,
      )
    SettingsTabChosen(tab) =>
      rec(
        ClientAction,
        Info,
        "ui.settings_tab",
        "Switched Settings tab to \{settings_tab_label(tab)}",
        true,
      )
    CloseSettings =>
      rec(ClientAction, Info, "ui.close_settings", "Closed Settings", true)
    AppearanceCycled =>
      rec(
        ClientAction,
        Info,
        "ui.appearance",
        "Changed appearance to \{next.appearance.label()}",
        true,
      )
    AppearanceChosen(appearance) =>
      rec(
        ClientAction,
        Info,
        "ui.appearance",
        "Changed appearance to \{appearance.label()}",
        true,
      )
    ContrastChosen(contrast) =>
      rec(
        ClientAction,
        Info,
        "ui.contrast",
        "Changed contrast to \{contrast.label()}",
        true,
      )
    ColorSchemeChosen(scheme) =>
      rec(
        ClientAction,
        Info,
        "ui.color_scheme",
        "Changed color scheme to \{scheme.label()}",
        true,
      )
    WordWrapToggled | WordWrapChosen(_) =>
      rec(
        ClientAction,
        Info,
        "ui.word_wrap",
        "Changed code word wrap to \{next.word_wrap.label()}",
        true,
      )
    SpeechChunkFailed(_, _, err) =>
      if before.narration.is_active() &&
        next.narration.playback.is_stopped() &&
        next.narration.last_error == Some(err) {
        rec(
          ClientAction,
          Warn,
          "ui.voice_narration_error",
          "Voice narration error: \{err.message()}",
          false,
        )
      } else {
        None
      }
    BrandMarkChosen(_) =>
      rec(ClientAction, Info, "ui.brand_mark", "Updated brand mark", true)
    BrandImageSelected(_) =>
      if next.brand_error is None {
        rec(
          ClientAction,
          Info,
          "ui.brand_image",
          "Updated custom brand image",
          true,
        )
      } else {
        None
      }
    BrandReset =>
      rec(
        ClientAction,
        Info,
        "ui.brand_reset",
        "Reset brand identity to defaults",
        true,
      )
    PresetChosen(preset) =>
      rec(
        ClientAction,
        Info,
        "ui.workflow_preset",
        "Selected workflow preset \{preset.id()}",
        true,
      )
    MinScorecardChosen(score) =>
      rec(
        ClientAction,
        Info,
        "ui.min_scorecard",
        "Set Verify Gate minimum scorecard to \{score.value()}",
        true,
      )
    ToggleSecurityGate =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_security_gate",
        "Toggled Security Gate stage",
        true,
      )
    StudioDiagramChosen(kind) =>
      rec(
        ClientAction,
        Info,
        "ui.studio_diagram",
        "Switched Workflow Studio diagram to \{studio_diagram_label(kind)}",
        true,
      )
    StudioFormatChosen(format) =>
      rec(
        ClientAction,
        Info,
        "ui.studio_format",
        "Switched Workflow Studio source to \{studio_format_label(format)}",
        true,
      )
    StudioStageChosen(_) =>
      rec(
        ClientAction,
        Info,
        "ui.studio_stage",
        "Selected Workflow Studio stage",
        true,
      )
    StudioExtraInputToggled(_, _) =>
      rec(
        ClientAction,
        Info,
        "ui.studio_stage_input",
        "Toggled Workflow Studio stage input",
        true,
      )
    ProjectTreeToggled(_) =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_project_tree",
        "Toggled project workspace list",
        true,
      )
    SecondarySidebarSet(sidebar) =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_secondary_sidebar",
        "Set secondary sidebar: \{sidebar.stored()}",
        true,
      )
    SecondaryPanelChosen(panel) =>
      rec(
        ClientAction,
        Info,
        "ui.choose_secondary_panel",
        "Opened secondary sidebar panel: \{panel.stored()}",
        true,
      )
    CompanionPanelToggled =>
      rec(
        ClientAction,
        Info,
        "ui.toggle_companion_panel",
        "Toggled companion panel",
        true,
      )
    DiagramOverlayOpened(_) =>
      rec(
        ClientAction,
        Info,
        "ui.diagram_overlay_opened",
        "Opened diagram lightbox",
        true,
      )
    DiagramOverlayClosed =>
      rec(
        ClientAction,
        Info,
        "ui.diagram_overlay_closed",
        "Closed diagram lightbox",
        true,
      )
    DiagramZoomChanged(_, zoom) =>
      rec(
        ClientAction,
        Info,
        "ui.diagram_zoom",
        "Changed diagram zoom to \{zoom.label()}",
        true,
      )
    CopyCodeRequested(_, _) =>
      rec(
        ClientAction,
        Info,
        "ui.copy_code",
        "Copied snippet to clipboard",
        true,
      )
    NoticeDismissed =>
      rec(ClientAction, Info, "ui.notice_dismissed", "Dismissed notice", true)
    _ => None
  }
  match diag {
    Some(diagnostics) => { ..next, diagnostics, }
    None => next
  }
}

///|
/// The model after a message, and what the step asks of the server and the page.
pub fn step(
  model : Model,
  msg : Msg,
  now~ : @app.UnixMillis? = None,
) -> (Model, ReadOnlyArray[Effect]) {
  guard !model.is_over() || is_reconnect_msg(msg) || is_diagnostics_msg(msg) else {
    (model, [])
  }
  match msg {
    ScopedReply(epoch, reply) =>
      if model.read_epoch == epoch {
        return step(model, reply, now~)
      } else {
        return (model, [])
      }
    ActivityReply(epoch, reply) =>
      if model.run_epoch == epoch {
        return step(model, reply, now~)
      } else {
        return (model, [])
      }
    _ => ()
  }
  if msg is (ProcessRefresh(_) | ProcessesRead(_, _)) {
    let (next, effects) = model.process_message(msg)
    return (next, ReadOnlyArray::from_array(effects))
  }
  let (next, effects) = step_alone(model, msg, now~)
  let next = if next.home_panel is Some(panel) &&
    (
      next.window is Wide ||
      !panel.available(next) ||
      next.home_view != model.home_view ||
      next.discovery != model.discovery ||
      (model.repository is None && next.repository is Some(_))
    ) {
    { ..next, home_panel: None, }
  } else {
    next
  }
  // Repository review is read-only. Entering it from a perspective must
  // not trigger the usual Home reads, which can reconcile registrations.
  if msg is RepositoryChanged(Cancel) ||
    (msg is RepositoryChanged(_) && next.repository is Some(_)) {
    return (next, ReadOnlyArray::from_array(effects))
  }
  // Keep the review in place until the server reports completion or recovery.
  if model.repository is Some({ phase: Applying, .. }) &&
    !(msg is RepositoryChanged(Reply(_, _))) &&
    next.connection is Connected &&
    (
      next.strip != model.strip ||
      next.home_view != model.home_view ||
      next.open_place != model.open_place ||
      next.settings != model.settings
    ) {
    return (model, [])
  }
  let next = next.reconcile_repository(model)
  let (next, effects) = next.sync_issue_plan(model, msg, effects)
  let next = if model.settings is Closed &&
    next.settings is Open(_) &&
    model.setup.panel.visible() {
    { ..next, setup: { ..next.setup, panel: next.setup.panel.restart(), }, }
  } else {
    next
  }
  let next = if model.setup.panel.visible() &&
    (
      !(next.strip is Home && next.home_view is Setup) ||
      !(next.connection is Connected) ||
      next.open_id() != model.open_id() ||
      next.active_workspace_id() != model.active_workspace_id()
    ) {
    { ..next, setup: { ..next.setup, panel: Closed, }, }
  } else {
    next
  }
  let (next, effects) = if model.setup.draft.github.active() &&
    (
      !(next.strip is Home &&
      next.home_view is Setup &&
      next.setup.screen is Some(Profile)) ||
      msg
      is SetupChanged(
        Go(_)
        | Begin(_)
        | Account(_)
        | Resume
        | Close
        | Checklist
        | Save(_, _),
      ) ||
      next.is_over()
    ) {
    let draft = {
      ..next.setup.draft,
      github: Methods,
      reading: None,
      source_read: None,
      remember: false,
      phase: Start,
    }
    (
      { ..next, setup: { ..next.setup, draft, }, },
      [Call(GitHub(model.setup.epoch, Cancel)), ..effects],
    )
  } else {
    (next, effects)
  }
  let next = if next.main_surface is WorkspaceSource(req, _) &&
    next.active_workspace_ref() != Some(req.workspace) {
    { ..next, main_surface: PerspectiveSurface, }
  } else {
    next
  }
  let (next, effects) = match next.main_surface {
    ResolvingDocument(ws, _) if next.active_workspace_ref() != Some(ws) ||
      !(next.connection is Connected) =>
      ({ ..next, main_surface: PerspectiveSurface, }, effects)
    ResolvingDocument(ws, problem) if !next.destinations_loading(ws.workspace) => {
      let (opened, more) = next.open_resolved_problem(problem)
      (opened, [..effects, ..more])
    }
    _ => (next, effects)
  }
  let (next, effects) = next.sync_agent_workspace(model, effects)
  let effects = sync_hash(model, next, msg, effects)
  // Another open project, or another workspace that the user opens, clears the run
  // that the user selected in Delivery. The first workspace of a project that
  // loads does not.
  let place_changed = next.open_id() != model.open_id() ||
    (
      model.active_workspace_id() is Some(_) &&
      next.active_workspace_id() != model.active_workspace_id()
    )
  let next = if place_changed {
    {
      ..next,
      selected_run: if next.selected_run == model.selected_run {
        None
      } else {
        next.selected_run
      },
      stage_inspection: FollowWork,
      workflow_origin: None,
    }
  } else {
    next
  }
  let project_changed = next.open_id() != model.open_id()
  let (next, gov_switch_effects) = if project_changed {
    let cleared = { ..next, governance: next.governance.for_other_project(), }
    match (cleared.settings, cleared.open_id()) {
      (Open(Attestations), Some(_)) => cleared.ensure_governance_attestations()
      (Open(FeatureFlags), Some(_)) => cleared.ensure_governance_flags()
      _ => (cleared, [])
    }
  } else {
    (next, [])
  }
  let effects = [..effects, ..gov_switch_effects]
  // The selection and the collapsed groups of the `Problems` tab are of the
  // workspace in view.
  let next = if place_changed {
    { ..next, problems: next.problems.for_other_workspace(), }
  } else {
    next
  }
  // The browser keeps the drawer when its open state, its tab or its docked
  // height changes (design UI-6 of `add-problems-panel`).
  let effects = if next.diagnostics.prefs() != model.diagnostics.prefs() {
    [..effects, StoreBottomPanel(next.diagnostics.prefs())]
  } else {
    effects
  }
  let (next, studio) = next.resume_setup_studio()
  let (next, demand) = next.sync_workspace_reads(model, msg, place_changed)
  let next = if next.ledger_repair.screen is Some(_) &&
    !next.delivery_planning() {
    { ..next, ledger_repair: { ..next.ledger_repair, screen: None, }, }
  } else {
    next
  }
  let (next, planning) = next.sync_delivery_plans(model, msg)
  let (next, ledger_checks) = next.sync_ledger_checks(model, msg)
  let effects = [..effects, ..studio, ..demand, ..planning, ..ledger_checks]
  let (next, run_effects) = next.sync_runs(before=model, msg)
  let next = next.reconcile_today_selection(msg)
  let (next, review_focus) = next.reconcile_home_review(msg)
  let effects = [..effects, ..run_effects, ..review_focus]
  let (next, review_effects) = next.sync_review_files()
  let next = next.sync_preview_drafts(model).reconcile_open_resource_view()
  let (next, scorecard_effects) = next.reconcile_open_scorecard()
  let (next, speech_effects) = next.sync_narration_after_step(before=model)
  let (next, focus_effects) = match next.focus_mode {
    Reading(_) if !next.can_read() => next.change_focus(Leave)
    _ => (next, [])
  }
  let (next, text_effects) = next.ensure_open_document_text()
  let (next, workbench_effects) = next.sync_workbench(model, msg)
  let next = if next.process_view is Improvements &&
    next.improvements.project is None {
    { ..next, process_view: Automation, }
  } else {
    next
  }
  let (next, automation_effects) = next.sync_automation(model, msg)
  let (next, rule_plan_effects) = next.sync_rule_plan_after_step()
  let effects = [
    ..effects, ..scorecard_effects, ..speech_effects, ..focus_effects, ..text_effects,
    ..review_effects, ..rule_plan_effects, ..automation_effects, ..workbench_effects,
  ]
  let (next, extra) = if msg is ConnectionChanged(Connected) &&
    next.strip is Home &&
    model.setup.epoch > 0 {
    // A reconnect refreshes the exact checklist context, independent of
    // the Today filter. Never restart a private Account operation.
    next.read_setup(
      model.setup.place,
      page=if model.setup.account_view { None } else { model.setup.screen },
    )
  } else if (
      msg is ConnectionChanged(Connected) ||
      next.open_id() != model.open_id() ||
      (
        next.active_workspace_id() != model.active_workspace_id() &&
        !(msg is WorkspacesListed(_, _)) &&
        !(msg is WorkspacesChanged(_))
      ) ||
      (next.strip is Home && !(model.strip is Home)) ||
      (next.strip is People && !(model.strip is People)) ||
      (next.strip is Products && !(model.strip is Products)) ||
      (
        next.strip is Products &&
        msg
        is (ProductsRefreshRequested | ProductMutationReplied(_, Applied(..)))
      )
    ) &&
    next.connection is Connected &&
    !(msg is SetupChanged(_)) &&
    !(msg is ActionChosen(SetHomePersona(_))) {
    next.read_setup(
      if next.strip is Home {
        next.setup_place(next.today_project)
      } else {
        next.open_place
      },
    )
  } else if next.strip is Home &&
    next.connection is Connected &&
    (
      (
        next.today_project != model.today_project &&
        msg is (TodayProjectChosen(_) | ProjectsListed(_))
      ) ||
      (
        msg is ProjectsListed(_) &&
        model.setup.place.project() is Some(id) &&
        model.find(id) is Some(_) &&
        next.find(id) is None
      )
    ) {
    next.read_setup(next.setup_place(next.today_project))
  } else {
    (next, [])
  }
  // End the provider turn on Cancel, Escape and navigation. A reply after
  // cancellation cannot reach an Asking panel with this epoch again.
  let effects = if model.setup.panel is Asking(review) &&
    !(next.setup.panel is Asking(_)) &&
    !(msg is SetupChanged(Assist(Reply(_, _)))) &&
    next.connection is Connected {
    let report = review.offer.report
    [
      Call(
        AssistSetup(model.setup.epoch, {
          project: report.project.map(p => p.id),
          workspace: report.workspace.map(w => w.id),
          action: CancelSetupAssist(review.offer.stamp),
        }),
      ),
      ..effects,
      ..extra,
    ]
  } else {
    [..effects, ..extra]
  }
  let next = record_client_diagnostic(model, next, effects, msg, at=now)
  let (next, samples) = next.sync_process_watch(msg)
  let effects = [..effects, ..samples]
  let (next, show) = next.keep_selection(before=model)
  (next, ReadOnlyArray::from_array([..effects, ..show]))
}

///|
/// The effects of a step, with an address that follows `Model::route`: while Home
/// is selected the address stays `#/home`, and a change of the strip alone pushes
/// the new address (design UI-3). The address of a `HashChanged` is already there.
fn sync_hash(
  before : Model,
  next : Model,
  msg : Msg,
  effects : Array[Effect],
) -> Array[Effect] {
  let shown = next.route()
  let synced : Array[Effect] = []
  let mut has_hash = false
  for effect in effects {
    match effect {
      PushHash(_) if next.strip is Home => {
        has_hash = true
        if shown != before.route() {
          synced.push(PushHash(shown))
        }
      }
      ReplaceHash(_) if next.strip is Home => {
        has_hash = true
        synced.push(ReplaceHash(shown))
      }
      PushHash(_) | ReplaceHash(_) => {
        has_hash = true
        synced.push(effect)
      }
      _ => synced.push(effect)
    }
  }
  if !has_hash &&
    !(msg is HashChanged(_)) &&
    before.strip != next.strip &&
    shown != before.route() {
    synced.push(PushHash(shown))
  }
  synced
}

///|
/// The step without its result for the selection in the palette.
fn step_alone(
  model : Model,
  msg : Msg,
  now~ : @app.UnixMillis? = None,
) -> (Model, Array[Effect]) {
  match msg {
    FocusChanged(action) => model.change_focus(action)
    Automation(action) => model.automation_step(action)
    Governance(gmsg) => step_governance(model, gmsg)
    Improvements(action) => model.workbench_step(action)
    SetupChanged(event) => model.setup_event(event)
    RepositoryChanged(event) => model.repository_step(event)
    ScopedReply(_, _)
    | ActivityReply(_, _)
    | ProcessesRead(_, _)
    | ProcessRefresh(_) => (model, [])
    DiscoverActivity(id) if !(model.strip is Home) =>
      ({ ..model, discovery: Some(id), selected_run: None, }, [])
    ReturnToTracked if !(model.strip is Home) =>
      ({ ..model, discovery: None, selected_run: None, }, [])
    DiscoverActivity(id) => {
      guard !model.home_scope_locked() &&
        !(model.home_view is Setup && model.setup_project_locked()) else {
        return (model, [])
      }
      (
        { ..model, home_view: Today, discovery: Some(id), selected_run: None, },
        [Focus(HomeSubTab(Today))],
      )
    }
    ReturnToTracked =>
      (
        { ..model, discovery: None, selected_run: None, },
        [Focus(HomeSubTab(Today))],
      )
    TrackedListed(id, runs) =>
      (
        model.with_runs_load(
          id,
          Received({ runs, at: now.unwrap_or(@app.UnixMillis::zero()), }),
        ),
        [],
      )
    ConnectionChanged(Connected) => {
      let (base, close_effects) = match model.dialog {
        ReconnectDialog(_) => model.close_dialog()
        _ => (model, [])
      }
      let fetch_activity = base.diagnostics.open &&
        base.diagnostics.tab is ActivityMonitor
      let next = {
        ..base,
        connection: Connected,
        diagnostics: if base.diagnostics.shows_monitor() {
          {
            ..base.diagnostics,
            loading: true,
            server_entries: [],
            activity_loading: fetch_activity,
            activity_error: if fetch_activity {
              None
            } else {
              base.diagnostics.activity_error
            },
          }
        } else {
          { ..base.diagnostics, server_entries: [], }
        },
      }
      let (next, ws_effects) = match next.open_id() {
        Some(id) => next.ensure_workspaces(id, force=true)
        None => (next, [])
      }
      let (next, src_effects) = next.ensure_active_sources(force=true)
      let (next, ui_effects) = if next.active_workspace_ref() is None {
        next.ensure_ui_config(workspace=None, force=true)
      } else {
        (next, [])
      }
      let diag_effects : Array[Effect] = if next.diagnostics.shows_monitor() {
        if fetch_activity {
          [Call(ReadDiagnostics), Call(ReadActivity)]
        } else {
          [Call(ReadDiagnostics)]
        }
      } else {
        []
      }
      let (next, agent_effects) = next.reconcile_agents_on_connect()
      let (next, assist_effects) = next.reconcile_form_assist_on_connect()
      let (next, profile_effects) = next.ensure_profiles()
      (
        next,
        [
          ..close_effects,
          Call(ReadInfo),
          Call(ReadProjects),
          ..ui_effects,
          ..ws_effects,
          ..src_effects,
          ..diag_effects,
          ..agent_effects,
          ..assist_effects,
          ..profile_effects,
        ],
      )
    }
    ConnectionChanged(Restarted | Stopped as state) => model.end(state)
    ConnectionChanged(Connecting | Reconnecting as connection) => {
      let cleared = model.clear_in_flight_loads()
      (
        {
          ..cleared,
          connection,
          products_authoring: cleared.products_authoring.on_transport_disconnected(),
        },
        [],
      )
    }
    ConnectionFailed(text) => ({ ..model, notice: Some(text), }, [])
    AppStopping => {
      let (model, effects) = model.end(Stopped)
      (model, [EndConnection, ..effects])
    }
    InfoRead(info) => ({ ..model, info: Some(info), }, [])
    ProfilesListed(profiles) => ({ ..model, profiles: Ready(profiles), }, [])
    // The account item waits for the next connection. A failure has no notice,
    // because the profiles are a placeholder (design ACC-1).
    ProfilesFailed(text) => ({ ..model, profiles: Failed(text), }, [])
    ProfileChosen(id) => model.choose_profile(id)
    AccountMenuChanged(open) => ({ ..model, account_menu_open: open, }, [])
    RunsListed(project, runs) =>
      (
        model.receive_runs(
          project,
          runs,
          at=now.unwrap_or(@app.UnixMillis::zero()),
        ),
        [],
      )
    // A failed call, such as an older server that has no `list_runs`, shows as
    // runs that are unavailable.
    RunsFailed(project, text) =>
      (
        model.receive_runs(
          project,
          Unavailable(text),
          at=now.unwrap_or(@app.UnixMillis::zero()),
        ),
        [],
      )
    // The refresh is in `sync_runs`, after each step.
    HomeRefreshDue => (model, [])
    PageVisibilityChanged(visibility) =>
      ({ ..model, page_visibility: visibility, }, [])
    RunSelected(key) => model.select_run(key)
    RunShown(project, key) => model.show_run(project, key)
    SetParkedFolder(state) => model.set_parked_folder(state)
    ProjectsListed(projects) => {
      let history = model.history.retain_projects(projects)
      let mockups = model.mockups.filter(pair => {
        projects.iter().any(project => project.id == pair.0)
      })
      let workspaces = model.workspaces.filter(pair => {
        projects.iter().any(project => project.id == pair.0)
      })
      let sources = prune_removed_sources(
        model.workspaces,
        workspaces,
        model.sources,
      )
      let collapsed_projects = model.collapsed_projects.filter(id => {
        projects.iter().any(project => project.id == id)
      })
      let next = {
        ..model,
        projects: Some(projects),
        today_project: model.today_project.filter(id => {
          projects.iter().any(p => p.id == id)
        }),
        history,
        mockups,
        workspaces,
        sources,
        collapsed_projects,
      }
      let (next, ws_effects) = match next.open_id() {
        Some(id) => next.ensure_workspaces(id)
        None => (next, [])
      }
      let effects : Array[Effect] = ws_effects
      if model.loses_control(next) {
        effects.push(KeepFocus)
      }
      (next, effects)
    }
    WorkspacesListed(project, result) => {
      let (next, calls) = model.apply_workspaces(project, result)
      if next.open_id() == Some(project) &&
        next.open_project() is Some(p) &&
        p.backend == @app.BackendId::git() &&
        p.registration is Some({ pending: true, .. }) {
        calls.push(Call(ReadChoices(0L, { project, source: Saved, })))
      }
      (next, calls)
    }
    WorkspacesChanged({ project, workspaces, }) =>
      model.apply_workspaces(project, workspaces)
    WorkspacesFailed(project, message) =>
      if model.connection is Connected && model.find(project) is Some(_) {
        (model.with_workspace_load(project, Failed(message)), [])
      } else {
        (model, [])
      }
    SourcesListed(workspace, sources) =>
      (model.with_sources_load(workspace, Ready(sources)), [])
    SourcesFailed(workspace, message) =>
      if model.connection is Connected {
        (model.with_sources_load(workspace, Failed(message)), [])
      } else {
        (model, [])
      }
    IntentListed(workspace, intent) => {
      let next = model.with_intent_load(workspace, Ready(intent))
      let comments = next.comments.without_texts((key, _) => {
        key.workspace == workspace
      })
      let resource_views = {
        ..next.resource_views.without_loads((key, _) => {
          key.workspace == workspace
        }),
        retried_key: match next.resource_views.retried_key {
          Some(k) if k.workspace == workspace => None
          other => other
        },
      }
      let scorecards = next.scorecards.without_workspace(workspace)
      let review_files = match next.review_files.load {
        Unavailable(_) if next.active_workspace_value() is Some(ws) &&
          ws.id == workspace => next.review_files.clear()
        _ => next.review_files
      }
      ({ ..next, comments, resource_views, scorecards, review_files, }, [])
    }
    IntentFailed(workspace, message) =>
      if model.connection is Connected {
        (model.with_intent_load(workspace, Failed(message)), [])
      } else {
        (model, [])
      }
    LiveIntentSelected(item_id) =>
      (
        {
          ..model,
          selected_live_intent: Some(item_id),
          stage_inspection: FollowWork,
          live_review_target: ActiveChangePacket,
          review_surface: ReviewReader,
          selected_live_doc: 0,
          review_change_picker_open: false,
          review_change_query: "",
          sidebar_hover: None,
        },
        [],
      )
    WorkflowOpened(stage) => {
      let next = model.open_workflow_view(model.workflow_diagram)
      let inspection : StageInspection = match stage {
        Some(id) => Inspect(id)
        None => FollowWork
      }
      (
        { ..next, workflow_origin: stage, stage_inspection: inspection, },
        [FocusElementId("mc-process-workflow")],
      )
    }
    ProcessViewChosen(view) => {
      guard model.strip is Process else { return (model, []) }
      if view is Improvements && model.improvements.project is None {
        return (model, [])
      }
      (model.show_process(view), [])
    }
    WorkflowDiagramChosen(diagram) =>
      ({ ..model, workflow_diagram: diagram, }, [])
    WorkflowZoomChanged(zoom) => {
      let zoom = @diagrams.ZoomPercent::clamped(
        zoom.value().clamp(min=75, max=175),
      )
      let effects = match model.inspected_stage() {
        Some(id) => [ShowElement(stage_trigger_id(id))]
        None => []
      }
      ({ ..model, workflow_zoom: zoom, }, effects)
    }
    FocusWorkflowStage(id) => (model, [FocusElementId(stage_trigger_id(id))])
    StageDismissed => model.dismiss_stage()
    PlanStageChosen(stage) => {
      if model.inspected_stage() == Some(stage) {
        return model.dismiss_stage()
      }
      ({ ..model, stage_inspection: Inspect(stage), }, [])
    }
    LiveIntentOpened(item_id, trigger_id) =>
      (
        {
          ..model,
          selected_live_intent: Some(item_id),
          stage_inspection: FollowWork,
          live_inspector: LiveInspectorOpen(
            item_id~,
            trigger=LiveItemTrigger(trigger_id),
          ),
          live_review_target: ActiveChangePacket,
          selected_live_doc: 0,
          review_change_picker_open: false,
          review_change_query: "",
        },
        [],
      )
    CloseLiveInspector =>
      match model.live_inspector {
        LiveInspectorClosed => (model, [])
        LiveInspectorOpen(trigger~, ..) =>
          ({ ..model, live_inspector: LiveInspectorClosed, }, [Focus(trigger)])
      }
    InspectorDockToggled => {
      let inspector_dock : InspectorDock = match model.inspector_dock {
        Floating => Pinned
        Pinned => Floating
      }
      ({ ..model, inspector_dock, }, [])
    }
    LivePacketOpened(item_id, doc_idx) => {
      let moved = model.with_perspective(Review)
      let history = if model.perspective != Review {
        model.history.push(moved.nav_target())
      } else {
        model.history
      }
      (
        {
          ..moved,
          selected_live_intent: Some(item_id),
          stage_inspection: FollowWork,
          live_review_target: ActiveChangePacket,
          review_surface: ReviewReader,
          selected_live_doc: doc_idx,
          live_inspector: LiveInspectorClosed,
          review_change_picker_open: false,
          review_change_query: "",
          settings: Closed,
          history,
        },
        [],
      )
    }
    LiveDocSelected(doc_idx) =>
      (
        {
          ..model,
          review_surface: ReviewReader,
          selected_live_doc: doc_idx,
          sidebar_hover: None,
        },
        [],
      )
    LiveSpecOpened(doc_idx) => {
      let moved = model.with_perspective(Review)
      let history = if model.perspective != Review {
        model.history.push(moved.nav_target())
      } else {
        model.history
      }
      (
        {
          ..moved,
          live_review_target: CurrentSpecifications,
          review_surface: ReviewReader,
          selected_live_doc: doc_idx,
          live_inspector: LiveInspectorClosed,
          review_change_picker_open: false,
          review_change_query: "",
          settings: Closed,
          history,
        },
        [],
      )
    }
    ReviewChangePickerToggled =>
      (
        {
          ..model,
          review_change_picker_open: !model.review_change_picker_open,
          review_change_query: if model.review_change_picker_open {
            ""
          } else {
            model.review_change_query
          },
        },
        [],
      )
    ReviewChangeQueryTyped(query) =>
      ({ ..model, review_change_query: query, }, [])
    ReviewSurfaceChosen(review_surface) =>
      match (review_surface, model.open_id(), model.active_workspace_id()) {
        (ReviewDecision, Some(project_id), Some(ws_id)) =>
          model.open_delivery_checks(project_id, ws_id)
        _ => ({ ..model, review_surface, sidebar_hover: None, }, [])
      }
    ReviewLandingQueryChanged(review_landing_query) =>
      ({ ..model, review_landing_query, }, [])
    ReviewLandingDomainSelected(review_landing_domain) =>
      ({ ..model, review_landing_domain, }, [])
    DictionaryListed(workspace, dict) =>
      (model.with_dictionary_load(workspace, Ready(dict)), [])
    DictionaryFailed(workspace, message) =>
      if model.connection is Connected {
        (model.with_dictionary_load(workspace, Failed(message)), [])
      } else {
        (model, [])
      }
    LiveConceptAdded(workspace, pref_label, dict) => {
      let chosen_iri = dict.concepts
        .iter()
        .find_first(c => c.pref_label == pref_label)
        .map(c => c.iri)
      let next = model.with_dictionary_load(workspace, Ready(dict))
      (
        {
          ..next,
          selected_live_concept: chosen_iri,
          selected_live_dict_graph: None,
          dict_query: "",
          dict_draft_label: "",
          dict_draft_def: "",
          dict_draft_error: None,
        },
        [],
      )
    }
    LiveConceptAddFailed(message) =>
      ({ ..model, dict_draft_error: Some(message), }, [])
    LiveConceptSelected(iri) =>
      ({ ..model, selected_live_concept: Some(iri), }, [])
    LiveDictGraphSelected(graph_id) =>
      ({ ..model, selected_live_dict_graph: graph_id, }, [])
    KnowledgeListed(workspace, kb) => {
      let next = model.with_knowledge_load(workspace, Ready(kb))
      let comments = next.comments.without_texts((key, _) => {
        key.workspace == workspace
      })
      let resource_views = {
        ..next.resource_views.without_loads((key, _) => {
          key.workspace == workspace
        }),
        retried_key: match next.resource_views.retried_key {
          Some(k) if k.workspace == workspace => None
          other => other
        },
      }
      let scorecards = next.scorecards.without_workspace(workspace)
      let base = { ..next, comments, resource_views, scorecards, }
      match base.pending_today_nav {
        Some(
          OpenKnowledgePath(
            workspace=target_ws,
            bundle_label=target_bundle,
            path=target_path,
          ),
        ) if target_ws == workspace => {
          let cleared = { ..base, pending_today_nav: None, }
          match find_kb_document_by_ref(kb, target_bundle, target_path) {
            Some(doc) => step_alone(cleared, LiveKbDocSelected(doc.id))
            None => (cleared, [])
          }
        }
        _ => (base, [])
      }
    }
    KnowledgeFailed(workspace, message) =>
      if model.connection is Connected {
        (model.with_knowledge_load(workspace, Failed(message)), [])
      } else {
        (model, [])
      }
    LiveKbBundleSelected(bundle_id) => {
      let next_doc : String? = match
        (model.active_live_knowledge(), bundle_id) {
        (Some(kb), Some(bid)) =>
          match model.selected_live_kb_doc {
            Some(cur_id) =>
              match
                kb.documents
                .iter()
                .find_first(d => d.id == cur_id && d.bundle_id == bid) {
                Some(_) => Some(cur_id)
                None =>
                  kb.documents
                  .iter()
                  .find_first(d => d.bundle_id == bid)
                  .map(d => d.id)
              }
            None =>
              kb.documents
              .iter()
              .find_first(d => d.bundle_id == bid)
              .map(d => d.id)
          }
        _ => model.selected_live_kb_doc
      }
      (
        {
          ..model,
          selected_live_kb_bundle: bundle_id,
          selected_live_kb_doc: next_doc,
        },
        [],
      )
    }
    LiveKbBundleOpened(bundle_id) => {
      let first_doc : String? = match model.active_live_knowledge() {
        Some(kb) =>
          match
            kb.documents
            .iter()
            .find_first(d => {
              d.bundle_id == bundle_id && d.bundle_path == "/index.md"
            }) {
            Some(root_doc) => Some(root_doc.id)
            None =>
              kb.documents
              .iter()
              .find_first(d => d.bundle_id == bundle_id)
              .map(d => d.id)
          }
        None => None
      }
      (
        {
          ..model,
          kb_surface: KbReader,
          selected_live_kb_bundle: Some(bundle_id),
          selected_live_kb_doc: first_doc,
          kb_query: "",
        },
        [],
      )
    }
    LiveKbTypeSelected(concept_type) =>
      ({ ..model, selected_live_kb_type: concept_type, }, [])
    KbSurfaceChosen(kb_surface) => ({ ..model, kb_surface, }, [])
    LiveKbDocOpened(doc_id) => model.open_kb_document_from_elsewhere(doc_id)
    CommentsListed(workspace, reply) =>
      (
        {
          ..model,
          comments: model.comments.with_load(workspace, Ready(reply)),
        },
        [],
      )
    CommentsFailed(workspace, message) =>
      if model.connection is Connected {
        (
          {
            ..model,
            comments: model.comments.with_load(workspace, Failed(message)),
          },
          [],
        )
      } else {
        (model, [])
      }
    CommentsWritten(workspace, write, reply) =>
      model.take_comment_written(workspace, write, reply)
    CommentWriteFailed(_, write, message) =>
      model.take_comment_write_failed(write, message)
    ReviewFilesRead(generation, reply) =>
      model.receive_review_files(generation, reply)
    RefreshReviewFiles => {
      guard model.review_files_request() is Some(request) else {
        return (model, [])
      }
      (model, [Call(ReadWorkspaceIntent(request.workspace))])
    }
    OpenReviewAttachment(destination) => {
      let next = {
        ..model,
        review_files: model.review_files.open(destination),
      }
      if next.review_files.attachment is Some(_) {
        next.stop_narration()
      } else {
        (next, [])
      }
    }
    CloseReviewAttachment =>
      (
        {
          ..model,
          review_files: {
            ..model.review_files,
            attachment: None,
            interaction: model.review_files.interaction.stop(),
          },
        },
        [],
      )
    StartReviewInteraction => model.start_review_interaction()
    RecheckReviewInteraction(generation) =>
      model.recheck_interaction(generation)
    ReviewAccessExpired(generation) => model.expire_review_access(generation)
    StopReviewInteraction =>
      (
        {
          ..model,
          review_files: {
            ..model.review_files,
            interaction: model.review_files.interaction.stop(),
          },
        },
        [],
      )
    ReviewInteractionReply(generation, result) => {
      let interaction = model.review_files.interaction.host_reply(
        generation, result,
      )
      ({ ..model, review_files: { ..model.review_files, interaction, }, }, [])
    }
    ToggleAttachmentSource =>
      ({ ..model, review_files: model.review_files.toggle_source(), }, [])
    TogglePreviewSize =>
      (
        {
          ..model,
          review_files: {
            ..model.review_files,
            expanded: !model.review_files.expanded,
          },
        },
        [],
      )
    DocumentTextRead(key, reply) => {
      let scorecards = model.scorecards.retry_text_settled(key)
      let effects : Array[Effect] = []
      if model.open_comment_document() == Some(WorkspaceDocument(key)) &&
        model.focused_source_line() is Some(line_index) &&
        (
          (model.perspective is Review && model.read_mode is Source) ||
          (model.perspective is Knowledge && model.kb_read_mode is KbSource)
        ) {
        effects.push(ScrollToSourceLine(line_index))
      }
      (
        {
          ..model,
          comments: model.comments.with_text(
            key,
            // The server already made the text of the document: a second
            // change would turn its `CR LF` into `LF` and move the offsets.
            TextReady(@text.DocumentText::of_document_text(reply.text)),
          ),
          scorecards,
        },
        effects,
      )
    }
    DocumentTextFailed(key, message) =>
      if model.connection is Connected {
        let scorecards = model.scorecards.retry_text_settled(key)
        (
          {
            ..model,
            comments: model.comments.with_text(key, TextRefused(message)),
            scorecards,
          },
          [],
        )
      } else {
        (model, [])
      }
    ResourceViewRead(key, reply) =>
      (
        {
          ..model,
          resource_views: model.resource_views.with_load(key, ViewReply(reply)),
        },
        [],
      )
    ResourceViewFailed(key, message) =>
      if model.connection is Connected {
        (
          {
            ..model,
            resource_views: model.resource_views.with_load(
              key,
              ViewRefused(message),
            ),
          },
          [],
        )
      } else {
        (model, [])
      }
    ResourceViewDecodeFailed(key, message) =>
      if model.connection is Connected {
        (
          {
            ..model,
            resource_views: model.resource_views.with_load(
              key,
              ViewDecodeFailed(message),
            ),
          },
          [],
        )
      } else {
        (model, [])
      }
    ScorecardRead(key, reply) => {
      let sc = model.scorecards
        .with_doc_load(key, ScorecardReady(reply))
        .retry_scorecard_settled(key)
      ({ ..model, scorecards: sc, }, [])
    }
    ScorecardFailed(key, message) =>
      if model.connection is Connected {
        let sc = model.scorecards
          .with_doc_load(key, ScorecardRefused(message))
          .retry_scorecard_settled(key)
        ({ ..model, scorecards: sc, }, [])
      } else {
        (model, [])
      }
    ScorecardDecodeFailed(key, _message) =>
      if model.connection is Connected {
        let notice_text = sdlc_decode_notice(ReadScorecard)
        let sc = model.scorecards
          .with_doc_load(key, ScorecardDecodeFailed(notice_text))
          .retry_scorecard_settled(key)
        ({ ..model, scorecards: sc, notice: Some(notice_text), }, [])
      } else {
        (model, [])
      }
    ItemScorecardRead(workspace, item_id, reply) =>
      (
        {
          ..model,
          scorecards: model.scorecards.with_item_load(
            { workspace, item_id, },
            ScorecardReady(reply),
          ),
        },
        [],
      )
    ItemScorecardFailed(workspace, item_id, message) =>
      if model.connection is Connected {
        (
          {
            ..model,
            scorecards: model.scorecards.with_item_load(
              { workspace, item_id, },
              ScorecardRefused(message),
            ),
          },
          [],
        )
      } else {
        (model, [])
      }
    ItemScorecardDecodeFailed(workspace, item_id, _message) =>
      if model.connection is Connected {
        let notice_text = sdlc_decode_notice(ReadScorecard)
        (
          {
            ..model,
            scorecards: model.scorecards.with_item_load(
              { workspace, item_id, },
              ScorecardDecodeFailed(notice_text),
            ),
            notice: Some(notice_text),
          },
          [],
        )
      } else {
        (model, [])
      }
    ScoringActionTaken(action) => model.take_scoring_action(action)
    RulePlanRead(workspace, scope, generation, reply) => {
      let load : RulePlanLoad = match reply {
        Plan(plan) => RulePlanReady(plan)
        TooLarge(limit_bytes~, size_bytes~, policies~, rules~) =>
          RulePlanTooLarge(limit_bytes~, size_bytes~, policies~, rules~)
      }
      model.apply_rule_plan_reply(workspace, scope, generation, load)
    }
    RulePlanFailed(workspace, scope, generation, message) =>
      if model.connection is Connected {
        model.apply_rule_plan_reply(
          workspace,
          scope,
          generation,
          RulePlanRefused(message),
        )
      } else {
        (model, [])
      }
    RulePlanDecodeFailed(workspace, scope, generation, _message) =>
      if model.connection is Connected {
        model.apply_rule_plan_reply(
          workspace,
          scope,
          generation,
          RulePlanUndecodable,
        )
      } else {
        (model, [])
      }
    RuleDefinitionRead(workspace, target, generation, reply) =>
      if model.connection is Connected {
        model.apply_rule_definition_reply(
          workspace,
          target,
          generation,
          RuleDefinitionReady(reply),
        )
      } else {
        (model, [])
      }
    RuleDefinitionFailed(workspace, target, generation, message) =>
      if model.connection is Connected {
        model.apply_rule_definition_reply(
          workspace,
          target,
          generation,
          RuleDefinitionRefused(message),
        )
      } else {
        (model, [])
      }
    RuleDefinitionDecodeFailed(workspace, target, generation, _message) =>
      if model.connection is Connected {
        model.apply_rule_definition_reply(
          workspace,
          target,
          generation,
          RuleDefinitionUndecodable,
        )
      } else {
        (model, [])
      }
    RulesPolicyChosen(choice) =>
      model.choose_rule_policy(choice, move_focus=false)
    RulesPolicyKeyMoved(choice) =>
      model.choose_rule_policy(choice, move_focus=true)
    RulesScopeChosen(scope) => model.choose_rule_scope(scope)
    RulesRefreshRequested =>
      match model.active_workspace_ref() {
        Some(ws_ref) if model.connection is Connected => {
          let cleared : Model = {
            ..model,
            rule_plans: model.rule_plans.clear_definitions_for_workspace(
              ws_ref.workspace,
            ),
          }
          cleared.start_rule_plan_read(ws_ref, cleared.rule_plans.scope)
        }
        _ => (model, [])
      }
    RulesFilterChosen(filter) => model.choose_rule_filter(filter)
    RulesRuleSelected(selected) =>
      (
        {
          ..model,
          rule_plans: {
            ..model.rule_plans,
            selected_rule: Some(selected),
            pending_target: None,
          },
        },
        [],
      )
    RulesRuleKeyMoved(selected) =>
      (
        {
          ..model,
          rule_plans: {
            ..model.rule_plans,
            selected_rule: Some(selected),
            focused_list: RuleListFocus,
            pending_target: None,
          },
        },
        [Focus(RulesRuleOption(selected))],
      )
    RulesGateSelected(name) =>
      (
        {
          ..model,
          rule_plans: {
            ..model.rule_plans,
            selected_gate: Some(name),
            pending_target: None,
          },
        },
        [],
      )
    RulesGateKeyMoved(name) =>
      (
        {
          ..model,
          rule_plans: {
            ..model.rule_plans,
            selected_gate: Some(name),
            focused_list: RuleListFocus,
            pending_target: None,
          },
        },
        [Focus(RulesGateOption(name))],
      )
    RulesDetailFocused => (model, [Focus(RulesDetailHeading)])
    RulesTabChosen(tab) =>
      ({ ..model, rule_plans: { ..model.rule_plans, tab, }, }, [])
    RulesTabKeyMoved(tab) =>
      (
        { ..model, rule_plans: { ..model.rule_plans, tab, }, },
        [Focus(RulesDetailTab(tab))],
      )
    RulesGateTabChosen(gate_tab) =>
      ({ ..model, rule_plans: { ..model.rule_plans, gate_tab, }, }, [])
    RulesGateTabKeyMoved(gate_tab) =>
      (
        { ..model, rule_plans: { ..model.rule_plans, gate_tab, }, },
        [Focus(RulesGateTab(gate_tab))],
      )
    RulesListFocused(focused_list) =>
      ({ ..model, rule_plans: { ..model.rule_plans, focused_list, }, }, [])
    CommentActionTaken(action) => model.take_comment_action(action)
    SourceSelectionRead(points) => model.take_source_selection(points)
    LiveKbDocSelected(doc_id) => {
      let mut next_bundle = model.selected_live_kb_bundle
      let mut next_query = model.kb_query
      let mut next_collapsed = model.collapsed_kb_groups
      if model.active_live_knowledge() is Some(kb) &&
        kb.documents.iter().find_first(d => d.id == doc_id) is Some(target) {
        if next_bundle is Some(bid) && bid != target.bundle_id {
          next_bundle = None
        }
        let needle = lower_case(next_query.trim().to_owned())
        if !needle.is_empty() {
          let matches_query = lower_case(target.title).contains(needle) ||
            lower_case(target.bundle_path).contains(needle) ||
            lower_case(target.summary).contains(needle) ||
            lower_case(target.bundle_name.to_string()).contains(needle) ||
            target.concept_type
            .map(ct => lower_case(ct).contains(needle))
            .unwrap_or(false) ||
            target.tags.iter().any(t => lower_case(t).contains(needle))
          if !matches_query {
            next_query = ""
          }
        }
        // Ensure the target document's bundle and folder groups are expanded.
        let bundle_key = "bundle:\{target.bundle_id.to_string()}"
        let folder_prefix = match target.bundle_path.rev_find("/") {
          Some(pos) if pos > 0 => target.bundle_path[:pos].to_owned()
          _ => ""
        }
        let folder_key = "folder:\{target.bundle_id.to_string()}:\{folder_prefix}"
        if next_collapsed.contains(bundle_key) ||
          next_collapsed.contains(folder_key) {
          next_collapsed = ReadOnlyArray::from_array(
            next_collapsed
            .iter()
            .filter(k => k != bundle_key && k != folder_key)
            .collect(),
          )
        }
      }
      (
        {
          ..model,
          kb_surface: KbReader,
          selected_live_kb_bundle: next_bundle,
          selected_live_kb_doc: Some(doc_id),
          kb_query: next_query,
          collapsed_kb_groups: next_collapsed,
        },
        [],
      )
    }
    LiveKbGroupToggled(group_key) => {
      let next : Array[String] = if model.collapsed_kb_groups.contains(
          group_key,
        ) {
        model.collapsed_kb_groups.iter().filter(k => k != group_key).collect()
      } else {
        let arr = model.collapsed_kb_groups.iter().collect()
        arr.push(group_key)
        arr
      }
      ({ ..model, collapsed_kb_groups: ReadOnlyArray::from_array(next), }, [])
    }
    LandingSectionToggled(section) => {
      let next : Array[LandingSection] = if model.collapsed_landing_sections.contains(
          section,
        ) {
        model.collapsed_landing_sections
        .iter()
        .filter(s => s != section)
        .collect()
      } else {
        let arr = model.collapsed_landing_sections.iter().collect()
        arr.push(section)
        arr
      }
      (
        {
          ..model,
          collapsed_landing_sections: ReadOnlyArray::from_array(next),
        },
        [],
      )
    }
    SdlcEvaluated(workspace, eval) => {
      let updated = model.with_sdlc_load(workspace, Ready(eval))
      let hydrated = if eval.workflow.source_origin != "default" &&
        updated.active_workspace_value().map(w => w.id) == Some(workspace) {
        let preset = WorkflowPreset::of_settings_name(eval.workflow.preset)
        let score = Score::clamped(eval.workflow.min_scorecard)
        updated.update_active_mockup(ws => {
          let w1 = ws.with_preset(preset).with_min_scorecard(score)
          if w1.has_security_gate() != eval.workflow.require_security_gate {
            w1.toggle_security_gate()
          } else {
            w1
          }
        })
      } else {
        updated
      }
      (hydrated, [])
    }
    SdlcFailed(workspace, message) =>
      if model.connection is Connected {
        (model.with_sdlc_load(workspace, Failed(message)), [])
      } else {
        (model, [])
      }
    SdlcDecodeFailed(workspace, command, _message) =>
      if model.connection is Connected {
        let notice_text = sdlc_decode_notice(command)
        let next_model = match (command, model.sdlc_load(workspace)) {
          (SaveWorkspaceWorkflow, Ready(_)) => model
          _ => model.with_sdlc_load(workspace, Failed(notice_text))
        }
        ({ ..next_model, notice: Some(notice_text), }, [])
      } else {
        (model, [])
      }
    ProjectShown({ project, surface, }) =>
      if surface == model.surface {
        // The program that asks for it also records it.
        model.show(project, record=false)
      } else {
        (model, [])
      }
    // `#/home` changes only the strip, and keeps the open project (design UI-3).
    HashChanged(HomeRoute) => {
      let model = { ..model, start_address: AddressRead, }
      guard !(model.strip is Home) else { (model, []) }
      let next = { ..model, strip: Home, }
      (
        {
          ..next,
          main_surface: PerspectiveSurface,
          settings: Closed,
          diagram_overlay: None,
          sidebar_hover: None,
          live_inspector: LiveInspectorClosed,
          history: model.history.push(next.nav_target()),
        },
        [],
      )
    }
    HashChanged(route) => {
      let open = route.project()
      let ws = route.workspace()
      // A change from Home or from another item with a view of its own to a
      // project route is a change, also for the same project. An address with no
      // route and no open project changes nothing, so the first page stays on
      // Home (spec "Home opens on Today").
      let unchanged = (route is NoRoute && model.open_id() is None) ||
        (
          model.strip_shows_place() &&
          open == model.open_id() &&
          (ws is None || ws == model.active_workspace_id())
        )
      guard !unchanged else { ({ ..model, start_address: AddressRead, }, []) }
      let (resolved_route, reconciled) = model.reconcile_route(route)
      // A project route keeps `Products` if the user is already on `Products`,
      // otherwise opens the strip item of the perspective (design UI-3).
      let strip = if model.strip is Products {
        StripItem::Products
      } else {
        StripItem::of_perspective(model.perspective)
      }
      let target : NavTarget = {
        ..model.nav_target(),
        route: resolved_route,
        strip,
      }
      let same_ws = model.active_workspace_id() == resolved_route.workspace()
      let next = {
        ..model.visit(target),
        open_place: resolved_route,
        strip,
        settings: Closed,
        diagram_overlay: None,
        live_inspector: LiveInspectorClosed,
        agents: model.agents.clear_workspace_scoped_composer(),
        products_selection: if same_ws {
          model.products_selection
        } else {
          LandscapeGraph
        },
        products_authoring: if same_ws {
          model.products_authoring
        } else {
          model.products_authoring.reset_for_workspace_switch()
        },
      }
      let effects : Array[Effect] = []
      let mut final_model = next
      if reconciled && route is WorkspaceRoute(_, _) {
        effects.push(ReplaceHash(resolved_route))
      }
      match resolved_route {
        WorkspaceRoute(pid, wid) =>
          match final_model.workspace_load(pid) {
            Some(Ready(Populated(_))) => {
              if model.connection is Connected && model.find(pid) is Some(_) {
                effects.push(
                  Call(RecordOpenWorkspace({ project: pid, workspace: wid, })),
                )
              }
              let (loaded, src_effects) = final_model.ensure_sources(pid, wid)
              final_model = loaded
              effects.append(src_effects)
            }
            _ => {
              if Some(pid) != model.open_id() {
                effects.append(model.record_open(pid))
              }
              let (loaded, ws_effects) = final_model.ensure_workspaces(pid)
              final_model = loaded
              effects.append(ws_effects)
            }
          }
        ProjectRoute(pid) => {
          if Some(pid) != model.open_id() {
            effects.append(model.record_open(pid))
          }
          let (loaded, ws_effects) = final_model.ensure_workspaces(pid)
          final_model = loaded
          effects.append(ws_effects)
        }
        NoRoute | HomeRoute => ()
      }
      if model.loses_control(final_model) {
        effects.push(KeepFocus)
      }
      (final_model, effects)
    }
    WindowResized(window) => ({ ..model, window, }, [])
    ActionChosen(action) => model.choose(action)
    ProjectTreeToggled(id) =>
      if model.is_open_multi_workspace(id) {
        (model.toggle_project_collapsed(id), [])
      } else {
        (model, [])
      }
    PaletteOpened => model.open_palette()
    PaletteTyped(query) => model.search(query)
    PaletteMoved(direction) => model.move_selection(direction)
    PalettePointed(id) => model.point_at(id)
    PaletteEntered(seen~) => model.run_selection(seen)
    CloseDialog => model.close_dialog()
    DialogClosed(element) =>
      if element is CampaignsModalElement {
        ({ ..model, campaigns: { ..model.campaigns, modal_open: false, }, }, [])
      } else if element is CampaignsExplainModalElement {
        (
          {
            ..model,
            campaigns: {
              ..model.campaigns,
              explain: { ..model.campaigns.explain, viewer_open: false, },
            },
          },
          [],
        )
      } else if model.dialog.element() == Some(element) {
        model.close_dialog()
      } else {
        (model, [])
      }
    ReconnectOpened =>
      if !(model.connection is Connected) && model.dialog is NoDialog {
        (
          { ..model, dialog: ReconnectDialog(ReconnectDraft::empty()), },
          [ShowDialog(ReconnectElement), FocusElementId(reconnect_digit_id(0))],
        )
      } else {
        (model, [])
      }
    ReconnectModeChosen(mode) =>
      match model.dialog {
        ReconnectDialog(draft) if !(draft.state() is Submitting) => {
          let target = match mode {
            CodeBoxes => reconnect_digit_id(0)
            RawToken => reconnect_raw_input_id
          }
          (
            { ..model, dialog: ReconnectDialog(draft.with_mode(mode)), },
            [FocusElementId(target)],
          )
        }
        _ => (model, [])
      }
    ReconnectDigitTyped(index, text) =>
      match model.dialog {
        ReconnectDialog(draft) if !(draft.state() is Submitting) => {
          let (next_draft, next_focus) = draft.with_digit_input(index, text)
          let effects : Array[Effect] = match next_draft.mode() {
            RawToken => [FocusElementId(reconnect_raw_input_id)]
            CodeBoxes =>
              match next_focus {
                Some(slot) => [FocusElementId(reconnect_digit_id(slot))]
                None => []
              }
          }
          ({ ..model, dialog: ReconnectDialog(next_draft), }, effects)
        }
        _ => (model, [])
      }
    ReconnectDigitBackspace(index) =>
      match model.dialog {
        ReconnectDialog(draft) if !(draft.state() is Submitting) => {
          let (next_draft, next_focus) = draft.with_backspace(index)
          let effects : Array[Effect] = match next_focus {
            Some(slot) => [FocusElementId(reconnect_digit_id(slot))]
            None => []
          }
          ({ ..model, dialog: ReconnectDialog(next_draft), }, effects)
        }
        _ => (model, [])
      }
    ReconnectDigitFocused(index) =>
      match model.dialog {
        ReconnectDialog(_) if index >= 0 && index < 8 =>
          (model, [FocusElementId(reconnect_digit_id(index))])
        _ => (model, [])
      }
    ReconnectRawTyped(raw_token) =>
      match model.dialog {
        ReconnectDialog(draft) if !(draft.state() is Submitting) =>
          (
            {
              ..model,
              dialog: ReconnectDialog(draft.with_raw_token(raw_token)),
            },
            [],
          )
        _ => (model, [])
      }
    ReconnectSubmitted =>
      match model.dialog {
        ReconnectDialog(draft) if !(draft.state() is Submitting) =>
          match draft.submission(model.origin) {
            Some(submission) =>
              (
                {
                  ..model,
                  dialog: ReconnectDialog(draft.with_state(Submitting)),
                },
                [RedeemReconnect(submission)],
              )
            None =>
              (
                {
                  ..model,
                  dialog: ReconnectDialog(
                    draft.with_state(
                      Failed("Enter all 8 digits or paste an access token."),
                    ),
                  ),
                },
                [],
              )
          }
        _ => (model, [])
      }
    ReconnectFailed(error) =>
      match model.dialog {
        ReconnectDialog(draft) =>
          (
            {
              ..model,
              dialog: ReconnectDialog(draft.with_state(Failed(error))),
            },
            [],
          )
        _ => (model, [])
      }
    PathTyped(path) =>
      match model.dialog {
        AddDialog(state=Typing | Refused(_), ..) =>
          ({ ..model, dialog: AddDialog(path~, state=Typing), }, [])
        _ => (model, [])
      }
    BrowseChosen =>
      match model.dialog {
        AddDialog(path~, state=Typing | Refused(_)) if model.surface is Desktop =>
          (
            { ..model, dialog: AddDialog(path~, state=Browsing), },
            [ChooseFolder],
          )
        _ => (model, [])
      }
    FolderChosen({ path: chosen, }) =>
      match model.dialog {
        AddDialog(path~, state=Browsing) => {
          let path = chosen.unwrap_or(path)
          ({ ..model, dialog: AddDialog(path~, state=Typing), }, [FocusPath])
        }
        // The user closed the dialog before the answer.
        _ => (model, [])
      }
    BrowseFailed(message) =>
      match model.dialog {
        AddDialog(path~, state=Browsing) => {
          let state = Refused(message)
          ({ ..model, dialog: AddDialog(path~, state~), }, [FocusPath])
        }
        _ => (model, [])
      }
    AddSubmitted =>
      match model.dialog {
        AddDialog(path~, state=Typing | Refused(_)) if AddProject.enabled(model) &&
          !path.trim().is_empty() =>
          (
            { ..model, dialog: AddDialog(path~, state=Sending), },
            [Call(Add(path))],
          )
        _ => (model, [])
      }
    ProjectAdded(path~, added) =>
      if model.waits_for(path) {
        let { project, target, .. } = added
        let target_ws = match target {
          WorkspaceRoot(ws_id) => Some(ws_id)
          RepositoryOnly => None
        }
        let (closed, hide) = { ..model, notice: None, }.close_dialog()
        let (shown, show) = closed
          .with_project(project)
          .show(project.id, workspace=target_ws, record=true)
        (shown, [..hide, ..show])
      } else {
        // The user closed the dialog. The event `projects_changed` has the project.
        (model, [])
      }
    AddFailed(path~, message) =>
      if model.waits_for(path) {
        let state = Refused(message)
        ({ ..model, dialog: AddDialog(path~, state~), }, [FocusPath])
      } else {
        (model, [])
      }
    ProjectRemoved(id) => {
      let projects = model.projects.map(projects => {
        projects.filter(project => project.id != id)
      })
      let history = model.history.prune_project(id)
      let mockups = model.mockups.filter(pair => pair.0 != id)
      let workspaces = model.workspaces.filter(pair => pair.0 != id)
      let sources = prune_removed_sources(
        model.workspaces,
        workspaces,
        model.sources,
      )
      let collapsed_projects = model.collapsed_projects.filter(pid => pid != id)
      if model.open_id() == Some(id) {
        (
          {
            ..model.reset_workspace_config_state(),
            projects,
            open_place: NoRoute,
            settings: Closed,
            live_inspector: LiveInspectorClosed,
            history,
            mockups,
            workspaces,
            sources,
            collapsed_projects,
          },
          [ReplaceHash(NoRoute), KeepFocus],
        )
      } else {
        (
          {
            ..model,
            projects,
            history,
            mockups,
            workspaces,
            sources,
            collapsed_projects,
          },
          [KeepFocus],
        )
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
      if model.dialog is ConfirmStop && StopApp.enabled(model) {
        let (model, effects) = model.close_dialog()
        ({ ..model, notice: None, }, [..effects, Call(Stop)])
      } else {
        (model, [])
      }
    SignOutConfirmed =>
      match model.dialog {
        ConfirmSignOut(Asking | NotEnded(_)) =>
          ({ ..model, dialog: ConfirmSignOut(Ending), }, [EndSession])
        _ => (model, [])
      }
    SignOutFailed(text) =>
      match model.dialog {
        ConfirmSignOut(Ending) =>
          ({ ..model, dialog: ConfirmSignOut(NotEnded(text)), }, [])
        // The user closed the dialog while the request ran. The notice also shows
        // without a connection, because the user can believe that they signed out.
        _ => ({ ..model, notice: Some(text), }, [])
      }
    CallFailed(failure) => (model.show_failure(failure), [])
    NoticeDismissed => model.dismiss_notice()
    PerspectiveTabMoved(perspective) => {
      let action = SetPerspective(perspective)
      guard action.enabled(model) else { (model, []) }
      let (next, effects) = model.do_action(action)
      (next, [..effects, Focus(PerspectiveTab(perspective))])
    }
    PlanViewChosen(StateMachine) => (model.open_workflow_view(StateMachine), [])
    PlanViewChosen(Bpmn) => (model.open_workflow_view(Bpmn), [])
    PlanViewChosen(plan_view) => {
      let target : NavTarget = { ..model.nav_target(), plan_view, }
      let history = model.history.push(target)
      ({ ..model, plan_view, history, }, [])
    }
    PlanSpecsQueryTyped(plan_specs_query) =>
      ({ ..model, plan_specs_query, }, [])
    PlanSpecsLayoutChosen(plan_specs_layout) => {
      let plan_specs_panel_cols = match plan_specs_layout {
        CardPanels(cols) => cols
        SmallCards | DataGrid => model.plan_specs_panel_cols
      }
      ({ ..model, plan_specs_layout, plan_specs_panel_cols, }, [])
    }
    PlanIntentsQueryTyped(plan_intents_query) =>
      ({ ..model, plan_intents_query, }, [])
    PlanIntentsLayoutChosen(plan_intents_layout) => {
      let plan_intents_panel_cols = match plan_intents_layout {
        CardPanels(cols) => cols
        SmallCards | DataGrid => model.plan_intents_panel_cols
      }
      ({ ..model, plan_intents_layout, plan_intents_panel_cols, }, [])
    }
    ReadModeChosen(read_mode) => {
      // The new mode does not draw the composer of the old one (UI-3).
      let model = if read_mode == model.read_mode {
        model
      } else {
        model.with_composer_closed()
      }
      (
        {
          ..model,
          read_mode,
          review_surface: ReviewReader,
          review_files: {
            ..model.review_files,
            attachment: None,
            interaction: model.review_files.interaction.stop(),
          },
        },
        [],
      )
    }
    ReviewDocChosen(review_doc) => {
      let target : NavTarget = { ..model.nav_target(), review_doc, }
      let history = model.history.push(target)
      ({ ..model, review_doc, history, }, [])
    }
    DictGraphChosen(dict_graph) => ({ ..model, dict_graph, }, [])
    DictFormatChosen(dict_format) => ({ ..model, dict_format, }, [])
    DictQueryChanged(dict_query) => ({ ..model, dict_query, }, [])
    DictDraftLabelChanged(dict_draft_label) =>
      ({ ..model, dict_draft_label, dict_draft_error: None, }, [])
    DictDraftDefChanged(dict_draft_def) =>
      ({ ..model, dict_draft_def, dict_draft_error: None, }, [])
    DictConceptSubmitted => {
      let label_res : Result[ConceptLabel, String] = Ok(
        ConceptLabel(model.dict_draft_label),
      ) catch {
        Empty => Err("Enter a concept label.")
        TooLong(len) => Err("Concept label is too long (\{len}/60 characters).")
        ContainsControlChar(_) =>
          Err("Concept label cannot contain control characters.")
      }
      let def_res : Result[ConceptDefinition, String] = Ok(
        ConceptDefinition(model.dict_draft_def),
      ) catch {
        Empty => Err("Enter a concept definition.")
        TooLong(len) =>
          Err("Concept definition is too long (\{len}/240 characters).")
        ContainsControlChar(_) =>
          Err("Concept definition cannot contain control characters.")
      }
      match (label_res, def_res) {
        (Ok(label), Ok(definition)) =>
          match
            (model.connection, model.open_id(), model.active_workspace_value()) {
            (Connected, Some(project_id), Some(active_ws)) =>
              (
                { ..model, dict_draft_error: None, },
                [
                  Call(
                    CreateDictionaryConcept({
                      workspace: {
                        project: project_id,
                        workspace: active_ws.id,
                      },
                      pref_label: label.as_str(),
                      definition: definition.as_str(),
                      alt_labels: [],
                    }),
                  ),
                ],
              )
            _ => {
              let next = model.update_active_mockup(ws => {
                ws.add_local_concept(label, definition)
              })
              let next_graph = if next.dict_graph.matches(LocalPayments) {
                next.dict_graph
              } else {
                AllGraphs
              }
              (
                {
                  ..next,
                  dict_graph: next_graph,
                  dict_query: "",
                  dict_draft_label: "",
                  dict_draft_def: "",
                  dict_draft_error: None,
                },
                [],
              )
            }
          }
        (Err(msg), _) => ({ ..model, dict_draft_error: Some(msg), }, [])
        (_, Err(msg)) => ({ ..model, dict_draft_error: Some(msg), }, [])
      }
    }
    TermAuditResolved(audit_id) =>
      (model.update_active_mockup(ws => ws.resolve_term_audit(audit_id)), [])
    OpenConceptInDictionary(concept_id) => {
      let base = model.update_active_mockup(ws => {
        ws.close_inspector().select_concept(concept_id)
      })
      let moved = {
        ..base.with_perspective(Knowledge),
        knowledge_view: Dictionary,
      }
      let history = base.history.push(moved.nav_target())
      (
        {
          ..moved,
          dict_graph: AllGraphs,
          dict_query: "",
          settings: Closed,
          history,
        },
        [],
      )
    }
    OpenBacklinkInReview(item_id, review_doc) => {
      let base = model.update_active_mockup(ws => {
        ws.close_inspector().select_item(item_id)
      })
      let moved = { ..base.with_perspective(Review), review_doc, }
      let history = base.history.push(moved.nav_target())
      ({ ..moved, settings: Closed, history, }, [])
    }
    KbSourceChosen(kb_source) => ({ ..model, kb_source, }, [])
    KbQueryChanged(kb_query) => ({ ..model, kb_query, }, [])
    KbDocChosen(kb_doc) => {
      let doc = kb_document(kb_doc)
      if kb_doc_matches_filter(doc, model.kb_source, model.kb_query) {
        ({ ..model, kb_doc, }, [])
      } else {
        ({ ..model, kb_doc, kb_source: AllKbSources, kb_query: "", }, [])
      }
    }
    KbReadModeChosen(kb_read_mode) => {
      let model = if kb_read_mode == model.kb_read_mode {
        model
      } else {
        model.with_composer_closed()
      }
      ({ ..model, kb_read_mode, }, [])
    }
    ToggleDocRead(doc_id) =>
      (model.update_active_mockup(ws => ws.toggle_doc_read(doc_id)), [])
    ReviewTabChosen(review_tab) =>
      (model.update_active_mockup(ws => ws.with_review_tab(review_tab)), [])
    ConceptSelected(active_concept) => {
      let next = model.update_active_mockup(ws => {
        ws.select_concept(active_concept)
      })
      let visible = match next.active_mockup().concept(active_concept) {
        Some(card) =>
          concept_matches_filter(card, next.dict_graph, next.dict_query)
        None => true
      }
      if visible {
        (next, [])
      } else {
        ({ ..next, dict_graph: AllGraphs, dict_query: "", }, [])
      }
    }
    NormalizeDeprecatedTerm =>
      (model.update_active_mockup(ws => ws.normalize_deprecated_term()), [])
    ReviewApproved =>
      (model.update_active_mockup(ws => ws.approve_selected_review()), [])
    ReviewRequestedChanges =>
      (
        model.update_active_mockup(ws => ws.request_changes_selected_review()),
        [],
      )
    ItemSelected(item_id) =>
      (model.update_active_mockup(ws => ws.open_inspector(item_id)), [])
    CloseInspector => {
      let ws = model.active_mockup()
      guard ws.inspector_open() else { (model, []) }
      let target = WorkflowItemTrigger(
        model.perspective,
        model.plan_view,
        ws.selected_item(),
      )
      (model.update_active_mockup(ws => ws.close_inspector()), [Focus(target)])
    }
    ResolveOpenGates(item_id) =>
      (model.update_active_mockup(ws => ws.resolve_open_gates(item_id)), [])
    AdvanceWorkflowItem(item_id) =>
      (model.update_active_mockup(ws => ws.advance_item(item_id)), [])
    SendBackWorkflowItem(item_id) =>
      (model.update_active_mockup(ws => ws.send_back_item(item_id)), [])
    OpenSettingsTab(tab) => {
      let base = {
        ..model,
        settings: Open(tab),
        diagram_overlay: None,
        brand_error: None,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
        ui_config_save: UiConfigSaveIdle,
      }
      if tab is ClaudeCode {
        let (next, fx) = base.claude_event(Read)
        (next, [FocusSettingsBack, ..fx])
      } else if tab == Mounts {
        let (next, src_effects) = base.ensure_active_sources(force=true)
        (next, [FocusSettingsBack, ..src_effects])
      } else if tab == Attestations {
        let (next, gov_effects) = base.ensure_governance_attestations()
        (next, [FocusSettingsBack, ..gov_effects])
      } else if tab == FeatureFlags {
        let (next, gov_effects) = base.ensure_governance_flags()
        (next, [FocusSettingsBack, ..gov_effects])
      } else {
        let (next, ui_effects) = base.ensure_ui_config(
          workspace=base.active_workspace_ref(),
          force=true,
        )
        (next, [FocusSettingsBack, ..ui_effects])
      }
    }
    SettingsTabChosen(tab) => {
      let base = {
        ..model,
        settings: Open(tab),
        brand_error: None,
        ui_config_save: UiConfigSaveIdle,
        config_file_save: ConfigFileSaveIdle,
      }
      if tab is ClaudeCode {
        base.claude_event(Read)
      } else if tab == Mounts {
        base.ensure_active_sources(force=true)
      } else if tab == Attestations {
        base.ensure_governance_attestations()
      } else if tab == FeatureFlags {
        base.ensure_governance_flags()
      } else if tab == Appearance || tab == Dictionary {
        base.ensure_ui_config(workspace=base.active_workspace_ref(), force=true)
      } else {
        (base, [])
      }
    }
    ClaudePreference(event) => model.claude_event(event)
    CloseSettings =>
      { ..model, settings: Closed, brand_error: None, }.resume_after_settings()
    AppearanceCycled => {
      let appearance = model.appearance.next()
      ({ ..model, appearance, }, [StoreAppearance(appearance)])
    }
    BrandTitleChanged(raw) =>
      match BrandTitle::parse(raw) {
        Some(title) => {
          let brand : BrandConfig = { ..model.brand, title, }
          ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
        }
        None =>
          (
            {
              ..model,
              brand_error: Some(
                "Enter a single-line title between 1 and 40 characters.",
              ),
            },
            [],
          )
      }
    BrandMarkChosen(mark) => {
      let brand : BrandConfig = { ..model.brand, mark, }
      ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
    }
    BrandMonogramChanged(raw) =>
      match BrandMonogram::parse(raw) {
        Some(mono) => {
          let brand : BrandConfig = { ..model.brand, mark: Monogram(mono), }
          ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
        }
        None =>
          (
            {
              ..model,
              brand_error: Some("Monogram must be 1 to 3 letters or digits."),
            },
            [],
          )
      }
    BrandEmojiChanged(raw) =>
      match BrandEmoji::parse(raw) {
        Some(emoji) => {
          let brand : BrandConfig = { ..model.brand, mark: Emoji(emoji), }
          ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
        }
        None =>
          (
            {
              ..model,
              brand_error: Some(
                "Enter an emoji or short symbol (1 to 8 chars).",
              ),
            },
            [],
          )
      }
    BrandImageSelected(raw) =>
      match BrandImageUrl::parse(raw) {
        Some(img) => {
          let brand : BrandConfig = { ..model.brand, mark: CustomImage(img), }
          ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
        }
        None =>
          (
            {
              ..model,
              brand_error: Some(
                "Choose a PNG, JPEG, WebP, or GIF image up to 96 KB.",
              ),
            },
            [],
          )
      }
    BrandReset => {
      let brand = BrandConfig::default()
      ({ ..model, brand, brand_error: None, }, [StoreBrand(brand)])
    }
    PresetChosen(preset) => {
      let next = model.update_active_mockup(ws => ws.with_preset(preset))
      let effects = next.persist_workflow_effect()
      (next, effects)
    }
    MinScorecardChosen(score) => {
      let next = model.update_active_mockup(ws => ws.with_min_scorecard(score))
      let effects = next.persist_workflow_effect()
      (next, effects)
    }
    StudioDiagramChosen(studio_diagram) =>
      (
        model.update_active_mockup(ws => ws.with_studio_diagram(studio_diagram)),
        [],
      )
    StudioFormatChosen(studio_format) =>
      (
        model.update_active_mockup(ws => ws.with_studio_format(studio_format)),
        [],
      )
    StudioStageChosen(studio_stage) =>
      (model.update_active_mockup(ws => ws.with_studio_stage(studio_stage)), [])
    StudioExtraInputToggled(stage, extra) =>
      (
        model.update_active_mockup(ws => ws.toggle_extra_input(stage, extra)),
        [],
      )
    StudioSourceEdited(source) =>
      (model.update_active_mockup(ws => ws.with_studio_source(source)), [])
    ToggleSecurityGate => {
      let next = model.update_active_mockup(ws => ws.toggle_security_gate())
      let effects = next.persist_workflow_effect()
      (next, effects)
    }
    ContrastChosen(contrast) =>
      ({ ..model, contrast, }, [StoreContrast(contrast)])
    ColorSchemeChosen(color_scheme) =>
      ({ ..model, color_scheme, }, [StoreColorScheme(color_scheme)])
    AppearanceChosen(appearance) =>
      ({ ..model, appearance, }, [StoreAppearance(appearance)])
    SidebarPresentationChosen(sidebar_presentation) =>
      if model.sidebar_presentation == sidebar_presentation {
        (model, [])
      } else {
        (
          { ..model, sidebar_presentation, },
          [StoreSidebarPresentation(sidebar_presentation)],
        )
      }
    SidebarResized(sidebar_width) =>
      if sidebar_width == model.sidebar_width {
        (model, [])
      } else {
        ({ ..model, sidebar_width, }, [StoreSidebarWidth(sidebar_width)])
      }
    NavigationPaneSet(navigation_pane) => {
      let effects : Array[Effect] = []
      if navigation_pane != model.navigation_pane {
        effects.push(StoreNavigationPane(navigation_pane))
      }
      effects.push(FocusNavigationPaneControl)
      ({ ..model, navigation_pane, sidebar_hover: None, }, effects)
    }
    NavigationPaneResized(navigation_pane_width) =>
      if navigation_pane_width == model.navigation_pane_width {
        (model, [])
      } else {
        (
          { ..model, navigation_pane_width, },
          [StoreNavigationPaneWidth(navigation_pane_width)],
        )
      }
    InspectorResized(inspector_width) =>
      if inspector_width == model.inspector_width {
        (model, [])
      } else {
        ({ ..model, inspector_width, }, [StoreInspectorWidth(inspector_width)])
      }
    DockSlotTabChosen(slot, role) =>
      (model.with_slot_active_role(slot, role), [])
    InspectorPanelChosen(slot, id) =>
      (
        model
        .with_slot_active_role(slot, InspectorRole)
        .with_inspector_panel_id(id),
        [],
      )
    MainSurfaceClosed =>
      ({ ..model, main_surface: PerspectiveSurface, }, [KeepFocus])
    SecondarySidebarSet(secondary_sidebar) => {
      let effects : Array[Effect] = []
      if secondary_sidebar != model.secondary_sidebar {
        effects.push(StoreSecondarySidebar(secondary_sidebar))
      }
      effects.push(FocusSecondarySidebarControl)
      ({ ..model, secondary_sidebar, sidebar_hover: None, }, effects)
    }
    SecondaryPanelChosen(secondary_panel) => {
      // A tab is there only in an open sidebar. The sidebar then stays open for each
      // perspective.
      let effects : Array[Effect] = []
      if !(model.secondary_sidebar is SecondaryShown) {
        effects.push(StoreSecondarySidebar(SecondaryShown))
      }
      if secondary_panel != model.secondary_panel {
        effects.push(StoreSecondaryPanel(secondary_panel))
      }
      effects.push(FocusSecondaryPanelControl(secondary_panel))
      (
        {
          ..model,
          secondary_sidebar: SecondaryShown,
          secondary_panel,
          sidebar_hover: None,
        },
        effects,
      )
    }
    UiConfigLoaded(cfg) => {
      let next_scope = if model.active_workspace_ref() is None &&
        model.ui_config_scope == LocalProject {
        @app.UiConfigScope::User
      } else {
        model.ui_config_scope
      }
      let updated : Model = {
        ..model,
        nav_panel_placement: cfg.nav_panel,
        panel_docks: cfg.panels,
        dictionary_display: cfg.dictionary,
        ui_config: Ready(cfg),
        ui_config_scope: next_scope,
      }
      (updated.cleared_hidden_intrinsic_selection(), [])
    }
    UiConfigFailed(reason) => ({ ..model, ui_config: Failed(reason), }, [])
    UiConfigSaved(scope, cfg) => {
      let saved_path = cfg.scopes
        .iter()
        .find_first(s => s.scope == scope)
        .bind(s => s.target_path)
        .unwrap_or(scope.label())
      let updated : Model = {
        ..model,
        nav_panel_placement: cfg.nav_panel,
        panel_docks: cfg.panels,
        dictionary_display: cfg.dictionary,
        ui_config: Ready(cfg),
        ui_config_save: UiConfigSaved(scope, saved_path),
      }
      (updated.cleared_hidden_intrinsic_selection(), [])
    }
    UiConfigSaveFailed(reason) =>
      ({ ..model, ui_config_save: UiConfigSaveFailed(reason), }, [])
    NavPanelPlacementChosen(placement) =>
      (
        {
          ..model,
          nav_panel_placement: placement,
          panel_docks: {
            ..model.panel_docks,
            navigation: placement.to_dock_slot(),
          },
          ui_config_save: UiConfigSaveIdle,
        },
        [],
      )
    PanelDockSlotChosen(role, slot) => {
      let next_panels : @app.PanelDockConfig = match role {
        NavigationRole => { ..model.panel_docks, navigation: slot, }
        InspectorRole => { ..model.panel_docks, inspector: slot, }
        ProjectRole => { ..model.panel_docks, project: slot, }
      }
      (
        {
          ..model,
          panel_docks: next_panels,
          nav_panel_placement: next_panels.navigation.to_nav_panel(),
          ui_config_save: UiConfigSaveIdle,
        },
        [],
      )
    }
    UiConfigScopeChosen(scope) =>
      (
        { ..model, ui_config_scope: scope, ui_config_save: UiConfigSaveIdle, },
        [],
      )
    SaveUiConfigRequested => {
      guard model.connection is Connected else {
        return (
          {
            ..model,
            ui_config_save: UiConfigSaveFailed(
              "Reconnect to Mission Control before saving configuration.",
            ),
          },
          [],
        )
      }
      let scope = model.ui_config_scope
      let workspace = model.active_workspace_ref()
      if scope == LocalProject && workspace is None {
        return (
          {
            ..model,
            ui_config_save: UiConfigSaveFailed(
              "Open a project workspace before saving at the Local Project level.",
            ),
          },
          [],
        )
      }
      (
        { ..model, ui_config_save: UiConfigSaving(scope), },
        [
          Call(
            SaveUiConfig({
              workspace,
              scope,
              nav_panel: Some(model.panel_docks.navigation.to_nav_panel()),
              panels: Some(model.panel_docks),
              dictionary: None,
            }),
          ),
        ],
      )
    }
    ShowIntrinsicConceptsToggled(show_intrinsic) => {
      let updated : Model = {
        ..model,
        dictionary_display: { show_intrinsic, },
        ui_config_save: UiConfigSaveIdle,
      }
      (updated.cleared_hidden_intrinsic_selection(), [])
    }
    SaveDictionaryDisplayConfig => {
      guard model.connection is Connected else {
        return (
          {
            ..model,
            ui_config_save: UiConfigSaveFailed(
              "Reconnect to Mission Control before saving configuration.",
            ),
          },
          [],
        )
      }
      let scope = model.ui_config_scope
      let workspace = model.active_workspace_ref()
      if scope == LocalProject && workspace is None {
        return (
          {
            ..model,
            ui_config_save: UiConfigSaveFailed(
              "Open a project workspace before saving at the Local Project level.",
            ),
          },
          [],
        )
      }
      (
        { ..model, ui_config_save: UiConfigSaving(scope), },
        [
          Call(
            SaveUiConfig({
              workspace,
              scope,
              nav_panel: None,
              panels: None,
              dictionary: Some({
                show_intrinsic: Some(model.dictionary_display.show_intrinsic),
              }),
            }),
          ),
        ],
      )
    }
    QuickToggleIntrinsicConcepts => {
      let next_show = !model.show_intrinsic_concepts()
      let updated : Model = {
        ..model,
        dictionary_display: { show_intrinsic: next_show, },
      }.cleared_hidden_intrinsic_selection()
      guard model.connection is Connected else { return (updated, []) }
      let scope = updated.quick_dictionary_save_scope()
      let workspace = updated.active_workspace_ref()
      (
        { ..updated, ui_config_save: UiConfigSaving(scope), },
        [
          Call(
            SaveUiConfig({
              workspace,
              scope,
              nav_panel: None,
              panels: None,
              dictionary: Some({ show_intrinsic: Some(next_show), }),
            }),
          ),
        ],
      )
    }
    ProductsListed(ws_id, reply) => {
      let base = model.with_products_load(ws_id, Ready(reply))
      let (next_mode, next_sel, next_pending) : (
        ProductsMode,
        ProductsSelection,
        PendingTodayNav?,
      ) = match (reply, base.pending_today_nav) {
        (
          Available(report),
          Some(
            OpenProductPath(
              workspace=target_ws,
              path=target_path,
              prefer_capability~,
            ),
          ),
        ) if target_ws == ws_id =>
          match
            resolve_products_selection_for_path(
              report,
              target_path,
              prefer_capability~,
            ) {
            Some((mode, sel)) => (mode, sel, None)
            None =>
              (
                base.products_mode,
                base.reconcile_products_selection(report),
                None,
              )
          }
        _ => {
          let sel = if base.active_workspace_id() == Some(ws_id) {
            match reply {
              Available(report) => base.reconcile_products_selection(report)
              Unavailable(_) => LandscapeGraph
            }
          } else {
            base.products_selection
          }
          (base.products_mode, sel, base.pending_today_nav)
        }
      }
      (
        {
          ..base,
          products_mode: next_mode,
          products_selection: next_sel,
          pending_today_nav: next_pending,
        },
        [],
      )
    }
    ProductsFailed(ws_id, reason) =>
      (model.with_products_load(ws_id, Failed(reason)), [])
    WorkListed(project_id, seq, report) =>
      if model.work_epoch(project_id) != seq {
        // Discard stale out-of-order reply for this project without touching other projects.
        (model, [])
      } else {
        (model.with_work_load(project_id, WorkReady(seq, report)), [])
      }
    WorkFailed(project_id, seq, reason) =>
      if model.work_epoch(project_id) != seq {
        (model, [])
      } else {
        let prev_report = model.work_load(project_id).bind(WorkLoad::report)
        (
          model.with_work_load(project_id, WorkFailed(seq, reason, prev_report)),
          [],
        )
      }
    TodayProjectChosen(scope) => {
      guard model.discovery is None &&
        !model.home_scope_locked() &&
        model.demo_project() is None else {
        (model, [])
      }
      if scope is Some(id) && model.find(id) is None {
        return (model, [])
      }
      let base = match (scope, model.selected_review) {
        (Some(id), Some(target)) if id != target.project =>
          model.clear_review_context()
        _ => model
      }
      ({ ..base, today_project: scope, today_selection: None, }, [])
    }
    TodayRunsRequested =>
      (
        model,
        [FocusElementId("mc-today-flight"), ShowElement("mc-today-flight")],
      )
    IssuePlan(event) => model.step_issue(event)
    TodayActionChosen(key) => {
      let fx : Array[Effect] = if model.window is Small {
        [Focus(TodayDetail), ShowElement(FocusTarget::TodayDetail.id())]
      } else {
        // Closing the previous detail can move the selected row above the viewport.
        [ShowElement(FocusTarget::TodaySelection.id())]
      }
      ({ ..model, today_selection: Some(key), }, fx)
    }
    TodayOpenWorkProduct(project_id, workspace_id, work_id, doc_path) => {
      let base = {
        ..model,
        open_place: WorkspaceRoute(project_id, workspace_id),
        strip: Products,
        products_mode: Catalog,
        today_selection: model.today().selected_action.map(a => a.key()),
        return_to_today_work: Some(work_id),
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      let base = { ..base, history: model.history.push(base.nav_target()), }
      match base.products_load(workspace_id) {
        Ready(Available(report)) =>
          match
            resolve_products_selection_for_path(
              report,
              doc_path,
              prefer_capability=false,
            ) {
            Some((mode, sel)) =>
              (
                {
                  ..base,
                  products_mode: mode,
                  products_selection: sel,
                  pending_today_nav: None,
                },
                [],
              )
            None => ({ ..base, pending_today_nav: None, }, [])
          }
        _ => {
          let (loaded, fx) = base.ensure_products(project_id, workspace_id)
          (
            {
              ..loaded,
              pending_today_nav: Some(
                OpenProductPath(
                  workspace=workspace_id,
                  path=doc_path,
                  prefer_capability=false,
                ),
              ),
            },
            fx,
          )
        }
      }
    }
    TodayOpenWorkCapability(project_id, workspace_id, work_id, doc_path) => {
      let base = {
        ..model,
        open_place: WorkspaceRoute(project_id, workspace_id),
        strip: Products,
        products_mode: Capabilities,
        today_selection: model.today().selected_action.map(a => a.key()),
        return_to_today_work: Some(work_id),
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      let base = { ..base, history: model.history.push(base.nav_target()), }
      match base.products_load(workspace_id) {
        Ready(Available(report)) =>
          match
            resolve_products_selection_for_path(
              report,
              doc_path,
              prefer_capability=true,
            ) {
            Some((mode, sel)) =>
              (
                {
                  ..base,
                  products_mode: mode,
                  products_selection: sel,
                  pending_today_nav: None,
                },
                [],
              )
            None => ({ ..base, pending_today_nav: None, }, [])
          }
        _ => {
          let (loaded, fx) = base.ensure_products(project_id, workspace_id)
          (
            {
              ..loaded,
              pending_today_nav: Some(
                OpenProductPath(
                  workspace=workspace_id,
                  path=doc_path,
                  prefer_capability=true,
                ),
              ),
            },
            fx,
          )
        }
      }
    }
    TodayOpenWorkDocument(project_id, workspace_id, work_id, doc_path) => {
      let base = {
        ..model,
        open_place: WorkspaceRoute(project_id, workspace_id),
        strip: Knowledge,
        perspective: Knowledge,
        knowledge_view: KnowledgeBase,
        kb_surface: KbReader,
        today_selection: model.today().selected_action.map(a => a.key()),
        return_to_today_work: Some(work_id),
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      let base = { ..base, history: model.history.push(base.nav_target()), }
      match base.knowledge_load(workspace_id) {
        Ready(kb) =>
          match find_kb_document_by_ref(kb, None, doc_path) {
            Some(doc) => step_alone(base, LiveKbDocSelected(doc.id))
            None => (base, [])
          }
        _ => {
          let (loaded, fx) = base.ensure_knowledge(project_id, workspace_id)
          (
            {
              ..loaded,
              pending_today_nav: Some(
                OpenKnowledgePath(
                  workspace=workspace_id,
                  bundle_label=None,
                  path=doc_path,
                ),
              ),
            },
            fx,
          )
        }
      }
    }
    TodayOpenWorkDecision(project_id, workspace_id, work_id, sub_tab) => {
      let opened = { ..model.decision, sub_tab, from_document: false, }
      let next_dec = match
        model.decision_load(workspace_id).bind(DecisionLoad::report) {
        // Without a change for the work item, the last selected change stays.
        Some(report) =>
          match
            report.items
            .iter()
            .find_first(i => i.slug == work_id || i.item_id == work_id) {
            Some(matched) =>
              opened.with_selected_item(workspace_id, Some(matched.slug))
            None => opened
          }
        None => opened.with_selected_item(workspace_id, Some(work_id))
      }
      let base = {
        ..model,
        open_place: WorkspaceRoute(project_id, workspace_id),
        strip: Delivery,
        delivery_view: DeliveryReview,
        roadmap: { ..model.roadmap, planning: false, },
        perspective: Review,
        review_surface: ReviewDecision,
        decision: next_dec,
        today_selection: model.today().selected_action.map(a => a.key()),
        return_to_today_work: Some(work_id),
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      let base = { ..base, history: model.history.push(base.nav_target()), }
      let (loaded, fx) = base.ensure_workspace_decision(
        project_id, workspace_id,
      )
      (loaded, fx.iter().collect())
    }
    DecisionLoaded(ws_id, seq, report) =>
      (model.step_decision_loaded(ws_id, seq, report), [])
    DecisionFailed(ws_id, seq, message) =>
      if model.connection is Connected {
        (model.step_decision_failed(ws_id, seq, message), [])
      } else {
        (model, [])
      }
    DecisionSubTabChosen(sub_tab) =>
      ({ ..model, decision: { ..model.decision, sub_tab, }, }, [])
    DecisionSubTabMoved(sub_tab) =>
      (
        { ..model, decision: { ..model.decision, sub_tab, }, },
        [FocusElementId(sub_tab.tab_id())],
      )
    DecisionItemSelected(slug) =>
      match model.active_workspace_id() {
        Some(ws) =>
          (
            { ..model, decision: model.decision.with_selected_item(ws, slug), },
            [],
          )
        None => (model, [])
      }
    DecisionFindingSelected(finding_id) =>
      match model.active_workspace_id() {
        Some(ws) =>
          (
            {
              ..model,
              decision: model.decision.with_selected_finding(
                ws,
                Some(finding_id),
              ),
            },
            [],
          )
        None => (model, [])
      }
    DecisionRefreshRequested =>
      match (model.open_id(), model.active_workspace_id()) {
        (Some(project_id), Some(ws_id)) => {
          let (loaded, fx) = model.ensure_workspace_decision(
            project_id,
            ws_id,
            force=true,
          )
          (loaded, fx.iter().collect())
        }
        _ => (model, [])
      }
    ReturnToFocusedTodayWork => {
      let next = {
        ..model,
        strip: Home,
        home_view: Today,
        return_to_today_work: None,
        pending_today_nav: None,
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      (
        next,
        [Focus(TodaySelection), ShowElement(FocusTarget::TodaySelection.id())],
      )
    }
    ProductsOpenLinkedDocument(bundle_label, doc_path) =>
      match model.active_workspace_ref() {
        None => (model, [])
        Some({ project, workspace, }) =>
          match model.knowledge_load(workspace) {
            Ready(kb) =>
              match find_kb_document_by_ref(kb, bundle_label, doc_path) {
                Some(doc) => model.open_kb_document_from_elsewhere(doc.id)
                None => {
                  let (next, fx) = model.do_action(
                    SetKnowledgeView(KnowledgeBase),
                  )
                  (next, fx)
                }
              }
            _ => {
              let (moved, nav_fx) = model.do_action(
                SetKnowledgeView(KnowledgeBase),
              )
              let moved = {
                ..moved,
                kb_surface: KbReader,
                pending_today_nav: Some(
                  OpenKnowledgePath(workspace~, bundle_label~, path=doc_path),
                ),
              }
              let (loaded, kb_fx) = moved.ensure_knowledge(project, workspace)
              (loaded, [..nav_fx, ..kb_fx])
            }
          }
      }
    HomeSubTabMoved(view) => model.do_action(SetHomeView(view))
    ReviewsListed(project_id, seq, report) =>
      if model.reviews_epoch(project_id) != seq {
        (model, [])
      } else {
        let updated = model.with_reviews_load(
          project_id,
          ReviewsReady(seq, report),
        )
        let next_rev = match updated.selected_review {
          Some(sel) if sel.project == project_id &&
            sel.workspace == report.workspace =>
            match
              report.requests.iter().find_first(r => r.id == sel.request_id) {
              Some(req) => Some(req.revision)
              None => updated.selected_review_revision
            }
          _ => updated.selected_review_revision
        }
        ({ ..updated, selected_review_revision: next_rev, }, [])
      }
    ReviewsFailed(project_id, seq, reason) =>
      if model.reviews_epoch(project_id) != seq {
        (model, [])
      } else {
        let prev = model.reviews_load(project_id).bind(ReviewsLoad::report)
        (
          model.with_reviews_load(project_id, ReviewsFailed(seq, reason, prev)),
          [],
        )
      }
    ReviewSelected(target, revision) => {
      let same = model.selected_review == Some(target)
      (
        {
          ..model,
          selected_review: Some(target),
          selected_review_revision: Some(revision),
          review_draft_note: if same {
            model.review_draft_note
          } else {
            ""
          },
          review_submit_state: if same {
            model.review_submit_state
          } else {
            SubmitIdle
          },
          pending_review_submit: if same {
            model.pending_review_submit
          } else {
            None
          },
          review_details_expanded: if same {
            model.review_details_expanded
          } else {
            false
          },
        },
        [],
      )
    }
    ReviewComparisonOpened(target, revision) => {
      let same = model.selected_review == Some(target)
      (
        {
          ..model,
          home_view: MyReviews,
          selected_review: Some(target),
          selected_review_revision: Some(revision),
          approval_view_open: true,
          review_draft_note: if same {
            model.review_draft_note
          } else {
            ""
          },
          review_submit_state: if same {
            model.review_submit_state
          } else {
            SubmitIdle
          },
          pending_review_submit: if same {
            model.pending_review_submit
          } else {
            None
          },
        },
        [],
      )
    }
    ReviewComparisonClosed => {
      let focus_fx : Array[Effect] = match model.selected_review {
        Some(target) => [Focus(ReviewItem(target))]
        None => []
      }
      ({ ..model, approval_view_open: false, }, focus_fx)
    }
    ReviewDetailsToggled =>
      (
        { ..model, review_details_expanded: !model.review_details_expanded, },
        [],
      )
    ReviewDraftChanged(text) =>
      (
        {
          ..model,
          review_draft_note: text,
          // Keep the in-flight operation correlated while a submission is in
          // flight so its reply always settles `review_submit_state`; outside
          // `Submitting`, editing the note clears any failed-retry key so the
          // edited submission uses a fresh `idempotency_key`.
          pending_review_submit: if model.review_submit_state
            is Submitting(_, _) {
            model.pending_review_submit
          } else {
            None
          },
        },
        [],
      )
    ReviewResponseSubmitted(target, revision, kind) => {
      // Reuse the exact same idempotency_key when retrying an identical failed
      // operation so lost-reply retries never append duplicate history lines.
      let (op_id, next_seq, key) = match model.pending_review_submit {
        Some(prev) if prev.target == target &&
          prev.expected_revision == revision &&
          prev.kind == kind &&
          prev.note == model.review_draft_note =>
          (prev.op_id, model.review_submit_seq, prev.idempotency_key)
        _ => {
          let seq = model.review_submit_seq + 1
          let nonce = if model.client_nonce.trim().is_empty() {
            "session"
          } else {
            model.client_nonce.trim().to_owned()
          }
          (seq, seq, "ui-\{nonce}-\{seq}")
        }
      }
      let cmd : @app.SubmitReviewResponse = {
        workspace: { project: target.project, workspace: target.workspace, },
        request_id: target.request_id,
        expected_revision: revision,
        idempotency_key: key,
        response_kind: kind,
        note: model.review_draft_note,
      }
      let pending : PendingReviewSubmit = {
        op_id,
        target,
        expected_revision: revision,
        kind,
        note: model.review_draft_note,
        idempotency_key: key,
      }
      (
        {
          ..model,
          selected_review: Some(target),
          selected_review_revision: Some(revision),
          review_submit_seq: next_seq,
          pending_review_submit: Some(pending),
          review_submit_state: Submitting(target.request_id, kind),
        },
        [Call(SubmitReviewResponse(op_id, target, cmd))],
      )
    }
    ReviewResponseReplied(op_id, target, reply) => {
      let is_active_op = match model.pending_review_submit {
        Some(p) => p.op_id == op_id && p.target == target
        None => false
      }
      // A response to an abandoned decision must not replace a newer report.
      guard is_active_op else {
        // A decision can finish after the user selects a different request.
        // Fetch again, superseding any read started before that decision.
        if (reply is Accepted(..) || reply is Duplicate(..)) &&
          model.find(target.project) is Some(_) {
          return model.ask_home_reviews(
            [target.project],
            force=true,
            supersede=true,
          )
        }
        return (model, [])
      }
      let is_selected = model.selected_review == Some(target)
      match reply {
        Accepted(record~, report~) | Duplicate(record~, report~) => {
          // Advance the project's reviews read epoch so an older in-flight
          // `list_workspace_reviews` call cannot overwrite this newer report.
          let next_epoch = model.reviews_epoch(target.project) + 1
          let updated = model
            .with_reviews_epoch(target.project, next_epoch)
            .with_reviews_load(target.project, ReviewsReady(next_epoch, report))
          (
            {
              ..updated,
              pending_review_submit: None,
              review_draft_note: if is_selected {
                ""
              } else {
                updated.review_draft_note
              },
              review_submit_state: if is_selected {
                let label = record.response_kind.label()
                Submitted(
                  if reply is Duplicate(..) {
                    label + " (already recorded)"
                  } else {
                    label
                  },
                  record.artifact_revision,
                )
              } else {
                updated.review_submit_state
              },
            },
            [],
          )
        }
        StaleRevision(expected~, received~, report~) => {
          // Keep user's draft note intact, advance read epoch, refresh active
          // revision ONLY if still selected/correlated, and NEVER auto-submit!
          let next_epoch = model.reviews_epoch(target.project) + 1
          let updated = model
            .with_reviews_epoch(target.project, next_epoch)
            .with_reviews_load(target.project, ReviewsReady(next_epoch, report))
          (
            {
              ..updated,
              pending_review_submit: None,
              selected_review_revision: if is_selected {
                Some(expected)
              } else {
                updated.selected_review_revision
              },
              review_submit_state: if is_selected {
                StaleRevisionNotice(expected~, received~)
              } else {
                updated.review_submit_state
              },
            },
            [],
          )
        }
        IdempotencyConflict(reason~, ..) =>
          (
            {
              ..model,
              pending_review_submit: None,
              review_submit_state: if is_selected {
                SubmitError(reason)
              } else {
                model.review_submit_state
              },
            },
            [],
          )
        AuthorityDenied(reason~) =>
          (
            {
              ..model,
              pending_review_submit: None,
              review_submit_state: if is_selected {
                SubmitError(reason)
              } else {
                model.review_submit_state
              },
            },
            [],
          )
        Unavailable(reason~) =>
          (
            {
              ..model,
              review_submit_state: if is_selected {
                SubmitError(reason)
              } else {
                model.review_submit_state
              },
            },
            [],
          )
      }
    }
    ReviewResponseFailed(op_id, target, reason) => {
      // Retain `pending_review_submit` so an immediate retry sends the exact
      // same idempotency_key after a lost reply!
      let is_active_op = match model.pending_review_submit {
        Some(p) => p.op_id == op_id && p.target == target
        None => false
      }
      let is_selected = model.selected_review == Some(target)
      (
        {
          ..model,
          review_submit_state: if is_active_op && is_selected {
            SubmitError(reason)
          } else {
            model.review_submit_state
          },
        },
        [],
      )
    }
    ReviewOpenLinkedProduct(project_id, workspace_id, target_name, is_cap) => {
      let base = {
        ..model,
        open_place: WorkspaceRoute(project_id, workspace_id),
        strip: Products,
        products_mode: if is_cap {
          Capabilities
        } else {
          Catalog
        },
        settings: Closed,
        sidebar_hover: None,
        live_inspector: LiveInspectorClosed,
      }
      let base = { ..base, history: model.history.push(base.nav_target()), }
      match base.products_load(workspace_id) {
        Ready(Available(report)) =>
          match
            resolve_products_selection_for_path(
              report,
              target_name,
              prefer_capability=is_cap,
            ) {
            Some((mode, sel)) =>
              ({ ..base, products_mode: mode, products_selection: sel, }, [])
            None => (base, [])
          }
        _ => base.ensure_products(project_id, workspace_id)
      }
    }
    ProductsModeTabMoved(mode) => {
      let (next, fx) = model.do_action(SetProductsMode(mode))
      (next, [..fx, Focus(ProductsModeTab(mode))])
    }
    ProductsSelectionChosen(selection) => {
      let pa = model.products_authoring
      let clear_draft = !(selection is CreateDraft ||
        selection is EditDraft(_, _))
      let next_mode : ProductsMode = match selection {
        SelectedCapability(_, _) => Capabilities
        LandscapeGraph
        | SelectedProduct(_, _)
        | SelectedStandaloneComponent(_, _) => Catalog
        _ => model.products_mode.for_catalog()
      }
      (
        {
          ..model,
          products_mode: next_mode,
          products_selection: selection,
          products_authoring: {
            ..pa,
            new_menu_open: false,
            draft: if clear_draft {
              None
            } else {
              pa.draft
            },
            studio_tab: if clear_draft {
              Form
            } else {
              pa.studio_tab
            },
            preview_load: if clear_draft {
              PreviewIdle
            } else {
              pa.preview_load
            },
            error: None,
            notice: None,
            fingerprint_conflict: None,
            children_prompt: None,
            purge_confirm: ConfirmNone,
          },
        },
        [],
      )
    }
    ProductDetailTabChosen(tab) => ({ ..model, product_detail_tab: tab, }, [])
    ProductsRefreshRequested =>
      match model.active_workspace_ref() {
        Some({ project, workspace, }) =>
          model.ensure_products(project, workspace, force=true)
        None => (model, [])
      }
    ProductsAction(action) => step_products_msg(model, action)
    Roadmap(action) => step_roadmap(model, action)
    Campaigns(action) => step_campaigns(model, action)
    LedgerRepair(action) => step_ledger_repair(model, action)
    LedgerCheckChanged(check) => model.handle_ledger_check_changed(check)
    ProductPreviewReplied(ws_id, seq, preview) =>
      step_product_preview_replied(model, ws_id, seq, preview)
    ProductPreviewFailed(ws_id, seq, reason) =>
      step_product_preview_failed(model, ws_id, seq, reason)
    FormAssistAction(action) => step_form_assist_msg(model, action)
    FormAssistProvidersLoaded(gen, providers) =>
      (model.handle_form_assist_providers_loaded(gen, providers), [])
    FormAssistProvidersFailed(gen, reason) =>
      (model.handle_form_assist_providers_failed(gen, reason), [])
    ProductAssistSubsetPreviewReplied(ws_id, seq, preview) =>
      model.handle_form_assist_subset_preview_replied(ws_id, seq, preview)
    ProductAssistSubsetPreviewFailed(ws_id, seq, reason) =>
      model.handle_form_assist_subset_preview_failed(ws_id, seq, reason)
    ProductMutationReplied(ws_id, reply) =>
      step_product_mutation_replied(model, ws_id, reply)
    ProductMutationFailed(ws_id, reason) =>
      step_product_mutation_failed(model, ws_id, reason)
    ConfigFilesLoaded(req_ws, files) => {
      guard req_ws == model.active_workspace_ref() else { return (model, []) }
      let next_scope = if model.active_workspace_ref() is None &&
        (
          model.config_editor_scope == Project ||
          model.config_editor_scope == LocalOverride
        ) {
        @app.ConfigFileScope::User
      } else {
        model.config_editor_scope
      }
      let next_surface : MainCanvasSurface = match model.main_surface {
        ConfigEditorSurface(_) => ConfigEditorSurface(next_scope)
        _ => model.main_surface
      }
      let loaded : Model = {
        ..model,
        config_files: Ready(files),
        config_editor_scope: next_scope,
        main_surface: next_surface,
        config_editor_version: model.config_editor_version + 1,
        pending_config_problem: None,
        nav_panel_placement: files.effective_ui.nav_panel,
        panel_docks: files.effective_ui.panels,
        dictionary_display: files.effective_ui.dictionary,
        ui_config: Ready(files.effective_ui),
      }
      let verified : Model = match model.pending_config_problem {
        Some(pending) if !loaded.config_scope_matches_subject(
            pending.scope,
            Configuration(path=pending.path),
          ) => {
          let has_draft = loaded.config_editor_drafts
            .iter()
            .any(pair => pair.0 == pending.scope)
          let reverted_surface = if loaded.main_surface ==
            ConfigEditorSurface(pending.scope) &&
            !has_draft {
            MainCanvasSurface::PerspectiveSurface
          } else {
            loaded.main_surface
          }
          {
            ..loaded,
            main_surface: reverted_surface,
            focused_config_line: None,
          }
        }
        _ => loaded
      }
      (verified, [])
    }
    ConfigFilesFailed(req_ws, reason) => {
      guard req_ws == model.active_workspace_ref() else { return (model, []) }
      (
        { ..model, config_files: Failed(reason), pending_config_problem: None, },
        [],
      )
    }
    ConfigFileSaved(req_ws, scope, submitted_content, files) => {
      guard req_ws == model.active_workspace_ref() else { return (model, []) }
      let saved_path = files.entries
        .iter()
        .find_first(e => e.scope == scope)
        .bind(e => e.path)
        .unwrap_or(scope.label())
      let current_text = model.config_editor_text(scope)
      let has_newer_edits = current_text != submitted_content
      let base = {
        ..model,
        config_files: Ready(files),
        nav_panel_placement: files.effective_ui.nav_panel,
        panel_docks: files.effective_ui.panels,
        dictionary_display: files.effective_ui.dictionary,
        ui_config: Ready(files.effective_ui),
        config_file_save: ConfigFileSaved(scope, saved_path),
      }.cleared_hidden_intrinsic_selection()
      let updated = if has_newer_edits {
        // Preserve edits typed while the save RPC was in flight without
        // bumping `config_editor_version` (so CodeMirror keeps the live buffer).
        base.with_config_draft(scope, current_text)
      } else {
        {
          ..base.without_config_draft(scope),
          config_editor_version: model.config_editor_version + 1,
        }
      }
      let updated : Model = match req_ws {
        Some(ws_ref) =>
          {
            ..updated,
            rule_plans: updated.rule_plans.invalidate_workspace(
              ws_ref.workspace,
            ),
          }
        None => updated
      }
      let (next, src_effects) = updated.ensure_active_sources(force=true)
      (next, src_effects)
    }
    ConfigFileSaveFailed(req_ws, reason) => {
      guard req_ws == model.active_workspace_ref() else { return (model, []) }
      ({ ..model, config_file_save: ConfigFileSaveFailed(reason), }, [])
    }
    ConfigEditorScopeChosen(scope) => {
      let next_surface : MainCanvasSurface = match model.main_surface {
        ConfigEditorSurface(_) => ConfigEditorSurface(scope)
        _ => model.main_surface
      }
      let next_save = match model.config_file_save {
        ConfigFileSaving(_) => model.config_file_save
        _ => ConfigFileSaveIdle
      }
      (
        {
          ..model,
          config_editor_scope: scope,
          main_surface: next_surface,
          config_editor_version: model.config_editor_version + 1,
          config_file_save: next_save,
          focused_config_line: None,
          pending_config_problem: None,
        },
        [],
      )
    }
    ConfigEditorEdited(text) => {
      // Retain in-flight `ConfigFileSaving(_)` state so keystrokes typed while
      // a save is pending do not bypass the duplicate-save guard.
      let next_save = match model.config_file_save {
        ConfigFileSaving(_) => model.config_file_save
        _ => ConfigFileSaveIdle
      }
      (
        {
          ..model.with_config_draft(model.config_editor_scope, text),
          config_file_save: next_save,
          focused_config_line: None,
          pending_config_problem: None,
        },
        [],
      )
    }
    ConfigEditorReverted =>
      (
        {
          ..model.without_config_draft(model.config_editor_scope),
          config_editor_version: model.config_editor_version + 1,
          config_file_save: ConfigFileSaveIdle,
        },
        [],
      )
    ConfigEditorTemplateInserted => {
      let scope = model.config_editor_scope
      let format = match model.config_file_entry(scope) {
        Some(entry) => entry.format
        None => Toml
      }
      let tpl = starter_config_template(scope, format)
      (
        {
          ..model.with_config_draft(scope, tpl),
          config_editor_version: model.config_editor_version + 1,
          config_file_save: ConfigFileSaveIdle,
        },
        [],
      )
    }
    SaveConfigFileRequested => {
      guard model.connection is Connected else {
        return (
          {
            ..model,
            config_file_save: ConfigFileSaveFailed(
              "Reconnect to Mission Control before saving configuration.",
            ),
          },
          [],
        )
      }
      if model.config_file_save is ConfigFileSaving(_) {
        return (model, [])
      }
      let scope = model.config_editor_scope
      let workspace = model.active_workspace_ref()
      if (scope == Project || scope == LocalOverride) && workspace is None {
        return (
          {
            ..model,
            config_file_save: ConfigFileSaveFailed(
              "Open a project workspace before saving \{scope.label()} configuration.",
            ),
          },
          [],
        )
      }
      guard model.config_files is Ready(_) &&
        model.config_editor_can_edit(scope) else {
        return (
          {
            ..model,
            config_file_save: ConfigFileSaveFailed(
              "Cannot save \{scope.label()} configuration until the file has finished loading and is writable.",
            ),
          },
          [],
        )
      }
      let content = model.config_editor_text(scope)
      (
        { ..model, config_file_save: ConfigFileSaving(scope), },
        [Call(SaveConfigFile({ workspace, scope, content, }))],
      )
    }
    SecondarySidebarResized(secondary_sidebar_width) =>
      if secondary_sidebar_width == model.secondary_sidebar_width {
        (model, [])
      } else {
        (
          { ..model, secondary_sidebar_width, },
          [StoreSecondarySidebarWidth(secondary_sidebar_width)],
        )
      }
    CompanionPanelToggled => {
      let companion_panel = model.companion_panel.other()
      ({ ..model, companion_panel, }, [StoreCompanionPanel(companion_panel)])
    }
    WordWrapToggled => {
      let word_wrap = model.word_wrap.other()
      ({ ..model, word_wrap, }, [StoreWordWrap(word_wrap)])
    }
    WordWrapChosen(word_wrap) =>
      if word_wrap == model.word_wrap {
        (model, [])
      } else {
        ({ ..model, word_wrap, }, [StoreWordWrap(word_wrap)])
      }
    SpeechRateChosen(speech_rate) =>
      if speech_rate == model.speech_rate {
        (model, [])
      } else {
        let updated = { ..model, speech_rate, }
        updated.restart_speaking_if_active([StoreSpeechRate(speech_rate)])
      }
    VoiceChoiceChosen(voice_choice) =>
      if voice_choice == model.voice_choice {
        (model, [])
      } else {
        let updated = { ..model, voice_choice, }
        updated.restart_speaking_if_active([StoreVoiceChoice(voice_choice)])
      }
    VoiceQueryChanged(voice_query) => ({ ..model, voice_query, }, [])
    VoiceLangFilterChosen(voice_lang_filter) =>
      ({ ..model, voice_lang_filter, }, [])
    SpeechAvailabilityReported(availability) =>
      model.apply_speech_availability(availability)
    NarrationStartRequested(script, target) =>
      model.start_narration(script, target)
    NarrationPauseRequested => model.pause_narration()
    NarrationResumeRequested => model.resume_narration()
    NarrationStopRequested => {
      let restore_target : FocusTarget? = if model.narration.is_active() {
        match model.settings {
          Open(Reading) => Some(SettingsTestVoiceButton)
          _ => Some(ReaderListenButton)
        }
      } else {
        None
      }
      let (next, effects) = model.stop_narration(clear_error=true)
      match restore_target {
        Some(target) => (next, [..effects, Focus(target)])
        None => (next, effects)
      }
    }
    NarrationStepSection(direction) => model.step_narration_section(direction)
    SpeechChunkEnded(session_id, chunk_index) =>
      model.advance_narration_chunk(session_id, chunk_index)
    SpeechChunkFailed(session_id, chunk_index, message) =>
      model.fail_narration(session_id, chunk_index, message)
    DiagramZoomChanged(diagram_id, zoom) => {
      let next : Array[(String, DiagramZoom)] = []
      for pair in model.diagram_zooms {
        if pair.0 != diagram_id {
          next.push(pair)
        }
      }
      if !(zoom is Fit) {
        next.push((diagram_id, zoom))
      }
      ({ ..model, diagram_zooms: ReadOnlyArray::from_array(next), }, [])
    }
    DiagramOverlayOpened(overlay) =>
      (
        { ..model, diagram_overlay: Some(overlay), },
        [FocusElementId(DiagramOverlayCanvasId)],
      )
    DiagramOverlayClosed => ({ ..model, diagram_overlay: None, }, [])
    DiagramOverlayZoomChanged(zoom) =>
      match model.diagram_overlay {
        Some(overlay) =>
          ({ ..model, diagram_overlay: Some({ ..overlay, zoom, }), }, [])
        None => (model, [])
      }
    PickBrandImageRequested => (model, [PickBrandImage])
    CopyCodeRequested(text, btn_id) => (model, [CopyText(text, btn_id)])
    DiagnosticsLoaded(snapshot) =>
      (
        { ..model, diagnostics: model.diagnostics.apply_snapshot(snapshot), },
        [],
      )
    DiagnosticsFailed(_) =>
      ({ ..model, diagnostics: { ..model.diagnostics, loading: false, }, }, [])
    DiagnosticRecorded(entry) =>
      ({ ..model, diagnostics: model.diagnostics.record_server(entry), }, [])
    DiagnosticsClosed =>
      if model.diagnostics.open {
        (
          {
            ..model,
            diagnostics: {
              ..model.diagnostics,
              open: false,
              instance_action: NoInstanceAction,
            },
          },
          [KeepFocus],
        )
      } else {
        (model, [])
      }
    DiagnosticsRefreshRequested =>
      if model.connection is Connected {
        match model.diagnostics.tab {
          Problems => model.refresh_problems()
          EventStream =>
            (
              { ..model, diagnostics: { ..model.diagnostics, loading: true, }, },
              [Call(ReadDiagnostics)],
            )
          ActivityMonitor =>
            (
              {
                ..model,
                diagnostics: {
                  ..model.diagnostics,
                  activity_loading: true,
                  activity_error: None,
                },
              },
              [Call(ReadActivity)],
            )
        }
      } else {
        (model, [])
      }
    // A tab starts the call of its content when the user selects it: the
    // drawer can be open on `Problems`, with no diagnostics call (design UI-6
    // of `add-problems-panel`).
    DiagnosticsTabChosen(tab) => {
      let connected = model.connection is Connected
      let fetch_activity = tab is ActivityMonitor && connected
      let fetch_events = tab is EventStream &&
        connected &&
        !(model.diagnostics.tab is EventStream)
      let next_diag : DiagnosticsState = {
        ..model.diagnostics.with_tab(tab),
        loading: fetch_events || model.diagnostics.loading,
        activity_loading: if fetch_activity {
          true
        } else {
          model.diagnostics.activity_loading
        },
        activity_error: if fetch_activity {
          None
        } else {
          model.diagnostics.activity_error
        },
        instance_action: NoInstanceAction,
      }
      let next = { ..model, diagnostics: next_diag, }
      match tab {
        Problems =>
          match (next.open_id(), next.active_workspace_value()) {
            (Some(project_id), Some(ws)) => {
              let (m1, e1) = next.ensure_problems(project_id, ws.id)
              let (m2, e2) = m1.ensure_problem_destinations(project_id, ws.id)
              (m2, [..e1, ..e2])
            }
            _ => (next, [])
          }
        EventStream =>
          (next, if fetch_events { [Call(ReadDiagnostics)] } else { [] })
        ActivityMonitor =>
          (next, if fetch_activity { [Call(ReadActivity)] } else { [] })
      }
    }
    DiagnosticsTabKeyMoved(tab) => {
      let (next, effects) = step_alone(model, DiagnosticsTabChosen(tab))
      (next, [..effects, Focus(BottomPanelTab(tab))])
    }
    ProblemsLoaded(workspace, generation, reply) => {
      let next = model.problems_replied(workspace, generation, reply)
      if next.problems != model.problems &&
        next.active_workspace_id() == Some(workspace) &&
        next.problems.pending_direction is Some(forward) {
        let ready = {
          ..next,
          problems: { ..next.problems, pending_direction: None, },
        }
        if ready.diagnostics.shows_problems() {
          return ready.go_to_problem(forward~)
        }
        return (ready, [])
      }
      (next, [])
    }
    ProblemsFailed(workspace, generation, reason) =>
      (
        {
          ..model,
          problems: model.problems.refused(workspace, generation, reason),
        },
        [],
      )
    ProblemsRefreshDue => model.problems_refresh_due()
    ProblemsSeverityToggled(severity) =>
      (
        {
          ..model,
          problems: {
            ..model.problems,
            severities: model.problems.severities.toggled(severity),
          },
        },
        [],
      )
    ProblemsQueryChanged(query) =>
      ({ ..model, problems: { ..model.problems, query, }, }, [])
    ProblemsFiltersCleared =>
      (
        {
          ..model,
          problems: {
            ..model.problems,
            severities: SeverityFilter(),
            query: "",
          },
        },
        [],
      )
    ProblemsGroupCollapseSet(subject, collapsed) =>
      model.set_problem_group_collapsed(subject, collapsed)
    ProblemsAllCollapsed => (model.collapse_all_problem_groups(), [])
    ProblemsFocusMoved(item) => model.move_problems_focus(item)
    FindingActivated(problem) => model.open_problem(problem)
    CloseWorkspaceSource => ({ ..model, main_surface: PerspectiveSurface, }, [])
    WorkspaceSourceRead(req, result) => {
      guard model.main_surface is WorkspaceSource(current, None) &&
        current == req &&
        model.active_workspace_ref() == Some(req.workspace) else {
        return (model, [])
      }
      let effects = match (result, req.line) {
        (Ok(source), Some(line)) => {
          let line_count = @text.document_text(source).lines().length()
          if line >= 1 && line <= line_count {
            [ScrollToSourceLine(line - 1)]
          } else {
            []
          }
        }
        _ => []
      }
      ({ ..model, main_surface: WorkspaceSource(req, Some(result)), }, effects)
    }
    ProblemActivated(key) => model.activate_problem(key)
    ProblemRuleOpened(rule_name, subject) =>
      model.open_problem_rule(rule_name, subject)
    ActivityPaneChosen(pane) =>
      (
        { ..model, diagnostics: { ..model.diagnostics, activity_pane: pane, }, },
        [],
      )
    ActivityLoaded(snapshot) =>
      (
        { ..model, diagnostics: model.diagnostics.apply_activity(snapshot), },
        [],
      )
    ActivityFailed(err) =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            activity_loading: false,
            activity_error: Some(err),
          },
        },
        [],
      )
    ActivityRefreshRequested =>
      if model.connection is Connected {
        (
          {
            ..model,
            diagnostics: {
              ..model.diagnostics,
              activity_loading: true,
              activity_error: None,
            },
          },
          [Call(ReadActivity)],
        )
      } else {
        (model, [])
      }
    StopInstancePrompted(name) =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: ConfirmStop(name),
            activity_notice: None,
          },
        },
        [],
      )
    StopInstanceCancelled =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: NoInstanceAction,
          },
        },
        [],
      )
    StopInstanceConfirmed(name) =>
      if model.connection is Connected {
        (
          {
            ..model,
            diagnostics: {
              ..model.diagnostics,
              instance_action: Stopping(name),
              activity_error: None,
              activity_notice: None,
            },
          },
          [Call(StopInstance(name))],
        )
      } else {
        (model, [])
      }
    InstanceStopped(result) => {
      let should_refresh = model.connection is Connected &&
        result.instance != model.instance
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: NoInstanceAction,
            activity_loading: should_refresh,
            activity_notice: Some(result.message),
            activity_error: if result.stopped {
              None
            } else {
              Some(result.message)
            },
          },
        },
        if should_refresh {
          [Call(ReadActivity)]
        } else {
          []
        },
      )
    }
    InstanceStopFailed(_, err) =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: NoInstanceAction,
            activity_error: Some(err),
          },
        },
        [],
      )
    InstanceLaunchRequested(name) =>
      if model.connection is Connected {
        (
          {
            ..model,
            diagnostics: {
              ..model.diagnostics,
              instance_action: Launching(name),
              activity_error: None,
              activity_notice: None,
            },
          },
          [Call(LaunchInstanceLink(name))],
        )
      } else {
        (model, [])
      }
    InstanceLaunchLinkReady(result) =>
      match LocalLaunchUrl::parse(result.url) {
        Some(url) =>
          (
            {
              ..model,
              diagnostics: {
                ..model.diagnostics,
                instance_action: NoInstanceAction,
                activity_error: None,
                activity_notice: Some(
                  "Launched web client for \{result.instance.to_string()}.",
                ),
              },
            },
            [OpenLocalTab(result.instance, url)],
          )
        None =>
          (
            {
              ..model,
              diagnostics: {
                ..model.diagnostics,
                instance_action: NoInstanceAction,
                activity_error: Some(
                  "Refused to open non-local launch URL for \{result.instance.to_string()}.",
                ),
              },
            },
            [],
          )
      }
    InstanceLaunchFailed(name, err) =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: NoInstanceAction,
            activity_error: Some("Could not open \{name.to_string()}: \{err}"),
          },
        },
        [],
      )
    InstanceTabBlocked(name, url) =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: LaunchBlocked(name, url),
            activity_notice: Some(
              "Browser blocked opening a new tab for \{name.to_string()}. Click below to open it:",
            ),
          },
        },
        [],
      )
    InstanceLaunchLinkDismissed =>
      (
        {
          ..model,
          diagnostics: {
            ..model.diagnostics,
            instance_action: NoInstanceAction,
          },
        },
        [],
      )
    DiagnosticsFilterChosen(filter) =>
      ({ ..model, diagnostics: { ..model.diagnostics, filter, }, }, [])
    DiagnosticsQueryChanged(query) =>
      ({ ..model, diagnostics: { ..model.diagnostics, query, }, }, [])
    DiagnosticsPauseToggled =>
      ({ ..model, diagnostics: model.diagnostics.toggle_pause(), }, [])
    DiagnosticsCleared =>
      ({ ..model, diagnostics: model.diagnostics.clear_client(), }, [])
    DiagnosticsResized(height) =>
      ({ ..model, diagnostics: model.diagnostics.resize(height), }, [])
    DiagnosticsHeightReset =>
      ({ ..model, diagnostics: model.diagnostics.reset_height(), }, [])
    DiagnosticsMaximizeToggled =>
      (
        {
          ..model,
          sidebar_hover: None,
          diagnostics: model.diagnostics.toggle_maximize(),
        },
        [],
      )
    BrowseCheckouts(p) => model.read_choices(p, None, Discover)
    ChoicesRead(req_id, id, c) => {
      guard model.find(id) is Some(p) else { return (model, []) }
      if req_id == 0L {
        guard c.pending &&
          p.registration is Some(reg) &&
          reg.pending &&
          reg.revision == c.revision &&
          model.dialog is NoDialog &&
          model.open_id() == Some(id) else {
          return (model, [])
        }
        return model.open_dialog(
          WorkspaceLifecycleDialog({
            kind: ReviewSaved(p, c, []),
            phase: WsEditing,
          }),
        )
      }
      guard model.dialog
        is WorkspaceLifecycleDialog(
          { kind: ReadingChoices(_, target, expected), .. },
        ) &&
        expected == req_id else {
        return (model, [])
      }
      let kind : WorkspaceDialogKind = match target {
        Some(w) => Forget(p, w, c.revision)
        None if model.discovery == Some(id) &&
          model.selected_run is Some(BranchRun(branch)) => {
          let name = branch.to_string()
          if c.paths.iter().find_first(w => w.branch == Some(name))
            is Some(checkout) {
            Register(p, c, checkout.path, None, checkout.branch)
          } else {
            Register(
              p,
              c,
              "",
              c.branches.iter().find_first(b => b.name == name),
              None,
            )
          }
        }
        None => Register(p, c, "", None, None)
      }
      (
        {
          ..model,
          dialog: WorkspaceLifecycleDialog({ kind, phase: WsEditing, }),
        },
        [FocusElementId(workspace_dialog_primary_input_id)],
      )
    }
    ToggleSaved(path) =>
      model.edit_membership(kind => {
        match kind {
          ReviewSaved(p, c, paths) =>
            ReviewSaved(
              p,
              c,
              if paths.contains(path) {
                paths.filter(v => v != path)
              } else {
                ReadOnlyArray::from_array([..paths, path])
              },
            )
          _ => kind
        }
      })
    ChooseCheckout(w) =>
      model.edit_membership(kind => {
        match kind {
          Register(p, c, _, _, _) => Register(p, c, w.path, None, w.branch)
          _ => kind
        }
      })
    ChooseLocalBranch(branch) =>
      model.edit_membership(kind => {
        match kind {
          Register(p, c, _, _, _) => Register(p, c, "", branch, None)
          _ => kind
        }
      })
    WorkspaceDialogPathTyped(path) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.with_path(path)),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogBranchTyped(branch) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.with_branch(branch)),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogStartPointTyped(start_point) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(
                state.with_start_point(start_point),
              ),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogNewBranchTyped(new_branch) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(
                state.with_new_branch(new_branch),
              ),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogTargetTyped(target) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.with_target(target)),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogHardToggled(hard) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.with_hard(hard)),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogForceToggled(force) =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.with_force(force)),
            },
            [],
          )
        _ => (model, [])
      }
    WorkspaceDialogSubmitted =>
      match model.dialog {
        WorkspaceLifecycleDialog(state) => {
          guard !(state.phase is WsSubmitting(_)) &&
            model.connection is Connected else {
            return (model, [])
          }
          if state.kind is DeleteWorktree(project~, workspace~, ..) &&
            !model.can_delete(project, workspace) {
            return (
              {
                ..model,
                dialog: WorkspaceLifecycleDialog(
                  state.refused(
                    "The project's default workspace cannot be deleted.",
                  ),
                ),
              },
              [],
            )
          }
          let req_id = model.next_mutation_id
          match state.build_call(request_id=req_id) {
            Ok(call) =>
              (
                {
                  ..model,
                  next_mutation_id: req_id + 1L,
                  dialog: WorkspaceLifecycleDialog(
                    state.submitting(request_id=req_id),
                  ),
                },
                [Call(call)],
              )
            Err(message) =>
              (
                {
                  ..model,
                  dialog: WorkspaceLifecycleDialog(state.refused(message)),
                },
                [],
              )
          }
        }
        _ => (model, [])
      }
    WorkspaceMutated(req_id, mutation) => {
      let matched_dialog = match model.dialog {
        WorkspaceLifecycleDialog(state) => state.phase == WsSubmitting(req_id)
        _ => false
      }
      let (base, close_effects) = if matched_dialog {
        model.close_dialog()
      } else {
        (model, [])
      }
      let (reconciled, ws_effects) = base.apply_workspaces(
        mutation.project,
        mutation.workspaces,
      )
      let effects : Array[Effect] = [..close_effects, ..ws_effects]
      let mut final_model = reconciled
      if matched_dialog &&
        (mutation.action == "create" || mutation.action == "bind") &&
        mutation.workspace is Some(new_ws) {
        let (opened, open_effects) = final_model.show_workspace(
          mutation.project,
          new_ws,
          record=true,
        )
        final_model = opened
        effects.append(open_effects)
      } else if mutation.action == "reset" && mutation.workspace is Some(ws_id) {
        final_model = {
          ..final_model,
          rule_plans: final_model.rule_plans.invalidate_workspace(ws_id),
        }
        if final_model.active_workspace_id() == Some(ws_id) {
          let (refreshed, refresh_effects) = final_model.ensure_sources(
            mutation.project,
            ws_id,
            force=true,
          )
          final_model = refreshed
          effects.append(refresh_effects)
        }
      }
      (final_model, effects)
    }
    WorkspaceMutationFailed(req_id, message) =>
      match model.dialog {
        WorkspaceLifecycleDialog(
          { kind: ReadingChoices(p, None, expected), .. },
        ) if expected == req_id =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(
                manual_registration(p).refused(message),
              ),
            },
            [],
          )
        WorkspaceLifecycleDialog(state) if state.phase == WsSubmitting(req_id) ||
          (state.kind is ReadingChoices(_, _, req_id2) && req_id2 == req_id) =>
          (
            {
              ..model,
              dialog: WorkspaceLifecycleDialog(state.refused(message)),
            },
            [],
          )
        _ => (model.show_failure(message), [])
      }
    SidebarHoverShown(popover) =>
      if model.dialog is NoDialog && model.settings is Closed {
        ({ ..model, sidebar_hover: Some(popover), }, [])
      } else {
        (model, [])
      }
    SidebarHoverCleared =>
      if model.sidebar_hover is Some(_) {
        ({ ..model, sidebar_hover: None, }, [])
      } else {
        (model, [])
      }
    AgentCatalogReply(gen, reply) =>
      if gen == model.agents.generation {
        step_alone(model, reply)
      } else {
        (model, [])
      }
    AgentSearchTyped(search) =>
      ({ ..model, agents: { ..model.agents, search, }, }, [])
    AgentArchivedTab(archived_tab) =>
      ({ ..model, agents: { ..model.agents, archived_tab, }, }, [])
    AgentArchiveLoaded(ws, gen, ids) => {
      guard model.active_agent_workspace_id() == Some(ws) &&
        model.agents.generation == gen &&
        !model.agents.archive_cache.iter().any(pair => pair.0 == ws) else {
        return (model, [])
      }
      ({ ..model, agents: model.agents.with_archive(ws, ids), }, [])
    }
    AgentArchiveChanged(sid, archived_tab) => {
      let a = model.agents
      guard model.active_agent_workspace_id() is Some(ws) &&
        a.record_of(sid) is Some(rec) &&
        rec.summary.status is (Ready | Failed) &&
        a.submit is SubmitIdle &&
        !(a.apply_status is ApplyInFlight(..)) else {
        return (model, [])
      }
      let values = a.archived_ids.iter().filter(id => id != sid).collect()
      if archived_tab {
        values.push(sid)
      }
      let ids = ReadOnlyArray::from_array(values)
      (
        { ..model, agents: { ..a.with_archive(ws, ids), archived_tab, }, },
        [StoreAgentArchive(ws, ids)],
      )
    }
    AgentMenuChanged(agent_menu) =>
      (
        { ..model, agents: { ..model.agents, agent_menu, }, },
        if agent_menu {
          [FocusElementId("agent-provider-list")]
        } else {
          [FocusElementId("agent-provider")]
        },
      )
    AgentEditTarget(target_open) => {
      if !target_open && model.composer_target_validation_error() is Some(_) {
        return (model, [FocusElementId(agent_rule_target_select_id)])
      }
      (
        { ..model, agents: { ..model.agents, target_open, }, },
        [
          FocusElementId(
            if target_open {
              agent_rule_target_select_id
            } else {
              "agent-edit-target"
            },
          ),
        ],
      )
    }
    AgentReplaceDraft(replace) => {
      let a = model.agents
      let composer = if replace {
        a.replacement.unwrap_or(a.composer)
      } else {
        a.composer
      }
      (
        { ..model, agents: { ..a, composer, replacement: None, }, },
        [Focus(AgentComposerPrompt)],
      )
    }
    AgentDrawerClosed => model.close_agent_drawer()
    AgentViewChosen(view) =>
      match view {
        SessionListView => {
          let base = {
            ..model,
            agents: {
              ..model.agents,
              view: SessionListView,
              notice: None,
              agent_menu: false,
              target_open: false,
            },
          }
          base.ensure_agent_catalog(force=false)
        }
        ComposerView => {
          let base = {
            ..model,
            agents: { ..model.agents, view: ComposerView, notice: None, },
          }
          let (next, effects) = base.ensure_agent_catalog(force=false)
          (next, [..effects, Focus(AgentComposerPrompt)])
        }
        SessionTranscriptView(sid) => {
          let (next_agents, gen) = model.agents.begin_session_read(sid)
          (
            { ..model, agents: next_agents, },
            [
              Call(
                ReadAgentSession(sid, gen, {
                  session_id: sid,
                  after_sequence: None,
                }),
              ),
            ],
          )
        }
      }
    AgentRefreshRequested => model.ensure_agent_catalog(force=true)
    AgentProvidersLoaded(providers) =>
      ({ ..model, agents: model.agents.with_providers(providers), }, [])
    AgentProvidersFailed(reason) =>
      (
        {
          ..model,
          agents: {
            ..model.agents,
            providers_loading: false,
            providers_error: Some(reason),
          },
        },
        [],
      )
    AgentActionsLoaded(actions) =>
      ({ ..model, agents: { ..model.agents, actions, }, }, [])
    AgentActionsFailed(reason) =>
      ({ ..model, agents: { ..model.agents, notice: Some(reason), }, }, [])
    AgentSessionsLoaded(sessions) =>
      ({ ..model, agents: model.agents.with_sessions(sessions), }, [])
    AgentSessionsFailed(reason) =>
      (
        {
          ..model,
          agents: {
            ..model.agents,
            sessions_loading: false,
            sessions_error: Some(reason),
          },
        },
        [],
      )
    AgentSessionSelected(sid) => {
      let (next_agents, gen) = model.agents.begin_session_read(sid)
      (
        {
          ..model,
          agents: { ..next_agents, agent_menu: false, target_open: false, },
        },
        [
          FocusElementId("agent-conversation"),
          Call(
            ReadAgentSession(sid, gen, {
              session_id: sid,
              after_sequence: None,
            }),
          ),
        ],
      )
    }
    AgentSessionRead(sid, gen, detail) => {
      let (next_agents, catchup) = model.agents.receive_session_detail(
        sid, gen, detail,
      )
      let effects : Array[Effect] = match catchup {
        Some((csid, cgen)) if model.connection is Connected =>
          [
            Call(
              ReadAgentSession(csid, cgen, {
                session_id: csid,
                after_sequence: None,
              }),
            ),
          ]
        _ => []
      }
      let (after_assist, assist_effects) = { ..model, agents: next_agents, }.handle_form_assist_session_read(
        sid, detail,
      )
      (after_assist, [..effects, ..assist_effects])
    }
    AgentSessionReadFailed(sid, gen, reason) => {
      let next_model = {
        ..model,
        agents: model.agents.fail_session_read(sid, gen, reason),
      }
      next_model.handle_form_assist_session_read_failed(sid, reason)
    }
    AgentSessionEventReceived(ev) => {
      let (next_agents, catchup) = model.agents.receive_live_event(ev)
      let effects : Array[Effect] = match catchup {
        Some((sid, gen)) if model.connection is Connected =>
          [
            Call(
              ReadAgentSession(sid, gen, {
                session_id: sid,
                after_sequence: None,
              }),
            ),
          ]
        _ => []
      }
      let (after_assist, assist_effects) = { ..model, agents: next_agents, }.handle_form_assist_session_event(
        ev,
      )
      (after_assist, [..effects, ..assist_effects])
    }
    AgentComposerProviderSelected(provider_id) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      let next = model.agents.select_provider(provider_id)
      (
        { ..model, agents: { ..next, agent_menu: false, }, },
        [FocusElementId("agent-provider")],
      )
    }
    AgentComposerActionSelected(action) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      if model.agents.composer.action == action {
        return (model, [])
      }
      let ws_id_opt = model.active_agent_workspace_id()
      let keep_target = target_compatible_with_action(
        action,
        model.agents.composer.target,
      )
      match action {
        General => {
          let next_target : @app.AgentActionTargetDto? = ws_id_opt.map(ws_id => {
            WorkspaceTarget(workspace_id=ws_id)
          })
          (
            {
              ..model,
              agents: {
                ..model.agents,
                composer: {
                  ..model.agents.composer,
                  action,
                  target: next_target,
                  target_label: None,
                  validation_error: None,
                },
              },
            },
            [],
          )
        }
        AuthorRegoRule => {
          let existing_opts = model.editable_rule_pack_options()
          let (next_choice, next_input, next_target, next_label) : (
            RulePackTargetChoice,
            String,
            @app.AgentActionTargetDto?,
            String?,
          ) = if keep_target {
            match model.agents.composer.target {
              Some(RulePackTarget(pack_path~, ..)) =>
                match
                  (Some(RulePackTargetPath(pack_path)) catch { _ => None }) {
                  Some(clean) => {
                    let choice = if existing_opts
                      .iter()
                      .any(o => o.path == clean) {
                      ExistingRulePack(clean)
                    } else {
                      model.agents.composer.rule_target_choice
                    }
                    (
                      choice,
                      clean.as_str(),
                      ws_id_opt.map(ws_id => {
                        RulePackTarget(
                          workspace_id=ws_id,
                          pack_path=clean.as_str(),
                        )
                      }),
                      model.agents.composer.target_label,
                    )
                  }
                  None => (CustomRulePackPath, pack_path, None, None)
                }
              _ =>
                (
                  NewYamlRulePack,
                  canonical_yaml_rule_pack_path,
                  ws_id_opt.map(ws_id => {
                    RulePackTarget(
                      workspace_id=ws_id,
                      pack_path=canonical_yaml_rule_pack_path,
                    )
                  }),
                  Some("New rule pack (\{canonical_yaml_rule_pack_path})"),
                )
            }
          } else {
            match existing_opts.get(0) {
              Some(first) =>
                (
                  ExistingRulePack(first.path),
                  first.path.as_str(),
                  ws_id_opt.map(ws_id => {
                    RulePackTarget(
                      workspace_id=ws_id,
                      pack_path=first.path.as_str(),
                    )
                  }),
                  Some(first.label),
                )
              None =>
                (
                  NewYamlRulePack,
                  canonical_yaml_rule_pack_path,
                  ws_id_opt.map(ws_id => {
                    RulePackTarget(
                      workspace_id=ws_id,
                      pack_path=canonical_yaml_rule_pack_path,
                    )
                  }),
                  Some("New rule pack (\{canonical_yaml_rule_pack_path})"),
                )
            }
          }
          let updated : Model = {
            ..model,
            agents: {
              ..model.agents,
              composer: {
                ..model.agents.composer,
                action,
                target: next_target,
                target_label: next_label,
                rule_target_choice: next_choice,
                rule_target_input: next_input,
                validation_error: None,
              },
            },
          }
          updated.ensure_policy_root_rule_plan_if_missing()
        }
        AuthorDataDictionary => {
          let (next_target, next_label) : (@app.AgentActionTargetDto?, String?) = if keep_target {
            (model.agents.composer.target, model.agents.composer.target_label)
          } else if dictionary_graph_is_writable(
              model.active_live_dictionary(),
              None,
            ) {
            (
              ws_id_opt.map(ws_id => {
                DictionaryTarget(
                  workspace_id=ws_id,
                  graph_id=Some("urn:mc:dict:local"),
                )
              }),
              Some("Data Dictionary"),
            )
          } else {
            (None, None)
          }
          (
            {
              ..model,
              agents: {
                ..model.agents,
                composer: {
                  ..model.agents.composer,
                  action,
                  target: next_target,
                  target_label: next_label,
                  validation_error: None,
                },
              },
            },
            [],
          )
        }
        AuthorDocument | ResolveFindings | LinkWork | RepairRecords => {
          let next_target : @app.AgentActionTargetDto? = if keep_target {
            model.agents.composer.target
          } else {
            None
          }
          let next_label : String? = if keep_target {
            model.agents.composer.target_label
          } else {
            None
          }
          (
            {
              ..model,
              agents: {
                ..model.agents,
                composer: {
                  ..model.agents.composer,
                  action,
                  target: next_target,
                  target_label: next_label,
                  validation_error: None,
                },
              },
            },
            [],
          )
        }
      }
    }
    AgentComposerRuleTargetChoiceSelected(choice) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      let ws_id_opt = model.active_agent_workspace_id()
      let next_input = match choice {
        ExistingRulePack(path) => path.as_str()
        NewYamlRulePack => canonical_yaml_rule_pack_path
        NewRegoPolicy => canonical_rego_policy_path
        CustomRulePackPath => ""
      }
      let (next_target, next_label) : (@app.AgentActionTargetDto?, String?) = match
        (ws_id_opt, Some(RulePackTargetPath(next_input)) catch { _ => None }) {
        (Some(ws_id), Some(clean)) => {
          let clean_path = clean.as_str()
          let lbl = match choice {
            ExistingRulePack(_) => clean_path
            NewYamlRulePack | NewRegoPolicy | CustomRulePackPath =>
              "New rule file (\{clean_path})"
          }
          (
            Some(RulePackTarget(workspace_id=ws_id, pack_path=clean_path)),
            Some(lbl),
          )
        }
        _ => (None, None)
      }
      (
        {
          ..model,
          agents: {
            ..model.agents,
            composer: {
              ..model.agents.composer,
              rule_target_choice: choice,
              rule_target_input: next_input,
              target: next_target,
              target_label: next_label,
              validation_error: None,
            },
          },
        },
        [],
      )
    }
    AgentComposerRuleTargetPathTyped(raw_path) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      let ws_id_opt = model.active_agent_workspace_id()
      let trimmed = raw_path.trim().to_owned()
      let next_choice : RulePackTargetChoice = if trimmed ==
        canonical_yaml_rule_pack_path {
        NewYamlRulePack
      } else if trimmed == canonical_rego_policy_path {
        NewRegoPolicy
      } else {
        CustomRulePackPath
      }
      let (next_target, next_label) : (@app.AgentActionTargetDto?, String?) = match
        (ws_id_opt, Some(RulePackTargetPath(raw_path)) catch { _ => None }) {
        (Some(ws_id), Some(clean)) =>
          (
            Some(RulePackTarget(workspace_id=ws_id, pack_path=clean.as_str())),
            Some("New rule file (\{clean.as_str()})"),
          )
        _ => (None, None)
      }
      (
        {
          ..model,
          agents: {
            ..model.agents,
            composer: {
              ..model.agents.composer,
              rule_target_choice: next_choice,
              rule_target_input: raw_path,
              target: next_target,
              target_label: next_label,
              validation_error: None,
            },
          },
        },
        [],
      )
    }
    AgentComposerPolicySelected(policy) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      ({ ..model, agents: model.agents.select_mutation_policy(policy), }, [])
    }
    AgentComposerModelTyped(value) =>
      step_alone(model, AgentModelChosen(value, true))
    AgentModelChosen(_, _) | AgentEffortChosen(_) => {
      let a = model.agents
      guard a.submit is SubmitIdle else { return (model, []) }
      let draft = match a.view {
        SessionTranscriptView(sid) => a.follow_up(sid)
        _ => a.composer
      }
      let changed = match msg {
        AgentModelChosen(value, custom_model) =>
          { ..draft, model: value, custom_model, }
        AgentEffortChosen(effort) => { ..draft, effort, }
        _ => draft
      }
      let checked = { ..changed, effort: a.valid_effort(changed), }
      let next = match a.view {
        SessionTranscriptView(sid) => a.save_follow_up(sid, checked)
        _ => { ..a, composer: checked, }
      }
      ({ ..model, agents: next, }, [])
    }
    AgentComposerPromptTyped(prompt) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      (
        {
          ..model,
          agents: {
            ..model.agents,
            composer: {
              ..model.agents.composer,
              prompt,
              validation_error: None,
            },
          },
        },
        [],
      )
    }
    AgentStartSubmitted => model.submit_agent_start()
    AgentStartSucceeded(req_id, reply) => {
      if model.try_handle_form_assist_start_succeeded(req_id, reply)
        is Some(handled) {
        return handled
      }
      let a = model.agents
      guard a.submit.operation() is Some(StartOp(request~)) &&
        request.client_request_id == Some(req_id) else {
        return (model, [])
      }
      let draft = {
        ..AgentComposerDraft::initial(),
        provider_id: a.composer.provider_id,
      }
      let seeded = a.save_follow_up(reply.session_id, {
        ..AgentComposerDraft::initial(),
        provider_id: request.provider_id,
        model: request.model.unwrap_or(""),
        effort: request.effort,
        custom_model: a.composer.custom_model,
      })
      let base = {
        ..seeded,
        submit: SubmitIdle,
        composer: draft,
        notice: None,
        archived_tab: false,
        search: "",
        target_open: false,
      }
      let (syncing, gen) = base.begin_session_read(
        reply.session_id,
        select=!(a.view is SessionTranscriptView(_)),
      )
      let (next, calls) = { ..model, agents: syncing, }.ensure_agent_catalog(
        force=true,
      )
      (
        next,
        [
          ..calls,
          Call(
            ReadAgentSession(reply.session_id, gen, {
              session_id: reply.session_id,
              after_sequence: None,
            }),
          ),
        ],
      )
    }
    AgentStartFailed(req_id, failure) => {
      if model.try_handle_form_assist_start_failed(req_id, failure)
        is Some(handled) {
        return handled
      }
      match model.agents.submit {
        Submitting(op~) if op.client_request_id() == req_id =>
          match failure {
            RemoteRefusal(reason) =>
              (
                {
                  ..model,
                  agents: {
                    ..model.agents,
                    submit: SubmitIdle,
                    composer: {
                      ..model.agents.composer,
                      validation_error: Some(reason),
                    },
                  },
                },
                [],
              )
            Transport(reason) =>
              if model.connection is Connected {
                (
                  {
                    ..model,
                    agents: {
                      ..model.agents,
                      submit: ReconciledMissing(
                        op~,
                        notice="Could not confirm whether the new session started (\{reason}). Retry safely with the same request ID or discard.",
                      ),
                    },
                  },
                  [],
                )
              } else {
                ({ ..model, agents: model.agents.on_transport_dropped(), }, [])
              }
          }
        _ => (model, [])
      }
    }
    AgentFollowUpPromptTyped(prompt) => {
      guard model.agents.submit is SubmitIdle else { return (model, []) }
      let a = model.agents
      let next = match a.selected_session_id {
        Some(sid) => a.save_follow_up(sid, { ..a.follow_up(sid), prompt, })
        None => { ..a, follow_up_prompt: prompt, }
      }
      ({ ..model, agents: next, }, [])
    }
    AgentTurnSubmitted(sid) => model.submit_agent_turn(sid)
    AgentTurnRetryRequested(session_id~, turn_id~) =>
      model.retry_agent_turn(session_id, turn_id)
    AgentTurnSucceeded(req_id, reply) => {
      let a = model.agents
      guard a.submit.operation() is Some(TurnOp(request~, ..)) &&
        request.client_request_id == Some(req_id) else {
        return (model, [])
      }
      let sid = reply.session_id
      let draft = a.follow_up(sid)
      let prompt = if a.selected_session_id == Some(sid) {
        a.follow_up_prompt
      } else {
        draft.prompt
      }
      let saved = a.save_follow_up(sid, {
        ..draft,
        prompt: if prompt.trim().to_owned() == request.prompt {
          ""
        } else {
          prompt
        },
      })
      let base = { ..saved, submit: SubmitIdle, notice: None, }
      let (syncing, gen) = base.begin_session_read(sid, select=false)
      let (next, calls) = { ..model, agents: syncing, }.ensure_agent_catalog(
        force=true,
      )
      (
        next,
        [
          ..calls,
          Call(
            ReadAgentSession(sid, gen, {
              session_id: sid,
              after_sequence: None,
            }),
          ),
        ],
      )
    }
    AgentTurnFailed(req_id, failure) =>
      match model.agents.submit {
        Submitting(op~) if op.client_request_id() == req_id =>
          match failure {
            RemoteRefusal(reason) =>
              (
                {
                  ..model,
                  agents: {
                    ..model.agents,
                    submit: SubmitIdle,
                    notice: Some(reason),
                  },
                },
                [],
              )
            Transport(reason) =>
              if model.connection is Connected {
                (
                  {
                    ..model,
                    agents: {
                      ..model.agents,
                      submit: ReconciledMissing(
                        op~,
                        notice="Could not confirm whether the follow-up turn was accepted (\{reason}). Retry safely with the same request ID or discard.",
                      ),
                    },
                  },
                  [],
                )
              } else {
                ({ ..model, agents: model.agents.on_transport_dropped(), }, [])
              }
          }
        _ => (model, [])
      }
    AgentRetrySubmit =>
      match model.agents.submit {
        ReconciledMissing(op~, ..) => model.replay_frozen_submit(op)
        _ => (model, [])
      }
    AgentSubmitDiscardRequested =>
      match model.agents.submit {
        ReconciledMissing(..) =>
          (
            {
              ..model,
              agents: { ..model.agents, submit: SubmitIdle, notice: None, },
            },
            [],
          )
        _ => (model, [])
      }
    AgentCancelRequested(sid) => {
      guard model.connection is Connected && !model.agents.cancel_in_flight else {
        return (model, [])
      }
      (
        { ..model, agents: { ..model.agents, cancel_in_flight: true, }, },
        [Call(CancelAgentSession({ session_id: sid, }))],
      )
    }
    AgentCancelSucceeded(_) =>
      ({ ..model, agents: { ..model.agents, cancel_in_flight: false, }, }, [])
    AgentCancelFailed(reason) => {
      let (after_assist, assist_effects, handled) = model.handle_form_assist_cancel_failed(
        reason,
      )
      if handled {
        (
          {
            ..after_assist,
            agents: { ..after_assist.agents, cancel_in_flight: false, },
          },
          assist_effects,
        )
      } else {
        (
          {
            ..model,
            agents: {
              ..model.agents,
              cancel_in_flight: false,
              notice: Some(reason),
            },
          },
          [],
        )
      }
    }
    AgentProposalApplyRequested(
      session_id~,
      turn_id~,
      proposal_id~,
      expected_fingerprint~,
    ) => {
      guard model.connection is Connected &&
        !model.agents.read_only_session(session_id) &&
        !(model.agents.apply_status is ApplyInFlight(..)) else {
        return (model, [])
      }
      (
        {
          ..model,
          agents: {
            ..model.agents,
            apply_status: ApplyInFlight(session_id~, turn_id~, proposal_id~),
          },
        },
        [
          Call(
            ApplyAgentProposal({
              session_id,
              turn_id,
              proposal_id,
              expected_fingerprint,
            }),
          ),
        ],
      )
    }
    AgentProposalApplied(reply) => model.handle_agent_proposal_applied(reply)
    AgentProposalApplyFailed(reason) =>
      (
        {
          ..model,
          agents: {
            ..model.agents,
            apply_status: ApplyIdle,
            notice: Some(reason),
          },
        },
        [],
      )
    AgentProposalRebaseRequested(target_path~) =>
      (
        { ..model, agents: model.agents.prepare_rebase_prompt(target_path~), },
        [],
      )
    AgentTurnToolsToggled(sid, turn_id) =>
      ({ ..model, agents: model.agents.toggle_turn_tools(sid, turn_id), }, [])
  }
}

///|
/// Returns the active selected panel role for a dock slot, if explicitly chosen.
pub fn Model::slot_active_role(
  self : Model,
  slot : @app.DockSlot,
) -> DockPanelRole? {
  match slot {
    Navigation => self.nav_slot_active
    Inspector => self.inspector_slot_active
    Secondary => self.secondary_slot_active
  }
}

///|
fn Model::with_slot_active_role(
  self : Model,
  slot : @app.DockSlot,
  role : DockPanelRole,
) -> Model {
  match slot {
    Navigation => { ..self, nav_slot_active: Some(role), }
    Inspector => { ..self, inspector_slot_active: Some(role), }
    Secondary => { ..self, secondary_slot_active: Some(role), }
  }
}

///|
/// The id of the selected panel of the inspector in the active perspective, if
/// the user chose one.
pub fn Model::inspector_panel_id(self : Model) -> String? {
  self.inspector_panel_ids
  .iter()
  .find_first(pair => pair.0 == self.perspective)
  .map(pair => pair.1)
}

///|
/// Selects the panel `id` of the inspector in the active perspective.
fn Model::with_inspector_panel_id(self : Model, id : String) -> Model {
  let others : Array[(Perspective, String)] = self.inspector_panel_ids
    .iter()
    .filter(pair => pair.0 != self.perspective)
    .collect()
  others.push((self.perspective, id))
  { ..self, inspector_panel_ids: ReadOnlyArray::from_array(others), }
}

///|
/// The panel of the inspector to show: the selected panel of the active
/// perspective, or the first panel when no panel has that id.
pub fn Model::selected_inspector_panel(
  self : Model,
  panels : ReadOnlyArray[@ui.DockPanel],
) -> @ui.DockPanel? {
  match self.inspector_panel_id() {
    Some(id) =>
      match panels.iter().find_first(panel => panel.id == id) {
        Some(panel) => Some(panel)
        None => panels.get(0)
      }
    None => panels.get(0)
  }
}

///|
/// Returns the active zoom level for a rendered diagram block (`Fit` by default).
pub fn Model::diagram_zoom(self : Model, diagram_id : String) -> DiagramZoom {
  for pair in self.diagram_zooms {
    if pair.0 == diagram_id {
      return pair.1
    }
  }
  Fit
}

///|
/// Drops cached `SourcesLoad` entries whose owning project was removed from `workspaces`.
fn prune_removed_sources(
  before : ReadOnlyArray[(@app.ProjectId, WorkspaceLoad)],
  after : ReadOnlyArray[(@app.ProjectId, WorkspaceLoad)],
  sources : ReadOnlyArray[(@app.WorkspaceId, SourcesLoad)],
) -> ReadOnlyArray[(@app.WorkspaceId, SourcesLoad)] {
  let dropped : Array[@app.WorkspaceId] = []
  for pair in before {
    if !after.iter().any(kept => kept.0 == pair.0) {
      if pair.1 is Ready(Populated(set)) {
        for ws in set.workspaces() {
          dropped.push(ws.id)
        }
      }
    }
  }
  if dropped.is_empty() {
    sources
  } else {
    sources.filter(pair => !dropped.contains(pair.0))
  }
}

///|
/// The dialog waits for the answer of the server for this path.
fn Model::waits_for(self : Model, path : String) -> Bool {
  self.dialog is AddDialog(path=sent, state=Sending) && sent == path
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
