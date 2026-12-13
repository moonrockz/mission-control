///|
/// The trusted host binds an authenticated caller per request. The worker
/// lookup reloads current rights and resolved arguments for the pinned run.
/// Both methods are local snapshots obtained under the project lock.
pub(open) trait TriggerAccess {
  fn for_grant(
    Self,
    @app.ProjectId,
    @execution.Snapshot,
    @execution.Rule,
    @app.UnixMillis,
  ) -> @trigger_auth.Dispatch?
  fn worker(Self, @app.ProjectId, @execution.Request, @app.UnixMillis) -> @trigger_auth.Dispatch?
  fn caller(Self, @app.ProjectId, @app.UnixMillis) -> @trigger_auth.Context?
}

///|
/// Recheck the proposal, worker and approving caller inside the same
/// transaction. Concurrent answers cannot overwrite an earlier decision.
pub async fn TriggerExecution::answer_trigger(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
  reviewed : @app.RevisionId,
  answer : @trigger_auth.Answer,
) -> Unit {
  guard self.access is Some(access) else { raise ControlRefused }
  let snapshot = self.transact(project, _ => None)
  guard snapshot.view.attempt(id) is Some(queued) else { raise ControlRefused }
  ignore(
    self.live_transaction(project, queued.request.run, (view, _) => {
      let now = (self.locks.now)()
      guard view.attempt(id) is Some(a) &&
        a.status is (Pending | Reserved) &&
        view.relevant(a.request) &&
        view.consent(id) is Some(prior) &&
        access.caller(project, now) is Some(caller) &&
        caller.project == project &&
        caller.now == now &&
        access.worker(project, a.request, now) is Some(worker) &&
        worker.context.project == project &&
        worker.context.now == now else {
        raise ControlRefused
      }
      Some(worker.answer(caller, a.request, prior, reviewed, answer))
    }),
  )
}

///|
/// Require both the run and rule permissions before disclosing evidence.
/// Missing authority never returns cached approval history.
async fn TriggerExecution::authorized_history(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
) -> @execution.Ledger {
  guard self.access is Some(access) else { raise ControlRefused }
  let tx = self.transact(project, view => {
    let now = (self.locks.now)()
    guard access.caller(project, now) is Some(caller) &&
      caller.project == project &&
      caller.now == now &&
      view.attempt(id) is Some(a) &&
      caller.decide(ReadAudit, Run(a.request.run)).allowed() &&
      caller.decide(ReadAudit, Trigger(a.request.rule.id)).allowed() else {
      raise ControlRefused
    }
    None
  })
  tx.view
}

///|
/// Pre-authorize a pinned rule before the first observation. The host derives
/// the worker identity and the permitted arguments independently of the caller.
pub async fn TriggerExecution::grant_trigger(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  rule_id : @execution.Reference,
  revision : @execution.Reference,
  grant_id : @app.RevisionId,
  expires : @app.UnixMillis,
) -> @app.RevisionId {
  guard self.access is Some(access) else { raise ControlRefused }
  let tx = self.live_transaction(project, run, (view, _) => {
    let now = (self.locks.now)()
    guard view.current(run) is Some(snapshot) &&
      snapshot.rules
      .iter()
      .find_first(r => r.id == rule_id && r.revision == revision)
      is Some(rule) &&
      access.caller(project, now) is Some(owner) &&
      owner.project == project &&
      owner.now == now &&
      access.for_grant(project, snapshot, rule, now) is Some(worker) &&
      worker.context.project == project &&
      worker.context.now == now else {
      raise ControlRefused
    }
    Some(
      GrantChanged(
        Issued(worker.grant(owner, snapshot, rule, grant_id, expires)),
      ),
    )
  })
  guard tx.event is Some(GrantChanged(Issued(grant))) else {
    raise ControlRefused
  }
  grant.id
}

///|
/// A retired or completed run does not prevent revoking its old grant.
pub async fn TriggerExecution::revoke_trigger(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @app.RevisionId,
) -> Unit {
  guard self.access is Some(access) else { raise ControlRefused }
  ignore(
    self.transact(project, view => {
      let now = (self.locks.now)()
      guard access.caller(project, now) is Some(owner) &&
        owner.project == project &&
        owner.now == now &&
        view.grant(id) is Some(grant) else {
        raise ControlRefused
      }
      Some(owner.revoke(grant))
    }),
  )
}

///|
/// Retrieve only this request's decisions after checking current access.
pub async fn TriggerExecution::approval_history(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
) -> ReadOnlyArray[@execution.ConsentRecord] {
  self
  .authorized_history(project, id)
  .consent_history()
  .filter(c => c.review.request == id)
}

///|
/// An audit permission is independent of the right to start the action.
pub async fn TriggerExecution::authorization_history(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
) -> ReadOnlyArray[@execution.Evidence] {
  self.authorized_history(project, id).evidence().filter(e => e.request == id)
}

///|
/// A read-only notice is distinct from a pending owner decision.
#derive(Eq, Debug)
pub struct TriggerNotice {
  id : @execution.Reference
  run : @app.LiveRunId
  rule : @execution.Reference
  at : @app.UnixMillis
}

///|
/// Rebuild notices from durable starts, once per request across retries.
pub async fn TriggerExecution::trigger_notices(
  self : TriggerExecution,
  project : @app.ProjectId,
) -> ReadOnlyArray[TriggerNotice] {
  guard self.access is Some(access) else { raise ControlRefused }
  let notices : Array[TriggerNotice] = []
  ignore(
    self.transact(project, view => {
      let now = (self.locks.now)()
      guard access.caller(project, now) is Some(caller) &&
        caller.project == project &&
        caller.now == now else {
        raise ControlRefused
      }
      let seen = Map([])
      for item in view.evidence() {
        guard item.outcome == Notify &&
          !seen.contains(item.request) &&
          view.attempt(item.request) is Some(attempt) &&
          caller.can_read_notice(attempt.request) else {
          continue
        }
        seen[item.request] = true
        notices.push({
          id: item.request,
          run: item.run,
          rule: attempt.request.rule.id,
          at: item.at,
        })
      }
      None
    }),
  )
  ReadOnlyArray::from_array(notices)
}
