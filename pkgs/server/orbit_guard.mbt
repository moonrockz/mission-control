///|
let demo_readers : ReadOnlyArray[String] = [
  @app.repository_setup.name(),
  @app.guided_setup.name(),
  @app.open_project.name(),
  @app.show_project.name(),
  @app.list_workspaces.name(),
  @app.open_workspace.name(),
  @app.list_tracked_runs.name(),
  @app.list_runs.name(),
  @app.list_products.name(),
  @app.list_planning.name(),
  @app.list_workspace_sources.name(),
  @app.list_workspace_intent.name(),
  @app.list_workspace_dictionary.name(),
  @app.list_workspace_knowledge.name(),
  @app.list_workspace_comments.name(),
  @app.read_workspace_source.name(),
  @app.read_document_text.name(),
  @app.read_review_files.name(),
  @app.read_resource_view.name(),
  @app.read_scorecard.name(),
  @app.read_rule_plan.name(),
  @app.read_rule_definition.name(),
  @app.list_workspace_problems.name(),
  @app.evaluate_workspace_sdlc.name(),
  @app.list_workflows.name(),
  @app.show_workflow.name(),
  @app.validate_workflows.name(),
  @app.inspect_effective_workflow.name(),
  @app.get_ui_config.name(),
  @app.list_config_files.name(),
  @app.list_agent_sessions.name(),
  @app.read_agent_session.name(),
  @app.list_workspace_work.name(),
  @app.list_workspace_reviews.name(),
  @app.issue_plan.name(),
  @app.query_intake.name(),
  @app.query_work.name(),
  @app.query_mixed_work.name(),
]

///|
/// Only the local readers and the handlers with their own demo checks can
/// receive a demo target. This also covers worker calls and nested targets
/// (for example a publication request with a workspace and a project ID).
fn App::guard_demo_operation(
  self : App,
  name : String,
  request : Json,
) -> Unit raise Refusal {
  if demo_readers.contains(name) {
    return
  }
  let ids : Map[String, Bool] = Map([])
  for entry in self.projects.entries() {
    if self.demo_area.contains(entry.check_folder()) {
      ids[entry.id.to_string()] = true
      for root in entry.known_roots() {
        ids[@core.workspace_id_of(root).to_string()] = true
      }
    }
  }
  if ids.is_empty() {
    return
  }
  fn targets_demo(value : Json) -> Bool {
    match value {
      String(id) => ids.contains(id)
      Array(children) => children.iter().any(targets_demo)
      Object(fields) => fields.values().any(targets_demo)
      _ => false
    }
  }
  if targets_demo(request) {
    raise Refusal(orbit_offline)
  }
}

///|
async fn App::setup_project(
  self : App,
  project : @app.ProjectId?,
) -> @app.Project? noraise {
  let projects = self.describe(self.projects)
  match project {
    Some(id) => projects.iter().find_first(p => p.id == id)
    None if self.after_demo_exit() =>
      @core.last_opened(projects.filter(p => !p.demo))
    None => @core.last_opened(projects)
  }
}

///|
/// Keep the user's mount roots, configuration files and environment out of
/// the demo. File readers still resolve the demo's own project configuration.
fn App::workspace_environment(
  self : App,
  root : @core.FolderPath?,
) -> @core.HostEnv {
  if root is Some(path) && self.demo_area.contains(path) {
    @core.HostEnv::empty(self.host_env.platform)
  } else {
    self.host_env
  }
}
