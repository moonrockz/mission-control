///|
/// The decision service receives the exact resource for each operation.
pub(all) enum TriggerOperation {
  Start(@execution.Attempt)
  Reconcile(@execution.Attempt)
  Control(@execution.Scope, Bool)
  Adopt(@execution.Preview)
  Resolve(@execution.Attempt, @execution.Reference)
}

///|
/// Use a current local decision at the serialized start boundary. These methods
/// must not wait for a remote service. Unknown relevance cannot permit a start.
pub(open) trait TriggerDecisionPort {
  fn decide(Self, @app.ProjectId, TriggerOperation) -> @execution.Decision
  fn conditions(Self, @app.ProjectId, @execution.Request) -> @execution.Conditions
}

///|
priv enum DisabledAuthority {
  NoTriggerAuthority
}

///|
impl TriggerDecisionPort for DisabledAuthority with fn decide(_, _, _) {
  Unavailable
}

///|
impl TriggerDecisionPort for DisabledAuthority with fn conditions(_, _, _) {
  Unknown
}

///|
/// A registered check binds an identifier to a trusted implementation.
/// No program text is accepted from the rule.
pub(open) trait TriggerCheck {
  async fn run(Self, @app.ProjectId, @execution.Request) -> TriggerCheckResult
}

///|
/// Include only safe result references and the fingerprints of declared writes.
pub(all) struct TriggerCheckResult {
  passed : Bool
  result : @execution.Reference
  writes : ReadOnlyArray[@execution.Write]
}

///|
/// The durable session service supplies a new or resumed turn.
pub(all) enum TriggerTurn {
  New
  Resume(@execution.Reference)
}

///|
/// Obtain the current run policy and remaining turn budget for both paths.
pub(all) struct TriggerModel {
  policy : @model_policy.ResolutionRequest
  turn : TriggerTurn
  remaining : Int32
}

///|
/// A durable session receipt. Only a structured delivery verdict is retained.
pub(all) struct TriggerSessionResult {
  session : @execution.Reference
  response : Json
  writes : ReadOnlyArray[@execution.Write]
}

///|
/// Start a budgeted turn in the durable session service with the selected model.
pub(open) trait TriggerSessions {
  fn model(Self, @app.ProjectId, @execution.Request) -> TriggerModel
  async fn enlist(
    Self,
    @app.ProjectId,
    @execution.Request,
    TriggerTurn,
    @model_policy.ApprovedModelSelection,
    Int32,
  ) -> TriggerSessionResult
}

///|
/// A provider must return both an issue reference and a verifiable receipt.
pub(open) trait TriggerIssues {
  async fn open_issue(Self, @app.ProjectId, @execution.Request, String) -> (
    @execution.Reference,
    @execution.Reference,
  )
}

///|
/// Only positive evidence for this generation permits closing or retrying it.
pub(all) enum TriggerEvidence {
  Unknown
  Verified(@execution.Outcome, ReadOnlyArray[@execution.Write])
  SafeToRetry(@execution.Reference)
}

///|
/// Look up trusted check IDs, configured repository IDs, and the session service.
/// Implementations must scope provider idempotency keys to project and request.
/// Async calls must cooperate with cancellation. After 30 seconds the worker
/// stops waiting and requires reconciliation before any retry.
pub(open) trait TriggerProviders {
  fn check(Self, @app.ProjectId, @execution.Reference) -> &TriggerCheck?
  fn sessions(Self, @app.ProjectId, @execution.Reference) -> &TriggerSessions?
  fn repository(Self, @app.ProjectId, @execution.Reference) -> &TriggerIssues?
  async fn reconcile(Self, @app.ProjectId, @execution.Attempt) -> TriggerEvidence
}

///|
/// Provider calls happen only after the durable start has released its lock.
async fn TriggerExecution::invoke(
  self : TriggerExecution,
  project : @app.ProjectId,
  request : @execution.Request,
  authorization : @execution.Ledger?,
  generation : Int64,
) -> (@execution.Outcome, ReadOnlyArray[@execution.Write]) {
  guard self.providers is Some(providers) else { return (Unavailable, []) }
  match request.rule.action {
    DraftImprovement(_) => {
      guard self.drafts is Some(host) && authorization is Some(prior) else {
        return (Unavailable, [])
      }
      let result = host.invoke(project, request, prior, generation) catch {
        ImprovementError::Denied => return (Forbidden, [])
        Refusal(_) as err => {
          // A failure building the response can follow a successful append.
          // Keep the attempt uncertain until recovery verifies the receipt.
          if host.receipt(project, request) is SafeToRetry(_) {
            return (Obsolete, [])
          }
          raise err
        }
        err => raise err
      }
      (Draft(result.summary.run_id), [])
    }
    RunCheck(id) => {
      guard providers.check(project, id) is Some(check) else {
        return (Unavailable, [])
      }
      let reply = check.run(project, request)
      (Check(reply.passed, reply.result), reply.writes)
    }
    CreateActionItem(_) => (Item(request.id), [])
    OpenIssue(repo, body) => {
      guard providers.repository(project, repo) is Some(dest) else {
        return (Unavailable, [])
      }
      let (issue, receipt) = dest.open_issue(project, request, body)
      (Issue(issue, receipt), [])
    }
    EnlistAgent(role) => {
      guard providers.sessions(project, role) is Some(sessions) else {
        return (Unavailable, [])
      }
      let model = sessions.model(project, request)
      guard model.remaining > 0 &&
        @model_policy.resolve_model(model.policy) is Selected(selection) else {
        return (Forbidden, [])
      }
      let reply = sessions.enlist(
        project,
        request,
        model.turn,
        selection,
        model.remaining,
      )
      if role.text != "delivery-manager" {
        return (Agent(reply.session), reply.writes)
      }
      let verdict = @execution.verdict(reply.response) catch {
        _ => return (InvalidResponse, reply.writes)
      }
      (Role(reply.session, verdict), reply.writes)
    }
  }
}

///|
/// The worker polls even while authority is unavailable. Preserve the first
/// interruption and every change of evidence, without appending the same
/// interruption on each poll. A consent change begins a new interval.
fn record_host_decision(
  view : @execution.Ledger,
  event : @execution.Event?,
) -> @execution.Event? {
  guard event is Some(Assessed(current)) && current.outcome == Indeterminate else {
    return event
  }
  for step in view.audit_steps().rev_iter() {
    match step {
      Consent(c) if c.review.request == current.request => break
      Assessment(previous) if previous.request == current.request => {
        if { ..previous, at: current.at, } == current {
          return None
        }
        break
      }
      _ => ()
    }
  }
  event
}

///|
/// Start only on a fresh allow. Returning None means no work started.
/// An unavailable decision leaves queued work intact for a later recheck.
pub async fn TriggerExecution::dispatch(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
) -> @execution.Attempt? {
  let snapshot = self.transact(project, _ => None)
  guard snapshot.view.attempt(id) is Some(queued) else { return None }
  let authorization : Ref[@execution.Ledger?] = Ref(None)
  let tx = self.live_transaction(project, queued.request.run, (view, pinned) => {
    guard view.attempt(id) is Some(a) &&
      a.status is (Reserved | Pending) &&
      !view.awaiting_writer(a.request) &&
      !view.paused(a.request.scope()) else {
      return None
    }
    if !view.relevant(a.request) {
      return Some(Decided(id, Obsolete))
    }
    let conditions = match (self.hosted, pinned) {
      (Some(host), Some(run)) =>
        host.current_conditions(project, a.request, run.summary)
      (Some(_), None) => @execution.Conditions::Unknown
      (None, _) => self.decision.conditions(project, a.request)
    }
    match conditions {
      Cleared => return Some(Decided(id, Obsolete))
      Unknown => return None
      Match => ()
    }
    if self.access is Some(access) {
      let now = (self.locks.now)()
      guard access.worker(project, a.request, now) is Some(host) &&
        host.context.project == project &&
        host.context.now == now else {
        return record_host_decision(
          view,
          Some(@trigger_auth.unavailable(a.request, view.consent(id), now)),
        )
      }
      if a.request.rule.action is DraftImprovement(_) {
        authorization.val = Some(view)
      }
      let event = host.event(a.request, view.consent(id), ledger=view) catch {
        @trigger_auth.Refusal::UnavailableAuthority =>
          Some(@trigger_auth.unavailable(a.request, view.consent(id), now))
        _ => Some(Decided(id, Deny(@execution.Reference("authority/stale"))))
      }
      return record_host_decision(view, event)
    }
    if view.consent(id) is Some(_) {
      return None
    }
    let decision = self.decision.decide(project, Start(a))
    if decision == Unavailable {
      return None
    }
    Some(Decided(id, decision))
  })
  guard tx.event
    is Some(
      Decided(_, Allow(_))
      | ConsentChanged({ state: Consumed, .. })
      | Assessed({ outcome: Automatic | Notify | Preauthorized(_), .. }),
    ) &&
    tx.view.attempt(id) is Some(started) else {
    return None
  }
  let event : @execution.Event = try
    @async.with_timeout(self.provider_timeout_ms, () => {
      self.invoke(
        project,
        started.request,
        authorization.val,
        started.generation,
      )
    })
  catch {
    _ => Lost(id)
  } noraise {
    (result, writes) => Finished(id, result, writes)
  }
  let done = self.transact(project, view => {
    guard view.attempt(id) is Some(a) &&
      a.generation == started.generation &&
      a.status is (Started | Uncertain) else {
      return None
    }
    if event is Lost(_) && a.status == Uncertain {
      return None
    }
    Some(event)
  })
  done.view.attempt(id)
}

///|
/// Recover an interrupted start without sending the action again. Reconcile
/// outside the lock. Reject a stale reply after another recovery or retry.
pub async fn TriggerExecution::recover(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
) -> @execution.Attempt? {
  let snapshot = self.transact(project, _ => None)
  guard snapshot.view.attempt(id) is Some(queued) else { return None }
  let tx = self.live_transaction(project, queued.request.run, (view, _) => {
    guard view.attempt(id) is Some(a) && a.status == Started else {
      return None
    }
    Some(Lost(id))
  })
  guard tx.view.attempt(id) is Some(a) && a.status == Uncertain else {
    return tx.view.attempt(id)
  }
  guard self.decision.decide(project, Reconcile(a)) is Allow(_) &&
    self.providers is Some(providers) else {
    return Some(a)
  }
  let evidence = match a.request.rule.action {
    DraftImprovement(_) =>
      match self.drafts {
        Some(host) => host.receipt(project, a.request)
        None => Unknown
      }
    CreateActionItem(_) => TriggerEvidence::Verified(Item(id), [])
    _ =>
      @async.with_timeout(self.provider_timeout_ms, () => {
        providers.reconcile(project, a)
      }) catch {
        _ => Unknown
      }
  }
  let result = self.transact(project, view => {
    guard view.attempt(id) == Some(a) &&
      self.decision.decide(project, Reconcile(a)) is Allow(_) else {
      return None
    }
    match evidence {
      Unknown => None
      Verified(outcome, writes) => Some(Finished(id, outcome, writes))
      SafeToRetry(proof) => Some(RetrySafe(id, proof))
    }
  })
  result.view.attempt(id)
}
