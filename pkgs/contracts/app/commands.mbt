///|
/// What a server tells about itself.
#derive(Eq, Debug)
pub(all) struct AppInfo {
  instance : InstanceName
  version : @contracts.Version
  /// Workflow wire contract revision supported by this server (`None` on a base
  /// `0.15.0` server that pre-dates workflow nesting and roles).
  workflow_contract_version : Int32?
}

///|
pub impl ToJson for AppInfo with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("instance", self.instance.to_json()),
    ("version", self.version.to_json()),
  ])
  if self.workflow_contract_version is Some(v) {
    obj["workflow_contract_version"] = @json.to_json(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for AppInfo with fn from_json(json, path) {
  {
    instance: required_field(json, path, "instance"),
    version: required_field(json, path, "version"),
    workflow_contract_version: optional_field(
      json, path, "workflow_contract_version",
    ),
  }
}

///|
/// The request to add a folder to the project list.
#derive(Eq, Debug, ToJson)
pub(all) struct AddProject {
  /// The text that the user gives. It has no rules here: the server parses it.
  path : String
  /// Optional explicit display title overriding derived metadata.
  title : ProjectTitle?
  /// Optional explicit subtitle/caption overriding derived metadata.
  caption : ProjectCaption?
}

///|
pub impl @json.FromJson for AddProject with fn from_json(json, path) {
  {
    path: required_field(json, path, "path"),
    title: optional_field(json, path, "title"),
    caption: optional_field(json, path, "caption"),
  }
}

///|
/// What `add_project` did with the folder.
#derive(Eq, Debug)
pub(all) enum Addition {
  /// The folder is now at the end of the list.
  New
  /// The folder was in the list, and the list did not change.
  AlreadyListed
}

///|
fn Addition::json_name(self : Addition) -> String {
  match self {
    New => "New"
    AlreadyListed => "AlreadyListed"
  }
}

///|
pub impl ToJson for Addition with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for Addition with fn from_json(json, path) {
  case_of_name(json, path, [New, AlreadyListed], Addition::json_name)
}

///|
/// The reply to `add_project`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AddedProject {
  project : Project
  addition : Addition
  target : AddedTarget
}

///|
/// A project, and the kind of view that shows it.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ShownProject {
  project : ProjectId
  surface : Surface
}

///|
/// The server stops.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Stopping {}

///|
/// The reply to `choose_folder`.
#derive(Eq, Debug, ToJson)
pub(all) struct ChosenFolder {
  /// The path of the folder, or `None` if the user chose no folder. It is free
  /// text for `add_project`.
  path : String?
}

///|
pub impl @json.FromJson for ChosenFolder with fn from_json(json, path) {
  { path: optional_field(json, path, "path"), }
}

///|
/// Gives the instance and the version of the server.
pub let app_info : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  AppInfo,
] = @proton_contract.command("app_info")

///|
/// Gives the projects in the order of the list.
pub let list_projects : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  Array[Project],
] = @proton_contract.command("list_projects")

///|
/// Adds a folder to the project list.
pub let add_project : @proton_contract.Command[AddProject, AddedProject] = @proton_contract.command(
  "add_project",
)

///|
/// Records that the user opens a project.
pub let open_project : @proton_contract.Command[ProjectId, Project] = @proton_contract.command(
  "open_project",
)

///|
/// Removes a project from the list. The folder and its files stay.
pub let remove_project : @proton_contract.Command[ProjectId, Project] = @proton_contract.command(
  "remove_project",
)

///|
/// Tells the views of one kind to show a project.
pub let show_project : @proton_contract.Command[ShownProject, Project] = @proton_contract.command(
  "show_project",
)

///|
/// Lists the peer workspaces of one project.
pub let list_workspaces : @proton_contract.Command[ProjectId, ProjectWorkspaces] = @proton_contract.command(
  "list_workspaces",
)

///|
/// Lists the runs of one project: its branches, its OpenSpec changes and its
/// pull requests, with the size and the health of each run. It writes nothing.
pub let list_runs : @proton_contract.Command[ProjectId, ProjectRuns] = @proton_contract.command(
  "list_runs",
)

///|
/// Starts a durable live workflow run for a project outside Git (design LRUN-5).
pub let start_live_run : @proton_contract.Command[
  StartLiveRunRequest,
  LiveRunDetail,
] = @proton_contract.command("start_live_run")

///|
/// Advances stage/step, narrows policy, resolves a blocked action item,
/// completes, or cancels a live workflow run (design LRUN-5).
pub let advance_live_run : @proton_contract.Command[
  AdvanceLiveRunRequest,
  LiveRunDetail,
] = @proton_contract.command("advance_live_run")

///|
/// Records a live workflow run step after authoritative server-side model
/// policy evaluation (design LRUN-3, LRUN-5).
pub let record_run_step : @proton_contract.Command[
  RecordRunStepRequest,
  LiveRunDetail,
] = @proton_contract.command("record_run_step")

///|
/// Shows the projected state, pinned workflow digest, hierarchy subtree,
/// active model policy, and blocked action items of one live run (design LRUN-5).
pub let show_live_run : @proton_contract.Command[
  ShowLiveRunRequest,
  LiveRunDetail,
] = @proton_contract.command("show_live_run")

///|
/// Lists the ordered event-sourced audit trail of one live workflow run
/// (design LRUN-5).
pub let list_run_audit : @proton_contract.Command[
  ListRunAuditRequest,
  RunAuditReport,
] = @proton_contract.command("list_run_audit")

///|
/// Lists the declared products, product suites, standalone components,
/// charters, versioned requirements, connections, and validation findings of a
/// workspace.
pub let list_products : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceProducts,
] = @proton_contract.command("list_products")

///|
/// Previews a product, product suite, or component create/update draft against
/// the workspace knowledge graph without writing any file to disk.
pub let preview_product_draft : @proton_contract.Command[
  PreviewProductDraftRequest,
  ProductDraftPreview,
] = @proton_contract.command("preview_product_draft")

///|
/// Creates or losslessly updates a product, product suite, or component in a
/// local writable workspace bundle under optimistic concurrency.
pub let save_product_resource : @proton_contract.Command[
  SaveProductResourceRequest,
  ProductMutationReply,
] = @proton_contract.command("save_product_resource")

///|
/// Archives a product, product suite, or component in place (`archived: true`).
pub let archive_product_resource : @proton_contract.Command[
  ArchiveProductResourceRequest,
  ProductMutationReply,
] = @proton_contract.command("archive_product_resource")

///|
/// Restores a product, product suite, or component from in-place archive or
/// from the local Recycle Bin.
pub let restore_product_resource : @proton_contract.Command[
  RestoreProductResourceRequest,
  ProductMutationReply,
] = @proton_contract.command("restore_product_resource")

///|
/// Moves a product, product suite, or component into the local gitignored
/// Recycle Bin (`.mission-control/trash/`).
pub let bin_product_resource : @proton_contract.Command[
  BinProductResourceRequest,
  ProductMutationReply,
] = @proton_contract.command("bin_product_resource")

///|
/// Permanently deletes one entry or empties the local Recycle Bin.
pub let purge_product_trash : @proton_contract.Command[
  PurgeProductTrashRequest,
  ProductMutationReply,
] = @proton_contract.command("purge_product_trash")

///|
/// Gives the profiles of the person who uses this computer, each with its
/// source, and the default profile (design ACC-1).
pub let list_profiles : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  Profiles,
] = @proton_contract.command("list_profiles")

///|
/// Records that the user opens one peer workspace of a project.
pub let open_workspace : @proton_contract.Command[WorkspaceRef, Workspace] = @proton_contract.command(
  "open_workspace",
)

///|
/// Lists the composed in-tree, mounted and bundle sources of one peer workspace.
pub let list_workspace_sources : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceSources,
] = @proton_contract.command("list_workspace_sources")

///|
/// Lists the live canonical intent items, the current requirements
/// specifications, and the diagnostics of one peer workspace.
pub let list_workspace_intent : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceIntent,
] = @proton_contract.command("list_workspace_intent")

///|
/// Lists the live RDF/SKOS Data Dictionary named graphs, concepts, and Prose
/// Term Audit findings of one peer workspace.
pub let list_workspace_dictionary : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceDictionary,
] = @proton_contract.command("list_workspace_dictionary")

///|
/// Lists the live Knowledge Base bundles, Markdown documents, outlines, and
/// resolved link neighborhood of one peer workspace.
pub let list_workspace_knowledge : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceKnowledge,
] = @proton_contract.command("list_workspace_knowledge")

///|
/// Adds a local SKOS concept to `.mission-control/dictionary/local.ttl` inside
/// a peer workspace and returns the refreshed `WorkspaceDictionary`.
pub let add_dictionary_concept : @proton_contract.Command[
  AddDictionaryConcept,
  WorkspaceDictionary,
] = @proton_contract.command("add_dictionary_concept")

///|
/// Evaluates live document scorecards and Rego transition gates for one peer
/// workspace.
pub let evaluate_workspace_sdlc : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceSdlc,
] = @proton_contract.command("evaluate_workspace_sdlc")

///|
/// Persists `.mission-control/workflow.toml` for one peer workspace and
/// returns the re-evaluated `WorkspaceSdlc`.
pub let save_workspace_workflow : @proton_contract.Command[
  SaveWorkspaceWorkflow,
  WorkspaceSdlc,
] = @proton_contract.command("save_workspace_workflow")

///|
/// Lists all available workflow packs (built-in, policy root, and workspace)
/// for one peer workspace.
pub let list_workflows : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceWorkflows,
] = @proton_contract.command("list_workflows")

///|
/// Shows the detailed structure of one workflow pack by name for one peer
/// workspace.
pub let show_workflow : @proton_contract.Command[
  ShowWorkflowRequest,
  WorkflowDetailReply,
] = @proton_contract.command("show_workflow")

///|
/// Validates all workflow packs, nested references, cycles, caps, merge
/// problems, and embedded pack tests for one peer workspace.
pub let validate_workflows : @proton_contract.Command[
  WorkspaceRef,
  WorkflowValidationReply,
] = @proton_contract.command("validate_workflows")

///|
/// Inspects the effective merged workflow (with normalized `children`, steps,
/// roles, gates, applied packs, and problems) for one peer workspace.
pub let inspect_effective_workflow : @proton_contract.Command[
  InspectWorkflowRequest,
  EffectiveWorkflowReply,
] = @proton_contract.command("inspect_effective_workflow")

///|
/// Lists the comments of one peer workspace: the documents with their threads, the
/// detached resources, and the problems. It writes nothing.
pub let list_workspace_comments : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceComments,
] = @proton_contract.command("list_workspace_comments")

///|
/// Gives the read-only text of one bounded UTF-8 file inside a peer workspace
/// (including files outside any knowledge bundle). It writes nothing.
pub let read_workspace_source : @proton_contract.Command[
  ReadDocumentText,
  DocumentText,
] = @proton_contract.command("read_workspace_source")

///|
/// Gives the text of one document of a peer workspace and the fingerprint of
/// that text. It writes nothing.
pub let read_document_text : @proton_contract.Command[
  ReadDocumentText,
  DocumentText,
] = @proton_contract.command("read_document_text")

///|
/// Resolve review files from the selected document at its reviewed revision.
pub let read_review_files : @proton_contract.Command[
  ReadReviewFiles,
  ReviewFiles,
] = @proton_contract.command("read_review_files")

///|
/// Gives the resource view (outline, facts, and problems) of one document of a
/// peer workspace. It writes nothing.
pub let read_resource_view : @proton_contract.Command[
  ReadResourceView,
  ResourceViewReply,
] = @proton_contract.command("read_resource_view")

///|
/// Gives the scorecard (outcome, entries, findings, rule problems, container
/// summary, and rubric) of a document, a live intent item, or the workspace.
/// It writes nothing.
pub let read_scorecard : @proton_contract.Command[
  ReadScorecardRequest,
  ScorecardReply,
] = @proton_contract.command("read_scorecard")

///|
/// Gives the rule plan (bundles, policies, rules with their layer steps and
/// findings, gate policy, problems, and completeness) for the policy root or
/// one bundle of a peer workspace. It writes nothing.
pub let read_rule_plan : @proton_contract.Command[
  ReadRulePlan,
  WireRulePlanReply,
] = @proton_contract.command("read_rule_plan")

///|
/// Reads the declarative YAML or Rego source definition of one rule or gate
/// from a workspace policy file or the built-in `mc.gates` policy. It writes
/// nothing.
pub let read_rule_definition : @proton_contract.Command[
  ReadRuleDefinition,
  WireRuleDefinitionReply,
] = @proton_contract.command("read_rule_definition")

///|
/// Lists the problems of one peer workspace from each check: the rule findings
/// of each document, the rule plan problems, the configuration and source
/// problems, the Prose Term Audit findings, and the workflow problems. The
/// reply has at most `max_workspace_problems` problems and the counts of all
/// of them. It writes nothing.
pub let list_workspace_problems : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceProblems,
] = @proton_contract.command("list_workspace_problems")

///|
/// Adds a comment on a document, on a range of its text or as a reply, and returns
/// the refreshed `WorkspaceComments`.
pub let add_comment : @proton_contract.Command[AddComment, WorkspaceComments] = @proton_contract.command(
  "add_comment",
)

///|
/// Resolves a thread or opens it again, and returns the refreshed
/// `WorkspaceComments`.
pub let set_thread_state : @proton_contract.Command[
  SetThreadState,
  WorkspaceComments,
] = @proton_contract.command("set_thread_state")

///|
/// Puts a detached resource on a file of the workspace, and returns the
/// refreshed `WorkspaceComments`.
pub let attach_resource : @proton_contract.Command[
  AttachResource,
  WorkspaceComments,
] = @proton_contract.command("attach_resource")

///|
/// Converts the v0.9.0 notes log, `.mission-control/notes.jsonl`, into the
/// comment log: it appends the converted lines that the comment log does not
/// have, removes the old file when it did not change, and returns the
/// refreshed `WorkspaceComments`.
pub let convert_notes_log : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceComments,
] = @proton_contract.command("convert_notes_log")

///|
/// Creates a new Git worktree workspace for a project.
pub let create_workspace : @proton_contract.Command[
  CreateWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("create_workspace")

///|
/// Renames the active Git branch of a workspace.
pub let rename_workspace : @proton_contract.Command[
  RenameWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("rename_workspace")

///|
/// Resets a Git workspace to a target commit or `HEAD`.
pub let reset_workspace : @proton_contract.Command[
  ResetWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("reset_workspace")

///|
/// Removes a non-default Git worktree workspace.
pub let delete_workspace : @proton_contract.Command[
  DeleteWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("delete_workspace")

///|
/// Returns the server's recent redacted diagnostic ring buffer and runtime metadata.
pub let list_diagnostics : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  DiagnosticsSnapshot,
] = @proton_contract.command("list_diagnostics")

///|
/// Lists all running Mission Control server instances on this machine and live
/// connected views on the current server.
pub let list_activity : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  ActivityMonitorSnapshot,
] = @proton_contract.command("list_activity")

///|
/// Reads supervised processes on this server without probing peers.
pub let list_process_activity : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  ProcessActivity,
] = @proton_contract.command("list_process_activity")

///|
/// Gracefully stops a running Mission Control server instance by name.
pub let stop_instance : @proton_contract.Command[
  StopInstanceRequest,
  StopInstanceResult,
] = @proton_contract.command("stop_instance")

///|
/// Mints a short-lived authenticated browser launch URL for a running instance.
pub let instance_launch_link : @proton_contract.Command[
  LaunchInstanceLinkRequest,
  LaunchInstanceLinkResult,
] = @proton_contract.command("instance_launch_link")

///|
/// Reads the effective UI layout configuration resolved through
/// `moon-lander-config` conventions for the optional active workspace.
pub let get_ui_config : @proton_contract.Command[
  UiConfigRequest,
  WorkspaceUiConfig,
] = @proton_contract.command("get_ui_config")

///|
/// Saves a UI layout setting to the requested configuration scope
/// (`LocalProject`, `User`, or `Global`) and returns the refreshed config.
pub let save_ui_config : @proton_contract.Command[
  SaveUiConfigRequest,
  WorkspaceUiConfig,
] = @proton_contract.command("save_ui_config")

///|
/// Lists resolved configuration files across Local Override, Project, User, and
/// Global scopes with their raw editable text.
pub let list_config_files : @proton_contract.Command[
  ListConfigFilesRequest,
  WorkspaceConfigFiles,
] = @proton_contract.command("list_config_files")

///|
/// Validates and saves raw TOML/YAML configuration text to one scope and returns
/// the refreshed `WorkspaceConfigFiles` snapshot.
pub let save_config_file : @proton_contract.Command[
  SaveConfigFileRequest,
  WorkspaceConfigFiles,
] = @proton_contract.command("save_config_file")

///|
/// Stops the server of the instance.
pub let stop_app : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  Stopping,
] = @proton_contract.command("stop_app")

///|
/// The project list changed. The payload is the new list.
pub let projects_changed : @proton_contract.Event[Array[Project]] = @proton_contract.event(
  "projects_changed",
)

///|
/// A project's workspace set changed.
pub let workspaces_changed : @proton_contract.Event[WorkspacesChanged] = @proton_contract.event(
  "workspaces_changed",
)

///|
/// A caller used `show_project`.
pub let project_shown : @proton_contract.Event[ShownProject] = @proton_contract.event(
  "project_shown",
)

///|
/// The server recorded one redacted diagnostic entry.
pub let diagnostic_recorded : @proton_contract.Event[DiagnosticEntry] = @proton_contract.event(
  "diagnostic_recorded",
)

///|
/// A live workflow run changed (started, advanced, narrowed, recorded step,
/// blocked, resolved, completed, or cancelled).
pub let live_run_changed : @proton_contract.Event[LiveRunChanged] = @proton_contract.event(
  "live_run_changed",
)

///|
/// The server stops.
pub let app_stopping : @proton_contract.Event[Stopping] = @proton_contract.event(
  "app_stopping",
)

///|
/// Asks the user for a folder in a dialog of the system. Only the window of the
/// desktop app has this command. The server does not have it.
pub let choose_folder : @proton_contract.Command[
  @proton_contract.EmptyRequest,
  ChosenFolder,
] = @proton_contract.command("choose_folder")

///|
/// The names of the commands that the server has.
pub let server_commands : ReadOnlyArray[String] = [
  app_info.name(),
  list_projects.name(),
  guided_setup.name(),
  repository_setup.name(),
  setup_assist.name(),
  issue_plan.name(),
  claude_preferences.name(),
  add_project.name(),
  open_project.name(),
  remove_project.name(),
  show_project.name(),
  list_workspaces.name(),
  resolve_launch_target.name(),
  read_workspace_choices.name(),
  bind_workspace.name(),
  bind_existing_branch.name(),
  confirm_workspaces.name(),
  forget_workspace.name(),
  list_tracked_runs.name(),
  list_runs.name(),
  start_live_run.name(),
  advance_live_run.name(),
  record_run_step.name(),
  show_live_run.name(),
  list_run_audit.name(),
  improvements.name(),
  contribute_feedback.name(),
  read_triggers.name(),
  preview_trigger_edit.name(),
  save_trigger_edit.name(),
  preview_adoption.name(),
  simulate_trigger.name(),
  evaluate_trigger.name(),
  control_trigger.name(),
  list_products.name(),
  list_planning.name(),
  read_milestone_work.name(),
  change_milestone_work.name(),
  record_milestone_result.name(),
  refresh_counterparts.name(),
  list_counterpart_choices.name(),
  preview_milestone_mapping.name(),
  save_milestone_mapping.name(),
  create_github_milestone.name(),
  preview_product_draft.name(),
  save_product_resource.name(),
  archive_product_resource.name(),
  restore_product_resource.name(),
  bin_product_resource.name(),
  purge_product_trash.name(),
  list_profiles.name(),
  open_workspace.name(),
  list_workspace_sources.name(),
  list_workspace_intent.name(),
  intent_sync_status.name(),
  adopt_intent.name(),
  materialize_intent.name(),
  plan_intent_reconcile.name(),
  apply_intent_reconcile.name(),
  list_workspace_dictionary.name(),
  list_workspace_knowledge.name(),
  add_dictionary_concept.name(),
  evaluate_workspace_sdlc.name(),
  save_workspace_workflow.name(),
  list_workflows.name(),
  show_workflow.name(),
  validate_workflows.name(),
  inspect_effective_workflow.name(),
  list_workspace_comments.name(),
  read_workspace_source.name(),
  read_document_text.name(),
  read_review_files.name(),
  read_resource_view.name(),
  read_scorecard.name(),
  read_rule_plan.name(),
  read_rule_definition.name(),
  list_workspace_problems.name(),
  add_comment.name(),
  set_thread_state.name(),
  attach_resource.name(),
  convert_notes_log.name(),
  create_workspace.name(),
  rename_workspace.name(),
  reset_workspace.name(),
  delete_workspace.name(),
  list_diagnostics.name(),
  list_activity.name(),
  list_process_activity.name(),
  stop_instance.name(),
  instance_launch_link.name(),
  get_ui_config.name(),
  save_ui_config.name(),
  list_config_files.name(),
  save_config_file.name(),
  list_agent_providers.name(),
  list_agent_actions.name(),
  list_agent_sessions.name(),
  read_agent_session.name(),
  start_agent_session.name(),
  send_agent_turn.name(),
  cancel_agent_session.name(),
  apply_agent_proposal.name(),
  stop_app.name(),
  list_workspace_work.name(),
  list_workspace_reviews.name(),
  submit_review_response.name(),
  read_workspace_decision.name(),
  record_ledger_discovery.name(),
  record_ledger_revision.name(),
  defer_ledger_discovery.name(),
  withdraw_ledger_discovery.name(),
  record_ledger_handoff.name(),
  show_ledger_discovery.name(),
  list_ledger_discoveries.name(),
  check_ledger_records.name(),
  preview_ledger_repair.name(),
  confirm_ledger_repair.name(),
  undo_ledger_repair.name(),
  prepare_repair_records_prompt.name(),
  apply_repair_suggestion.name(),
  register_ledger_effort.name(),
  add_ledger_link.name(),
  remove_ledger_link.name(),
  record_ledger_observation.name(),
  correct_ledger_fact.name(),
  show_ledger_links.name(),
  preview_ledger_publication.name(),
  confirm_ledger_publication.name(),
  sync_ledger_publication.name(),
  show_ledger_publication_status.name(),
  query_ledger_handoffs_report.name(),
  query_ledger_progress_report.name(),
  query_ledger_outcomes_report.name(),
  query_ledger_history_report.name(),
  rebuild_ledger_report_index.name(),
  record_ledger_completion.name(),
  manage_ledger_retention_hold.name(),
  preview_ledger_retention.name(),
  confirm_ledger_archive.name(),
  compact_ledger_detail.name(),
  show_ledger_archive_detail.name(),
  restore_ledger_detail.name(),
  state_store_status.name(),
  attest_list.name(),
  attest_show.name(),
  attest_verify.name(),
  attest_record.name(),
  attest_revoke.name(),
  attest_publish.name(),
  release_status.name(),
  release_channels.name(),
  release_promote.name(),
  release_verify_post_release.name(),
  flag_list.name(),
  flag_show.name(),
  flag_evaluate.name(),
  flag_set.name(),
  flag_enable.name(),
  flag_disable.name(),
  flag_publish.name(),
  query_intake.name(),
  change_intake.name(),
  query_work.name(),
  change_work.name(),
  query_mixed_work.name(),
  change_mixed_work.name(),
  query_work_projects.name(),
  link_work_project.name(),
]

///|
/// The name of a command or an event between the server and a view: `app:` and
/// the name. Proton uses the same form.
pub fn wire_name(name : String) -> String {
  "app:" + name
}

///|
pub extend AppInfo with Eq::{not_equal, equal}

///|
pub extend AppInfo with @debug.Debug::{to_repr}

///|
pub extend AppInfo with ToJson::{to_json}

///|
pub extend AppInfo with @json.FromJson::{from_json}

///|
pub extend AddProject with Eq::{not_equal, equal}

///|
pub extend AddProject with @debug.Debug::{to_repr}

///|
pub extend AddProject with ToJson::{to_json}

///|
pub extend AddProject with @json.FromJson::{from_json}

///|
pub extend Addition with Eq::{not_equal, equal}

///|
pub extend Addition with @debug.Debug::{to_repr}

///|
pub extend Addition with ToJson::{to_json}

///|
pub extend Addition with @json.FromJson::{from_json}

///|
pub extend AddedProject with Eq::{not_equal, equal}

///|
pub extend AddedProject with @debug.Debug::{to_repr}

///|
pub extend AddedProject with ToJson::{to_json}

///|
pub extend AddedProject with @json.FromJson::{from_json}

///|
pub extend ShownProject with Eq::{not_equal, equal}

///|
pub extend ShownProject with @debug.Debug::{to_repr}

///|
pub extend ShownProject with ToJson::{to_json}

///|
pub extend ShownProject with @json.FromJson::{from_json}

///|
pub extend Stopping with Eq::{not_equal, equal}

///|
pub extend Stopping with @debug.Debug::{to_repr}

///|
pub extend Stopping with ToJson::{to_json}

///|
pub extend Stopping with @json.FromJson::{from_json}

///|
pub extend ChosenFolder with Eq::{not_equal, equal}

///|
pub extend ChosenFolder with @debug.Debug::{to_repr}

///|
pub extend ChosenFolder with ToJson::{to_json}

///|
pub extend ChosenFolder with @json.FromJson::{from_json}

///|
pub let resolve_launch_target : @proton_contract.Command[String, WorkspaceRef?] = @proton_contract.command(
  "resolve_launch_target",
)

///|
pub let read_workspace_choices : @proton_contract.Command[
  ReadWorkspaceChoices,
  WorkspaceChoices,
] = @proton_contract.command("read_workspace_choices")

///|
pub let bind_workspace : @proton_contract.Command[
  BindWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("bind_workspace")

///|
pub let bind_existing_branch : @proton_contract.Command[
  BindExistingBranch,
  WorkspaceMutation,
] = @proton_contract.command("bind_existing_branch")

///|
pub let confirm_workspaces : @proton_contract.Command[
  ConfirmWorkspaces,
  WorkspaceMutation,
] = @proton_contract.command("confirm_workspaces")

///|
pub let forget_workspace : @proton_contract.Command[
  ForgetWorkspace,
  WorkspaceMutation,
] = @proton_contract.command("forget_workspace")

///|
pub let list_tracked_runs : @proton_contract.Command[ProjectId, TrackedRuns] = @proton_contract.command(
  "list_tracked_runs",
)
