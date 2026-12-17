///|
fn capture_feedback(
  input : @app.ImprovementRequest,
) -> @evidence.Feedback raise {
  guard input.operation == Feedback && input.get("text") is Some(text) else {
    raise Denied
  }
  let links = if input.get("links") is Some(raw) {
    split_selection(raw).map(s => @evidence.Reference(s))
  } else {
    []
  }
  @evidence.Feedback(text, supporting=links, capture={
    context: input.get("context"),
    scope: input.get("scope").map(s => @app.ProjectId(s)),
    build: input.get("build").map(s => @evidence.Reference(s)),
    environment: input.get("environment").map(s => @evidence.Reference(s)),
  })
}

///|
/// A workspace-bound tool can only contribute as a verified non-person.
/// It never receives the caller's review projection or owner credentials.
async fn App::contribute_feedback(
  self : App,
  input : @app.AgentFeedback,
) -> String raise Refusal {
  guard self.agent_feedback.val is Some(svc) else {
    raise Refusal("Agent feedback is unavailable.")
  }
  ignore(self.resolve_workspace_root(input.workspace))
  let project = input.workspace.project
  let fields : Array[@app.ImprovementField] = [
    { name: "target", value: input.target, },
    { name: "text", value: input.text, },
    {
      name: "context",
      value: input.context.unwrap_or(input.workspace.workspace.to_string()),
    },
  ]
  if input.scope is Some(p) {
    fields.push({ name: "scope", value: p.to_string(), })
  }
  if input.build is Some(b) {
    fields.push({ name: "build", value: b, })
  }
  if input.environment is Some(e) {
    fields.push({ name: "environment", value: e, })
  }
  if input.links is Some(l) {
    fields.push({ name: "links", value: l, })
  }
  guard @app.improvement_request(
      project,
      input.request,
      Feedback,
      ReadOnlyArray::from_array(fields),
    )
    is Some(request) else {
    raise Refusal("Invalid feedback fields.")
  }
  try {
    let access = svc.access(project)
    let source : @evidence.Source = Agent(access.identity())
    let subject = feedback_subject(input.target)
    let occurrence = improvement_id(
      ToJson::to_json((input.workspace, input.request)),
    )
    svc.contribute(
      project,
      access.policy.worker,
      source,
      subject,
      occurrence,
      capture_feedback(request),
    )
    observation_id({ project, source, subject, occurrence, })
  } catch {
    _ =>
      raise Refusal(
        "Cannot record feedback. Check the selection, request and agent permissions.",
      )
  }
}
