///|
/// Collection, contribution and disclosure never imply each other.
#derive(Eq, Debug)
pub(all) enum ImprovementOperation {
  Collect
  Dispatch
  Contribute
  Read
  Propose
  Review
  Assist
  Draft
  Trial
  Compensate
  Promote
  Adopt
}

///|
/// Stable Moon-Lander entitlement name for this operation.
pub fn ImprovementOperation::name(self : ImprovementOperation) -> String {
  match self {
    Collect => "improvement.collect"
    Dispatch => "improvement.dispatch"
    Contribute => "improvement.contribute"
    Read => "improvement.read"
    Propose => "improvement.propose"
    Review => "improvement.review"
    Assist => "improvement.assist"
    Draft => "improvement.draft"
    Trial => "improvement.trial"
    Compensate => "improvement.compensate"
    Promote => "improvement.promote"
    Adopt => "improvement.adopt"
  }
}

///|
/// An exact authorization target within the selected project.
#derive(Eq, Debug)
pub(all) enum ImprovementTarget {
  Project
  Source(@evidence.Source, @evidence.Subject)
  Intent(@evidence.Reference)
  Destination(@evidence.Reference)
  Supporting(@evidence.Reference)
  Plan(@evidence.Subject)
  CloseIssue(@execution.CloseIssue)
  WorkflowSource(@execution.SourceLocation)
}

///|
/// Host policy authors use this same mapping for exact grants. The project
/// root is shared with trigger policy. No parent edges are implicit.
pub fn improvement_resource(
  tenant : @host_auth.Tenant,
  project : @app.ProjectId,
  target : ImprovementTarget,
) -> @host_auth.Resource raise @host_auth.NameError {
  let (kind, identity) = match target {
    Project => return @trigger_auth.resource(tenant, project, Project)
    WorkflowSource(location) =>
      ("improvement-workflow-source", ToJson::to_json((project, location)))
    Plan(target) => ("improvement-plan", ToJson::to_json((project, target)))
    CloseIssue(e) =>
      (
        "improvement-close-issue",
        ToJson::to_json(
          (
            project,
            e.attempt.text,
            e.repository.text,
            e.issue.text,
            e.receipt.text,
          ),
        ),
      )
    Source(source, subject) =>
      ("improvement-source", ToJson::to_json((project, source, subject)))
    Intent(ref_) => ("improvement-intent", ToJson::to_json((project, ref_)))
    Destination(ref_) =>
      ("improvement-destination", ToJson::to_json((project, ref_)))
    Supporting(ref_) =>
      ("improvement-reference", ToJson::to_json((project, ref_)))
  }
  {
    tenant,
    kind: @host_auth.ResourceKind::parse(kind),
    id: @host_auth.ResourceId::parse(
      @runs.sha256_hex(@utf8.encode(identity.stringify())),
    ),
  }
}

///|
priv struct ImprovementAccess {
  policy : TriggerAuthority
  actor : @host_auth.Access
  scope : (@app.ProjectId) -> TriggerAuthority?
  caller : &@host_auth.AccessProvider
  seconds : Int64
}

///|
fn ImprovementService::access(
  self : ImprovementService,
  project : @app.ProjectId,
  caller? : &@host_auth.AccessProvider,
) -> ImprovementAccess raise ImprovementError {
  guard (self.authority)(project) is Some(policy) && policy.project == project else {
    raise Denied
  }
  let seconds = (self.now)().to_int64() / 1000L
  let provider = caller.unwrap_or(policy.worker)
  guard provider.verify(policy.profile, seconds) is Verified(actor) else {
    raise Denied
  }
  if caller is None && actor.actor().kind is Person {
    raise Denied
  }
  { policy, actor, seconds, scope: self.authority, caller: provider, }
}

///|
fn ImprovementAccess::allows(
  self : ImprovementAccess,
  op : ImprovementOperation,
  target : ImprovementTarget,
) -> Bool {
  self.decision(op, target) is Some(d) && d.allowed()
}

///|
fn ImprovementAccess::decision(
  self : ImprovementAccess,
  op : ImprovementOperation,
  target : ImprovementTarget,
) -> @host_auth.Decision? {
  let policy = self.policy
  try {
    let resource = improvement_resource(policy.tenant, policy.project, target)
    let request = @host_auth.Request::new(
      @host_auth.Entitlement::parse(op.name()),
      resource,
    )
    Some(
      policy.authority.decide(Verified(self.actor), request, now=self.seconds),
    )
  } catch {
    _ => None
  }
}

///|
/// A project URN in the subject cannot be redirected by an optional scope.
fn feedback_scope(r : @evidence.Record) -> @app.ProjectId raise {
  let explicit = match r.fact {
    Reported({ capture: Some(c), .. }) => c.scope
    _ => None
  }
  if r.key.subject is Project(ref_) && ref_.text.has_prefix("urn:mc:proj:") {
    let project = @app.ProjectId(ref_.text)
    guard explicit.unwrap_or(project) == project else { raise Denied }
    return project
  }
  explicit.unwrap_or(r.key.project)
}

///|
fn ImprovementAccess::permits(
  self : ImprovementAccess,
  op : ImprovementOperation,
  r : @evidence.Record,
) -> Bool {
  guard self.policy.project == r.key.project &&
    self.allows(op, Project) &&
    self.allows(op, Source(r.key.source, r.key.subject)) else {
    return false
  }
  if r.trial is Some(tag) &&
    @improvements.run(r.key.subject) != Some(tag.participant) &&
    !self.allows(op, Source(RunLog, Run(tag.participant))) {
    return false
  }
  if r.fact is Reported(f) {
    let p = feedback_scope(r) catch { _ => return false }
    if p != r.key.project {
      guard self.in_project(p) is Some(other) &&
        other.allows(op, Project) &&
        other.allows(Read, Project) &&
        other.allows(op, Source(r.key.source, r.key.subject)) &&
        other.allows(Read, Source(r.key.source, r.key.subject)) else {
        return false
      }
    }
    for link in f.supporting {
      if !self.allows(Read, Supporting(link)) {
        return false
      }
    }
  }
  true
}

///|
fn ImprovementAccess::author(
  self : ImprovementAccess,
) -> @evidence.Author raise {
  let actor = self.actor.actor()
  guard actor.kind is Person else { raise Denied }
  {
    issuer: @evidence.Reference(actor.issuer.text()),
    subject: @evidence.Reference(actor.subject.text()),
  }
}

///|
/// Always verify the same principal against the other project's own profile.
fn ImprovementAccess::in_project(
  self : ImprovementAccess,
  id : @app.ProjectId,
) -> ImprovementAccess? {
  if self.policy.project == id {
    return Some(self)
  }
  guard (self.scope)(id) is Some(policy) &&
    policy.project == id &&
    self.caller.verify(policy.profile, self.seconds) is Verified(actor) &&
    actor.actor() == self.actor.actor() else {
    return None
  }
  Some({ ..self, policy, actor, })
}
