///|
/// Reserve an ID namespace outside the generated IDs of live sessions. Include
/// the workspace in the identity so an old selection cannot follow a reset.
let orbit_session_prefix = "sample-orbit-"

///|
fn orbit_sessions(
  target : @app.WorkspaceRef,
) -> Array[@app.AgentSessionDetailDto] {
  let workspace_id = target.workspace.to_string()
  let prefix = orbit_session_prefix +
    intake_hash(target.to_json().stringify()) +
    "-"
  fn sample(
    id : String,
    label : String,
    prompt : String,
    answer : String,
  ) -> @app.AgentSessionDetailDto {
    {
      summary: {
        session_id: prefix + id,
        provider_id: "Sample",
        status: Closed,
        mutation_policy: ReadOnly,
        action_id: "general",
        workspace_id,
        turn_count: 1,
        target_label: Some(label),
        provenance: None,
        active_turn_id: None,
        external_handle: None,
        total_usage: @app.AgentUsageDto::zero(),
        last_committed_sequence: 1L,
      },
      turns: [
        {
          turn_id: "sample-1",
          prompt,
          status: Completed,
          streamed_text: "",
          reasoning_text: "",
          answer,
          structured_output: None,
          tool_activities: [],
          usage: None,
          proposals: [],
          verification: None,
        },
      ],
      last_committed_sequence: 1L,
      events: [],
    }
  }
  [
    sample(
      "criteria", "Draft reminder acceptance criteria", "Suggest an acceptance test for Calendar reminder #42.",
      "Sample suggestion for add-calendar-reminder. For a 03:05 meeting in New York on 8 March, expect one alert at 01:55. See kb/reminder-example.md.",
    ),
    sample(
      "policy", "Review reminder policy", "Review the proposed reminder policy for Calendar reminder #42.",
      "Sample suggestion for Calendar engineering. Subtract ten minutes in UTC before displaying local time. Check the example dates against kb/reminder-policy.md.",
    ),
  ]
}

///|
async fn App::orbit_session(
  self : App,
  id : String,
) -> @app.AgentSessionDetailDto raise Refusal {
  for entry in self.projects.entries() {
    if self.demo_area.contains(entry.check_folder()) {
      for root in entry.known_roots() {
        let target : @app.WorkspaceRef = {
          project: entry.id,
          workspace: @core.workspace_id_of(root),
        }
        if orbit_sessions(target)
          .iter()
          .find_first(d => d.summary.session_id == id)
          is Some(detail) {
          ignore(self.orbit_workspace(target))
          return detail
        }
      }
    }
  }
  raise Refusal("This sample session is unavailable. Open the demo again.")
}

///|
fn require_live_session(id : String) -> Unit raise Refusal {
  if id.has_prefix(orbit_session_prefix) {
    raise Refusal(orbit_offline)
  }
}

///|
/// The CLI also accepts absolute paths. Reject a nested folder or an alias
/// before inspecting configuration or probing any live provider.
async fn App::require_live_agent_folder(
  self : App,
  path : @core.FolderPath,
) -> Unit raise Refusal {
  if self.demo_area.contains(path) ||
    (
      self.machine.real_path(path) is Resolved(real) &&
      self.demo_area.contains(real)
    ) {
    raise Refusal(orbit_offline)
  }
}
