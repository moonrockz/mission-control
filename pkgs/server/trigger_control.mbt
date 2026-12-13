///|
#derive(Debug)
pub suberror TriggerMutationError {
  MutationConflict
  StaleReview
}

///|
/// Persist the control and its reply in the same project append. Reopening
/// the journal after a lost reply cannot spend another approval or grant.
pub async fn TriggerExecution::control_trigger(
  self : TriggerExecution,
  input : @app.TriggerMutation,
) -> @app.TriggerReceipt {
  guard self.access is Some(access) else { raise ControlRefused }
  let project = input.project
  let run = input.run
  let rule_id = @execution.Reference(input.rule.text)
  let revision = @execution.Reference(input.revision.to_string())
  let reply : Ref[@app.TriggerReceipt?] = Ref(None)
  fn decide(
    view : @execution.Ledger,
    pinned : PinnedRun?,
  ) -> @execution.Event? raise {
    let now = (self.locks.now)()
    guard access.caller(project, now) is Some(caller) &&
      caller.now == now &&
      caller.project == project else {
      raise ControlRefused
    }
    let receipt = caller.control_receipt(input)
    if input.control is Adopt(_, _) &&
      !may_read_trigger(caller, run, rule_id, ReadAudit) {
      raise ControlRefused
    }
    if view.save_intent(receipt.key) is Some(_) {
      raise MutationConflict
    }
    if view.receipt(receipt.key) is Some(prior) {
      guard prior.payload == receipt.payload else { raise MutationConflict }
      reply.val = Some(prior.result)
      return None
    }
    let (change, result) : (@execution.ControlEffect, @app.RevisionId) = match
      input.control {
      Adopt(review, issued) => {
        let selection : @app.TriggerSelection = {
          project,
          run,
          rule: input.rule,
          revision: input.revision,
        }
        let plan = self.adoption_plan(view, pinned, caller, selection, issued)
        guard plan.report.permitted else { raise ControlRefused }
        guard plan.report.review == review &&
          view.adoption(plan.preview, plan.preview.after, true) == Adopted else {
          raise StaleReview
        }
        (
          Adopt(
            run,
            plan.preview.after,
            @execution.Reference(review.to_string()),
            now,
          ),
          receipt.key,
        )
      }
      Respond(id, answer) => {
        let request = @execution.Reference(id.to_string())
        guard view.attempt(request) is Some(a) &&
          a.request.run == run &&
          a.request.rule.id == rule_id &&
          a.request.rule.revision == revision &&
          a.attention() is Some(Answer(_) | ActionItem(_)) &&
          caller.can_respond(a) else {
          raise ControlRefused
        }
        (
          Reply(request, @execution.Reference(receipt.key.to_string()), answer),
          receipt.key,
        )
      }
      Revoke(id) => {
        guard view.grant(id) is Some(grant) &&
          grant.run == run &&
          grant.rule == rule_id &&
          grant.revision == revision else {
          raise ControlRefused
        }
        (@execution.ControlEffect::from_event(caller.revoke(grant)), id)
      }
      Approve(id, review) | Reject(id, review) => {
        let request = @execution.Reference(id.to_string())
        guard view.attempt(request) is Some(a) &&
          a.status == Pending &&
          a.request.run == run &&
          a.request.rule.id == rule_id &&
          a.request.rule.revision == revision &&
          view.relevant(a.request) &&
          view.consent(request) is Some(prior) &&
          access.worker(project, a.request, now) is Some(worker) &&
          worker.context.project == project &&
          worker.context.now == now else {
          raise ControlRefused
        }
        let answer : @trigger_auth.Answer = if input.control is Approve(_, _) {
          Approve
        } else {
          Reject
        }
        let event = worker.answer(caller, a.request, prior, review, answer)
        (@execution.ControlEffect::from_event(event), receipt.key)
      }
      op => {
        guard view.current(run) is Some(snapshot) &&
          snapshot.life == Active &&
          snapshot.rules
          .iter()
          .find_first(r => r.id == rule_id && r.revision == revision)
          is Some(rule) else {
          raise ControlRefused
        }
        match op {
          Grant(expires) => {
            guard access.for_grant(project, snapshot, rule, now) is Some(worker) &&
              worker.context.project == project &&
              worker.context.now == now else {
              raise ControlRefused
            }
            let grant = worker.grant(
              caller,
              snapshot,
              rule,
              receipt.key,
              expires,
            )
            (Grant(Issued(grant)), grant.id)
          }
          Pause | Resume => {
            let pause = op == Pause
            caller.authorize_pause(rule_id, pause)
            let scope : @execution.Scope = {
              workflow: snapshot.workflow,
              rule: rule_id,
            }
            (
              Control(
                scope,
                pause,
                @execution.Reference(receipt.key.to_string()),
              ),
              receipt.key,
            )
          }
          _ => raise ControlRefused
        }
      }
    }
    let stored = { ..receipt, result: { reference: result, at: now, }, }
    reply.val = Some(stored.result)
    Some(Commanded(stored, change))
  }
  if input.control is Revoke(_) {
    ignore(self.transact(project, view => decide(view, None)))
  } else {
    ignore(self.live_transaction(project, run, decide))
  }
  guard reply.val is Some(result) else { raise ControlRefused }
  result
}
