///|
/// A trusted host supplies a closure adapter and read-only lookup by stable
/// project and opening attempt. A lookup can never retry a closure.
pub(open) trait TrialIssues {
  // Wait for capacity here. Closure must hand off before its first suspension.
  async fn prepare_closure(Self, @app.ProjectId, @execution.CloseIssue) -> Bool
  async fn close_issue(Self, @app.ProjectId, @execution.CloseIssue) -> @execution.Reference
  async fn lookup_closure(Self, @app.ProjectId, @execution.CloseIssue) -> @execution.Reference?
}

///|
fn WorkflowTrials::remedy_owner(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  view : @execution.Ledger,
  effect : @execution.CloseIssue,
) -> @evidence.Author raise {
  let access = self.owner(project, caller, Compensate)
  guard access.allows(Compensate, CloseIssue(effect)) &&
    view.effect(effect.attempt) == Some(effect) &&
    view.trial_for(effect.attempt) is Some(tag) &&
    view.attempt(effect.attempt) is Some(a) &&
    view.trial(tag.trial) is Some(t) &&
    view.participant(tag) is Some((Restored | Finished, _)) else {
    raise Denied
  }
  access.trial_scope(
    t.selection.terms.plan,
    [tag.participant, a.request.run],
    Compensate,
  )
  access.read_automation(a.request.run, a.request.rule.id)
  access.author()
}

///|
/// Record an independent human decision. No provider is contacted here.
pub async fn WorkflowTrials::decide_closure(
  self : WorkflowTrials,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  effect : @execution.CloseIssue,
  approve~ : Bool,
) -> Unit {
  ignore(
    self.execution.transact(project, view => {
      let owner = self.remedy_owner(project, caller, view, effect)
      guard view.remedy(effect.attempt) is None else { raise Denied }
      Some(Trial(Decide(effect, owner, approve)))
    }),
  )
}

///|
fn WorkflowTrials::may_close(
  self : WorkflowTrials,
  project : @app.ProjectId,
  view : @execution.Ledger,
  r : @execution.Remedy,
) -> Bool {
  guard (self.improvements.authority)(project) is Some(policy) &&
    policy.project == project else {
    return false
  }
  try
    self.remedy_owner(project, policy.owner_access, view, r.effect) == r.owner
  catch {
    _ => false
  }
}

///|
/// Consume before sending. After a crash or timeout only inspect the receipt.
/// No scheduler or rollback path invokes this operation.
pub async fn WorkflowTrials::dispatch_closure(
  self : WorkflowTrials,
  project : @app.ProjectId,
  id : @execution.Reference,
  provider : &TrialIssues,
) -> @execution.Remedy {
  let mut result : @execution.RemedyStatus = Unknown
  let prior = self.execution.transact(project, _ => None).view
  let mut prepared = false
  if prior.remedy(id) is Some(approved) &&
    approved.status == Approved &&
    self.may_close(project, prior, approved) {
    let ready = @async.with_timeout(self.execution.provider_timeout_ms, () => {
      provider.prepare_closure(project, approved.effect)
    }) catch {
      _ => false
    }
    if !ready {
      return approved
    }
    prepared = true
  }
  let tx = @async.with_task_group(group => {
    self.execution.transact(
      project,
      view => {
        guard view.remedy(id) is Some(r) else { raise Denied }
        if r.status != Approved {
          return None
        }
        Some(
          Trial(
            RemedyResult(
              id,
              if prepared && self.may_close(project, view, r) {
                Sending
              } else {
                Revoked
              },
            ),
          ),
        )
      },
      entered=tx => {
        guard tx.event is Some(Trial(RemedyResult(_, Sending))) &&
          tx.view.remedy(id) is Some(r) else {
          return
        }
        let signal : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
        group.spawn_bg(() => {
          let mut signalled = false
          defer (if !signalled {
            ignore(signal.try_put(()) catch { _ => false })
          })
          result = @async.with_timeout(self.execution.provider_timeout_ms, () => {
            if !self.may_close(project, tx.view, r) {
              return @execution.RemedyStatus::Revoked
            }
            ignore(signal.try_put(()))
            signalled = true
            Closed(provider.close_issue(project, r.effect).text)
          }) catch {
            _ => Unknown
          }
        })
        signal.get()
      },
    )
  })
  guard tx.view.remedy(id) is Some(r) else { raise Denied }
  if !(r.status is (Sending | Unknown)) {
    return r
  }
  if tx.event is None {
    guard self.may_close(project, tx.view, r) else { raise Denied }
    let proof = @async.with_timeout(self.execution.provider_timeout_ms, () => {
      provider.lookup_closure(project, r.effect)
    }) catch {
      _ => None
    }
    if proof is Some(receipt) {
      result = Closed(receipt.text)
    }
  }
  let done = self.execution.transact(project, view => {
    guard view.remedy(id) is Some(latest) &&
      latest.status is (Sending | Unknown) &&
      latest.status != result else {
      return None
    }
    Some(Trial(RemedyResult(id, result)))
  })
  guard done.view.remedy(id) is Some(finalized) else { raise Denied }
  finalized
}
