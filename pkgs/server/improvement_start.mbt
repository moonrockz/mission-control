///|
/// The run's reviewable artifacts, including the exact accepted revision links.
pub struct ImprovementPlan {
  run : @app.LiveRunId
  start : PlanStart
  origin : DraftOrigin
  actor : @evidence.Author
  request : @evidence.Reference
  revisions : ReadOnlyArray[@evidence.Reference]
  content : DraftContent
}

///|
/// An agent can return content for the selected revisions only.
pub(all) struct DraftAnswer {
  revisions : ReadOnlyArray[@evidence.Reference]
  content : DraftContent
}

///|
fn PlanStart::subject(self : PlanStart) -> @evidence.Subject {
  match self {
    Product(p) => Product(p)
    Work(w) => Work(w)
    Child(run, _) => Run(run)
  }
}

///|
fn PlanStart::binding(self : PlanStart) -> @app.LiveRunBinding raise {
  match self {
    Product(p) => @app.LiveRunBinding(level=Change, product=p)
    Work(w) => @app.LiveRunBinding(level=Change, work_item=w)
    Child(run, _) =>
      @app.LiveRunBinding(
        level=SubWorkflow,
        parent_run_id=run,
        parent_stage_id=@app.WireStageId("improve"),
      )
  }
}

///|
fn ReviewBook::accepted(
  self : ReviewBook,
  view : ImprovementView,
  access : ImprovementAccess,
  revisions : ReadOnlyArray[@evidence.Reference],
  assist~ : Bool = false,
) -> ReadOnlyArray[CitedLearning] raise ImprovementError {
  guard !revisions.is_empty() else { raise Denied }
  let selected = []
  let seen = Set([])
  for id in revisions {
    guard !seen.contains(id) &&
      self.claims.iter().find_first(l => l.id == id) is Some(learning) &&
      learning.status is Accepted &&
      learning.reviewer is Some(_) else {
      raise Denied
    }
    seen.insert(id)
    let evidence = view.selection(access, learning.citations, assist~)
    selected.push(CitedLearning::{ learning, evidence, })
  }
  ReadOnlyArray::from_array(selected)
}

///|
/// Reserved requests are invisible until their corresponding run exists.
pub async fn ImprovementService::plan(
  self : ImprovementService,
  runs : LiveRunService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  run : @app.LiveRunId,
) -> ImprovementPlan {
  let before = self.access(project, caller~)
  let view = self.review(project, caller)
  let book = self.book(project, _ => None)
  guard book.plans.iter().find_first(p => p.run == run) is Some(p) else {
    raise Denied
  }
  let (summary, _) = runs.trigger_run(project, run)
  let access = self.access(project, caller~)
  guard access.actor.actor() == before.actor.actor() &&
    access.allows(Read, Plan(p.start.subject())) &&
    summary.workflow.to_string() == "improvement-v1" &&
    summary.binding == p.start.binding() else {
    raise Denied
  }
  let revisions = ReadOnlyArray::from_array(p.revisions)
  ignore(book.accepted(view, access, revisions))
  {
    run,
    start: p.start,
    origin: p.origin,
    actor: p.actor,
    request: p.request,
    revisions,
    content: p.content,
  }
}

///|
/// Both human paths bind the caller to the exact selection before any disclosure.
pub async fn ImprovementService::draft(
  self : ImprovementService,
  runs : LiveRunService,
  project : @app.ProjectId,
  folder : @core.FolderPath,
  caller : &@host_auth.AccessProvider,
  request : @evidence.Reference,
  start : PlanStart,
  revisions : ReadOnlyArray[@evidence.Reference],
  content? : DraftContent,
  agent? : async (ReadOnlyArray[CitedLearning]) -> DraftAnswer,
) -> @app.LiveRunDetail {
  let origin : DraftOrigin = match (content, agent) {
    (Some(_), None) => Manual
    (None, Some(_)) => Assisted
    _ => raise Denied
  }
  self.submit(
    runs,
    project,
    folder,
    caller,
    request,
    start,
    revisions,
    origin,
    content,
    agent,
    () => true,
  )
}

///|
fn plan_key(
  project : @app.ProjectId,
  actor : @evidence.Author,
  origin : DraftOrigin,
  request : @evidence.Reference,
) -> @evidence.Reference raise {
  match origin {
    Trigger(_) => improvement_id(ToJson::to_json((project, origin, request)))
    _ => improvement_id(ToJson::to_json((project, actor, origin, request)))
  }
}

///|
async fn ImprovementService::submit(
  self : ImprovementService,
  runs : LiveRunService,
  project : @app.ProjectId,
  folder : @core.FolderPath,
  caller : &@host_auth.AccessProvider,
  request : @evidence.Reference,
  start : PlanStart,
  revisions : ReadOnlyArray[@evidence.Reference],
  origin : DraftOrigin,
  content : DraftContent?,
  agent : (async (ReadOnlyArray[CitedLearning]) -> DraftAnswer)?,
  current : () -> Bool,
  trigger? : DraftCommit,
) -> @app.LiveRunDetail {
  let initial = self.access(project, caller~)
  let actor = if origin is Trigger(_) {
    guard !(initial.actor.actor().kind is Person) else { raise Denied }
    initial.identity()
  } else {
    initial.author()
  }
  let key = plan_key(project, actor, origin, request)
  let view = self.review(project, caller)
  let before = self.book(project, _ => None)
  let authorize = () => {
    let access = self.access(project, caller~)
    guard current() &&
      access.actor.actor() == initial.actor.actor() &&
      access.allows(Draft, Project) &&
      access.allows(Draft, Plan(start.subject())) else {
      raise Denied
    }
    let claims = before.accepted(
      view,
      access,
      revisions,
      assist=origin is Assisted,
    )
    for claim in claims {
      self.require_available(claim.evidence)
    }
    claims
  }
  let selected = authorize()
  let prior = before.plans.iter().find_first(p => p.key == key)
  let body = match (content, prior, agent) {
    (Some(body), _, _) => body
    (None, Some(p), _) => p.content
    (None, None, Some(call)) => {
      let reply = call(selected)
      guard reply.revisions == revisions else { raise Denied }
      reply.content
    }
    _ => raise Denied
  }
  let run = @app.LiveRunId(key.text)
  let book = self.book(project, book => {
    ignore(authorize())
    if book.plans.iter().find_first(p => p.key == key) is Some(old) {
      guard old.actor == actor &&
        old.origin == origin &&
        old.content == body &&
        old.start == start &&
        ReadOnlyArray::from_array(old.revisions) == revisions &&
        old.run == run &&
        old.request == request else {
        raise Denied
      }
      return None
    }
    Some(
      Reserved({
        key,
        run,
        actor,
        origin,
        request,
        start,
        revisions: revisions.iter().collect(),
        content: body,
      }),
    )
  })
  guard book.plans.iter().any(p => p.key == key) else { raise CorruptEvidence }
  let check : DraftGuard = {
    start,
    trigger,
    allowed: () => {
      ignore(authorize()) catch {
        _ => return false
      }
      true
    },
  }
  runs.start_bound(
    {
      project,
      run_id: Some(run),
      binding: start.binding(),
      workflow: @app.WireWorkflowName("improvement-v1"),
      stage: @app.WireStageId("draft"),
      step: None,
      policy: None,
    },
    folder,
    Some(check),
  )
}
