///|
/// Installed only with the instance's normal execution and authority ports.
priv struct DraftHost {
  journal : TriggerExecution
  app : App
  improvements : ImprovementService
  access : HostAccess
}

///|
async fn DraftHost::invoke(
  self : DraftHost,
  project : @app.ProjectId,
  request : @execution.Request,
  prior : @execution.Ledger,
  generation : Int64,
) -> @app.LiveRunDetail {
  guard prior.attempt(request.id) is Some(attempt) &&
    attempt.request == request &&
    !prior.paused(request.scope()) &&
    prior.relevant(request) else {
    raise Denied
  }
  guard request.rule.action is DraftImprovement(revision) &&
    revision == request.rule.revision &&
    request.rule.canonical is Some(text) else {
    raise Denied
  }
  let rule = @workflows.Trigger::parse(text) catch { _ => raise Denied }
  guard rule.revision().to_string() == revision.text &&
    rule.action is DraftImprovement(template) else {
    raise Denied
  }
  let binding = self.app.live_runs.trigger_binding(project, request.run)
  guard binding.workflow.to_string() != "improvement-v1" &&
    !binding.parents.iter().any(p => p.0.to_string() == "improvement-v1") else {
    raise Denied
  }
  let start : PlanStart = match template.target {
    Current => Child(request.run, binding.summary.version)
    Product(p) => Product(@app.RunProductRef(p.to_string()))
    Work(w) => Work(@app.WorkItemRef(w.to_string()))
  }
  let revisions = template.learnings.map(id => @evidence.Reference(id))
  let content : DraftContent = {
    change: @evidence.Reference(template.change.to_string()),
    measure: @evidence.Reference(template.measure.to_string()),
  }
  let worker = self.improvements.access(project)
  let dispatch = () => {
    self.access.dispatch_for(
      project,
      request.run,
      request.rule,
      Some(request),
      (self.app.now)(),
    )
  }
  guard dispatch() is Some(original) else { raise Denied }
  let latest = Ref(prior)
  self.improvements.submit(
    self.app.live_runs,
    project,
    self.app.entry_of(project).folder(),
    worker.policy.worker,
    @evidence.Reference(request.id.text),
    start,
    revisions,
    Trigger(request.run),
    Some(content),
    None,
    () => {
      let current = self.improvements.access(project) catch {
        _ => return false
      }
      guard current.actor.actor() == worker.actor.actor() &&
        dispatch() is Some(now) &&
        now.inputs == original.inputs &&
        now.limits == original.limits else {
        return false
      }
      let decision = now.event(
        request,
        prior.consent(request.id),
        ledger=latest.val,
      ) catch {
        _ => return false
      }
      decision
      is Some(
        ConsentChanged({ state: Consumed, .. })
        | Assessed({ outcome: Preauthorized(_), .. }),
      )
    },
    trigger={ journal: self.journal, request, latest, generation, },
  )
}

///|
priv struct DraftCommit {
  journal : TriggerExecution
  request : @execution.Request
  latest : Ref[@execution.Ledger]
  generation : Int64
}

///|
/// Match the normal live-run then trigger lock order. A consumed decision
/// is proof of the start. Grants must still be active at the actual append.
async fn DraftCommit::commit(
  self : DraftCommit,
  project : @app.ProjectId,
  append : async () -> Int64 raise Refusal,
) -> Int64 raise Refusal {
  let result : Ref[Result[Int64, Error]?] = Ref(None)
  LiveRunStore::with_project_lock(self.journal.locks, project, () => {
    result.val = Some(
      try {
        let ledger = self.journal.locked(project, (_, _) => None).view
        guard ledger.attempt(self.request.id) is Some(current) &&
          current.request == self.request &&
          current.generation == self.generation &&
          current.status is Started &&
          ledger.within_window(self.request.id, (self.journal.locks.now)()) &&
          !ledger.paused(self.request.scope()) &&
          ledger.relevant(self.request) else {
          raise Denied
        }
        self.latest.val = ledger
        Ok(append())
      } catch {
        err => Err(err)
      },
    )
  }) catch {
    err => raise Refusal(err.message())
  }
  guard result.val is Some(Ok(version)) else {
    raise Refusal("Unable to confirm the current draft request.")
  }
  version
}

///|
/// Look up the durable run before deciding a retry is safe. Never start work here.
async fn DraftHost::receipt(
  self : DraftHost,
  project : @app.ProjectId,
  request : @execution.Request,
) -> TriggerEvidence {
  let worker = self.improvements.access(project)
  let key = plan_key(
    project,
    worker.identity(),
    Trigger(request.run),
    @evidence.Reference(request.id.text),
  )
  let book = self.improvements.book(project, _ => None)
  if book.plans.iter().find_first(p => p.key == key) is Some(p) {
    if self.app.live_runs.store.val.stream_version(project, p.run) is Some(_) {
      let plan = self.improvements.plan(
        self.app.live_runs,
        project,
        worker.policy.worker,
        p.run,
      )
      guard plan.origin == Trigger(request.run) &&
        plan.request.text == request.id.text else {
        return Unknown
      }
      return Verified(Draft(plan.run), [])
    }
  }
  SafeToRetry(@execution.Reference(key.text))
}

///|
/// Read the reservation even when the trigger worker has not saved its result.
async fn DraftHost::cause(
  self : DraftHost,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> @execution.Cause {
  let book = self.improvements.book(project, _ => None)
  guard book.plans.iter().find_first(p => p.run == run) is Some(plan) else {
    raise CorruptEvidence
  }
  match plan.origin {
    Trigger(_) => FromAttempt(@execution.Reference(plan.request.text))
    Manual | Assisted => Independent
  }
}
