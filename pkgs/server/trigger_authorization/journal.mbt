///|
/// A trusted provider builds this from the current verified worker, the
/// registered destination and the resolved inputs. Never accept it on a wire.
pub(all) struct Dispatch {
  context : Context
  limits : Limits
  inputs : @app.RevisionId
  expires : @app.UnixMillis
}

///|
fn hash_fields(fields : Array[String]) -> @app.RevisionId raise Refusal {
  let hex = @runs.sha256_hex(@utf8.encode(ToJson::to_json(fields).stringify()))
  @app.RevisionId(hex) catch {
    _ => raise InvalidScope
  }
}

///|
fn principal_id(person : @auth.Principal) -> @app.RevisionId raise Refusal {
  let kind = match person.kind {
    Person => "person"
    Service => "service"
    Agent => "agent"
  }
  hash_fields([person.issuer.text(), kind, person.subject.text()])
}

///|
priv struct Binding {
  actor : @app.RevisionId
  owner : @app.RevisionId
  target : @app.RevisionId
  digest : @app.RevisionId
}

///|
fn Scope::binding(
  scope : Scope,
  owner : @auth.Principal,
) -> Binding raise Refusal {
  let (op, destination) = scope.effect()
  let resource = resource(scope.tenant, scope.project, destination) catch {
    _ => raise InvalidScope
  }
  let action = match scope.rule.action {
    RunCheck(id) | EnlistAgent(id) => [id.text]
    CreateActionItem(text) => [text]
    DraftImprovement(rev) => [rev.text]
    OpenIssue(id, body) => [id.text, body]
  }
  let cap = match scope.limits.capability {
    Forbidden | Unavailable => raise InvalidScope
    ReadOnly => "read"
    WorkspaceWrite => "write"
    BudgetedVerdict => "verdict"
  }
  let floor = match scope.limits.floor {
    Prohibited => raise InvalidScope
    Approval => "approval"
    Automatic => "automatic"
    Notify => "notify"
  }
  let target = hash_fields([
    resource.tenant.text(),
    resource.kind.text(),
    resource.id.text(),
  ])
  let actor = principal_id(scope.worker)
  let grantor = principal_id(owner)
  let digest = hash_fields([
    scope.tenant.text(),
    scope.project.to_string(),
    scope.run.to_string(),
    scope.workflow.text,
    scope.rule.id.text,
    scope.rule.revision.text,
    scope.rule.source.text,
    op.name(),
    target.to_string(),
    ToJson::to_json(action).stringify(),
    cap,
    floor,
    scope.limits.arguments.to_string(),
    scope.limits.disclosure.map(d => d.text).unwrap_or(""),
    actor.to_string(),
    grantor.to_string(),
  ])
  { actor, owner: grantor, target, digest, }
}

///|
/// Include the granted scope and the specific observation in every review.
fn Approval::review(
  self : Approval,
  owner : @auth.Principal,
  generation : Int64,
  grant : @app.RevisionId?,
) -> @execution.Review raise Refusal {
  let req = self.request
  let binding = self.scope.binding(owner)
  let policy = hash_fields([self.revision.text()])
  let payload = hash_fields(
    [
      binding.digest.to_string(),
      generation.to_string(),
      grant.map(id => id.to_string()).unwrap_or(""),
      req.binding_generation.to_string(),
      req.id.text,
      req.observation.occurrence.text,
      req.observation.observed.to_int64().to_string(),
      self.inputs.to_string(),
      policy.to_string(),
      self.requested.to_int64().to_string(),
      self.expires.to_int64().to_string(),
      ..req.observation.inputs.map(r => r.text),
    ],
  )
  {
    generation,
    operation: evidence(self.scope.effect().0.name()),
    grant,
    request: req.id,
    run: req.run,
    revision: req.rule.revision,
    actor: binding.actor,
    owner: binding.owner,
    resource: binding.target,
    policy,
    payload,
    issued: self.requested,
    expires: self.expires,
  }
}

///|
/// Reconstruct the typed request only from the current host and committed
/// attempt. The saved digest binds this reconstruction to what was reviewed.
fn Dispatch::restore(
  self : Dispatch,
  request : @execution.Request,
  prior : @execution.ConsentRecord,
) -> Approval raise Refusal {
  let ctx = self.context
  if self.limits.capability is Unavailable {
    raise UnavailableAuthority
  }
  let (operation, _) = effect_of(request.rule.action, request.run)
  let check = ctx.decide(operation, Trigger(request.rule.id)) catch {
    _ => raise UnavailableAuthority
  }
  if check.outcome() == Indeterminate {
    raise UnavailableAuthority
  }
  guard check.allowed() && ctx.caller is Verified(worker) else {
    raise MissingRight(operation)
  }
  let grant = match check.grant {
    Some(id) => Some(hash_fields([id.text()]))
    None => None
  }
  let scope = Scope(
    tenant=ctx.tenant,
    project=ctx.project,
    worker=worker.actor(),
    request~,
    limits=self.limits,
  )
  guard check.revision is Some(revision) else { raise UnavailableAuthority }

  let state : State = match prior.state {
    Requested => Pending
    Approved => Approved(ctx.owner)
    Rejected => Rejected(ctx.owner)
    Consumed => Consumed
  }
  let restored : Approval = {
    scope,
    request,
    inputs: self.inputs,
    revision,
    state,
    requested: prior.review.issued,
    expires: prior.review.expires,
  }
  guard restored.review(ctx.owner, prior.review.generation, grant) ==
    prior.review else {
    raise StaleApproval
  }
  restored
}

///|
pub fn Dispatch::answer(
  self : Dispatch,
  actor : Context,
  request : @execution.Request,
  prior : @execution.ConsentRecord,
  reviewed : @app.RevisionId,
  answer : Answer,
) -> @execution.Event raise Refusal {
  guard prior.state == Requested else { raise AlreadyDecided }
  guard actor.owner == self.context.owner && prior.review.payload == reviewed else {
    raise StaleApproval
  }
  let approval = self.restore(request, prior)
  let current = self.context.assess(
    request,
    self.limits,
    inputs=self.inputs,
    expires=self.expires,
    approval~,
  )
  guard current.result is Awaiting(_) else { raise StaleApproval }
  ignore(actor.answer(approval, answer))
  ConsentChanged({
    review: prior.review,
    at: actor.now,
    state: match answer {
      Approve => Approved
      Reject => Rejected
    },
  })
}

///|
fn evidence(text : String) -> @execution.Reference raise Refusal {
  @execution.Reference(text) catch {
    _ => raise InvalidScope
  }
}

///|
/// Called inside the same project transaction as the conditional start.
/// An indeterminate outcome never starts the worker.
pub fn Dispatch::event(
  self : Dispatch,
  request : @execution.Request,
  prior : @execution.ConsentRecord?,
  ledger? : @execution.Ledger,
) -> @execution.Event? raise Refusal {
  let ctx = self.context
  let approval = match prior {
    None => None
    Some(record) =>
      Some(
        self.restore(request, record) catch {
          UnavailableAuthority =>
            return Some(
              self.audit(request, { checks: [], result: Indeterminate, }),
            )
          reason =>
            return Some(
              self.audit(request, { checks: [], result: Denied(reason), }),
            )
        },
      )
  }
  let exception = match ledger {
    Some(view) => self.current_grant(request, view)
    None => None
  }
  let assessment = ctx.assess(
    request,
    self.limits,
    inputs=self.inputs,
    expires=self.expires,
    exception?,
    approval?,
  )
  let generation = match ledger {
    Some(view) => view.attempt(request.id).map(a => a.generation).unwrap_or(0L)
    None => prior.map(record => record.review.generation).unwrap_or(0L)
  }
  let grant = match assessment.checks.iter().next() {
    Some(check) =>
      match check.grant {
        Some(id) => Some(hash_fields([id.text()]))
        None => None
      }
    None => None
  }
  match assessment.result {
    Awaiting(a) if prior is None =>
      Some(
        ConsentChanged({
          review: a.review(ctx.owner, generation, grant),
          state: Requested,
          at: ctx.now,
        }),
      )
    Awaiting(_) => None
    Consume(a) =>
      Some(
        ConsentChanged({
          review: a.review(ctx.owner, generation, grant),
          state: Consumed,
          at: ctx.now,
        }),
      )
    _ => Some(self.audit(request, assessment))
  }
}
