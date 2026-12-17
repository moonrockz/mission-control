///|
#derive(Debug)
pub suberror TriggerQueryError {
  AmbiguousRun
  EntryUnavailable
}

///|
fn trigger_status(attempt : @execution.Attempt) -> String {
  match attempt.status {
    Reserved => "reserved"
    Pending => "pending"
    Started => "started"
    Uncertain => "uncertain"
    Suppressed(reason) =>
      match reason {
        Condition(Cleared) => "cleared"
        Condition(Unknown) => "unknown"
        Condition(Match) => "suppressed"
        Inactive => "inactive"
        Replaced => "replaced"
        Loop => "cycle"
        DepthLimit => "depth-limit"
        Cooldown(_) => "cooldown"
        Suspended => "paused"
        Prohibited => "prohibited"
      }
    Closed(outcome) =>
      match outcome {
        Forbidden => "denied"
        Unavailable => "unavailable"
        Obsolete => "obsolete"
        InvalidResponse => "invalid-response"
        Failed(_) | Check(false, _) => "failed"
        Check(true, _) => "passed"
        Draft(_) => "drafted"
        Role(_, Continue(_)) => "continue"
        Role(_, CutScope(_)) => "cut-scope"
        Role(_, AskOwner(_, _)) =>
          if attempt.resolution is Some(_) {
            "answered"
          } else {
            "ask-owner"
          }
        Item(_) =>
          if attempt.resolution is Some(_) {
            "resolved"
          } else {
            "open"
          }
        Agent(_) | Issue(_, _) => "completed"
      }
  }
}

///|
fn may_read_trigger(
  caller : @trigger_auth.Context,
  run : @app.LiveRunId,
  id : @execution.Reference,
  right : @trigger_auth.Operation,
) -> Bool raise {
  caller.decide(right, Run(run)).allowed() &&
  caller.decide(right, Trigger(id)).allowed()
}

///|
/// Read only the pinned rules and the private journal. Filtering precedes
/// selection and ambiguity checks so an inaccessible run is never counted.
pub async fn TriggerExecution::read_triggers(
  self : TriggerExecution,
  input : @app.TriggerRead,
) -> ReadOnlyArray[@app.TriggerEntry] {
  guard self.access is Some(access) else { raise ControlRefused }
  let project = input.project
  let entries : Array[@app.TriggerEntry] = []
  ignore(
    self.transact(project, view => {
      let now = (self.locks.now)()
      guard access.caller(project, now) is Some(caller) &&
        caller.project == project &&
        caller.now == now else {
        raise ControlRefused
      }
      fn add(
        run : @app.LiveRunId,
        rule : @execution.Rule,
        detail : @app.TriggerDetail,
      ) -> Unit raise {
        entries.push({
          project,
          run,
          rule: @app.TriggerKey(rule.id.text),
          revision: @app.WorkflowDigest(rule.revision.text),
          detail,
        })
      }
      match input.query {
        List | Show(_) => {
          let latest : Map[
            (@app.LiveRunId, @execution.Reference, @execution.Reference),
            @execution.Attempt,
          ] = Map([])
          for a in view.history() {
            let req = a.request
            let key = (req.run, req.rule.id, req.rule.revision)
            if latest.get(key) is Some(prior) && prior.admitted > a.admitted {
              continue
            }
            latest[key] = a
          }
          for snapshot in view.snapshots() {
            if input.run is Some(run) && snapshot.run != run {
              continue
            }
            for rule in snapshot.rules {
              if input.query is Show(key) && key.text != rule.id.text {
                continue
              }
              guard may_read_trigger(caller, snapshot.run, rule.id, Inspect) else {
                continue
              }
              add(
                snapshot.run,
                rule,
                Definition({
                  overview: Some(
                    self.overview(
                      caller,
                      snapshot,
                      rule,
                      latest.get((snapshot.run, rule.id, rule.revision)),
                      view,
                    ),
                  ),
                  workflow: @app.WireWorkflowName(snapshot.workflow.text),
                  paused: view.paused({
                    workflow: snapshot.workflow,
                    rule: rule.id,
                  }),
                  definition: if input.query is Show(_) {
                    rule.canonical
                  } else {
                    None
                  },
                }),
              )
            }
          }
        }
        _ => {
          let reasons = Map([])
          let decisions : Map[
            @execution.Reference,
            Array[@app.TriggerDecisionEvidence],
          ] = Map([])
          if input.query is History(_) {
            for step in view.audit_steps() {
              match step {
                Consent(record) => {
                  let review = record.review
                  let sequence = decisions.get(review.request).unwrap_or([])
                  let outcome = match record.state {
                    Requested => "approval requested"
                    Approved => "approved"
                    Rejected => "rejected"
                    Consumed => "approval consumed"
                  }
                  sequence.push({
                    at: record.at,
                    actor: Some(
                      if record.state is (Approved | Rejected) {
                        review.owner
                      } else {
                        review.actor
                      },
                    ),
                    grantor: if record.state == Consumed {
                      Some(review.owner)
                    } else {
                      None
                    },
                    policy: Some(review.policy),
                    target: Some(review.resource),
                    operation: review.operation.text,
                    outcome,
                    reason: "approval_required",
                  })
                  decisions[review.request] = sequence
                  reasons[review.request] = outcome
                }
                Assessment(entry) => {
                  reasons[entry.request] = entry.reason.text
                  let sequence = decisions.get(entry.request).unwrap_or([])
                  sequence.push(decision_evidence(entry))
                  decisions[entry.request] = sequence
                }
              }
            }
          }
          for a in view.history() {
            let req = a.request
            if input.run is Some(run) && req.run != run {
              continue
            }
            if input.query is History(Some(key)) && key.text != req.rule.id.text {
              continue
            }
            if input.query is Action(item) && item.to_string() != req.id.text {
              continue
            }
            guard may_read_trigger(caller, req.run, req.rule.id, Inspect) else {
              continue
            }
            let id = @app.ActionItemId(req.id.text)
            match input.query {
              History(_) => {
                guard may_read_trigger(caller, req.run, req.rule.id, ReadAudit) else {
                  continue
                }
                add(
                  req.run,
                  req.rule,
                  Activity({
                    request: id,
                    at: a.admitted,
                    audit: Some(
                      self.trigger_audit(
                        caller,
                        a,
                        decisions.get(req.id).unwrap_or([]),
                      ),
                    ),
                    status: trigger_status(a),
                    reason: if view.consent(req.id)
                      is Some({ state: Rejected, .. }) {
                      Some("approval_rejected")
                    } else {
                      reasons.get(req.id)
                    },
                    answer: if caller.can_respond(a) {
                      view.answer(req.id)
                    } else {
                      None
                    },
                  }),
                )
              }
              Approvals => {
                guard a.status == Pending &&
                  view.relevant(req) &&
                  view.consent(req.id) is Some(record) &&
                  record.state == Requested &&
                  access.worker(project, req, now) is Some(worker) &&
                  worker.context.now == now &&
                  worker.context.project == project else {
                  continue
                }
                let review = record.review
                // A pure reconstruction checks that the caller could actually
                // decide this exact request. No answer is appended by a read.
                ignore(
                  worker.answer(caller, req, record, review.payload, Approve),
                ) catch {
                  _ => continue
                }
                add(
                  req.run,
                  req.rule,
                  Approval({
                    request: id,
                    review: review.payload,
                    expires: review.expires,
                    operation: @app.TriggerKey(review.operation.text),
                    destination: review.resource,
                    worker: review.actor,
                  }),
                )
              }
              Actions | Action(_) => {
                guard caller.can_respond(a) else { continue }
                let (question, text) = match a.attention() {
                  Some(Answer(text)) => (true, text)
                  Some(ActionItem(text)) => (false, text)
                  _ => continue
                }
                add(req.run, req.rule, Action({ request: id, question, text, }))
              }
              List | Show(_) => ()
            }
          }
        }
      }
      None
    }),
  )
  if input.query is (Show(_) | Action(_)) {
    guard !entries.is_empty() else { raise EntryUnavailable }
    guard entries.length() == 1 else { raise AmbiguousRun }
  }
  ReadOnlyArray::from_array(entries)
}
