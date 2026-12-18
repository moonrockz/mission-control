// The start of each turn of the agent action `link-work`
// (`add-planning-concepts`, design AGT-1).

///|
/// The context of one turn. The server reads the milestone and the list of work
/// again for each turn, so the agent sees a link that the person made.
async fn App::prepare_link_work_turn(
  self : App,
  target : @agents_core.SubjectRef,
  prompt : @agents_core.PromptText,
  workspace_id : String,
) -> (@agents_core.ContextPacket, LinkWorkSnapshot) raise Refusal {
  guard target is ResourceId(resource_id~, ..) &&
    @core.milestone_of_resource(resource_id) is Some(milestone_id) else {
    raise Refusal(
      "The action 'link-work' needs a milestone. Its target is the resource `milestone:<id>`.",
    )
  }
  guard self.resolve_agent_workspace_ref(workspace_id) is Some(workspace) else {
    raise Refusal(
      "The action 'link-work' needs a workspace of a registered project.",
    )
  }
  let report = match
    self.list_planning({ attached: false, workspace, scope: Private, }) {
    Available(report) => report
    Unavailable(reason) => raise Refusal(reason)
  }
  if report.ledger is Unread(reason~, ..) {
    raise Refusal(reason)
  }
  let id = milestone_id.to_string()
  let found = report.milestones
    .iter()
    .filter(milestone => milestone.id == Some(id))
    .collect()
  let milestone = match found {
    [milestone] => milestone
    [] => raise Refusal("No active milestone has the id '\{id}'.")
    _ => {
      let names = found.map(milestone => milestone.document.name)
      raise Refusal(
        "More than one milestone has the id '\{id}': \{names.join(", ")}. Give each milestone its own id.",
      )
    }
  }
  // An archived document with the same identifier makes the work unknown.
  if milestone.work is Unknown(reason) {
    raise Refusal(reason)
  }
  let work = match self.read_milestone_work({ workspace, milestone_id, }) {
    Ready(work) => work
    Unavailable(reason) => raise Refusal(reason)
  }
  let context = @core.link_work_context(milestone, report.roadmaps[:], work)
  let bytes = @utf8.encode(context.system_context).length() +
    @utf8.encode(prompt.as_string()).length()
  let limit = @agents_core.ByteBudget::default().to_int()
  if bytes > limit {
    raise Refusal("Agent prompt exceeds the \{limit}-byte context budget.")
  }
  let action_id = @agents_core.ActionId(@core.AuthoringAction::LinkWork.as_id()) catch {
    _ => abort("link-work is a valid action id")
  }
  (
    @agents_core.ContextPacket(
      action_id~,
      target~,
      prompt~,
      system_context=context.system_context,
      serialized_bytes=bytes,
    ),
    { milestone_id, title: milestone.document.title, listed: context.listed, },
  )
}
