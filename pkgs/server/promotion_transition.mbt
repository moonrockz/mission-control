///|
/// The preview for a new selection is a separate decision. Excluded peers
/// remain visible only to people with their own read permission.
pub async fn WorkflowPromotions::preview_adoption(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  promotion : @app.RevisionId,
  selection : ReadOnlyArray[@app.LiveRunId],
) -> PromotionPreview {
  let mode = @execution.TransitionMode::Selective(promotion)
  let access = self.access(project, caller, mode)
  let view = self.trials.execution.transact(project, _ => None).view
  guard !selection.is_empty() &&
    view.batch(promotion) is Some(parent) &&
    parent.decision.mode == Automatic &&
    view.proof(promotion) is Some(proof) else {
    raise UnknownDecision
  }
  let mut result = None
  self.repository.with_head(project, Some(promotion), head => {
    let d = {
      ..parent.decision,
      actor: access.author(),
      mode,
      previewed: self.trials.now(),
      head: head.commit,
    }
    guard access.can_review(d) else { raise Denied }
    guard head.verify(parent) == proof &&
      matches_promotion(project, d.source, head.files) else {
      raise DifferentMerge
    }
    guard matches_promotion(project, d.source, promotion_files(self.folder)) else {
      raise NotSynchronized
    }
    let rows = self.inspect(caller, d, selection, None)
    result = Some(PromotionPreview::{
      id: trial_digest(@execution.promotion_payload(d, rows)),
      decision: d,
      runs: rows,
      comparison: None,
      patch: None,
    })
  })
  guard result is Some(p) else { raise MissingProof }
  p
}

///|
/// Persist only the reviewed rows. Rechecking versions at evaluation time
/// lets independent peers proceed even when one run went stale.
pub async fn WorkflowPromotions::select(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  preview : PromotionPreview,
) -> Unit {
  let d = preview.decision
  guard d.project == project &&
    d.mode is Selective(_) &&
    preview.id == trial_digest(@execution.promotion_payload(d, preview.runs)) else {
    raise ChangedPreview
  }
  ignore(
    self.trials.execution.transact(project, view => {
      guard self.access(project, caller, d.mode).can_review(d) else {
        raise Denied
      }
      if view.batch(preview.id) is Some(_) {
        return None
      }
      let now = self.trials.now()
      guard now >= d.previewed else { raise ChangedPreview }
      Some(
        Promotion(
          Authorized({
            id: preview.id,
            decision: d,
            runs: preview.runs,
            approved: now,
          }),
        ),
      )
    }),
  )
}

///|
fn grantor_of(decision : @host_auth.Decision) -> @execution.Delegation? raise {
  guard decision.grantor is Some(person) else { return None }
  let kind = match person.kind {
    Person => "person"
    Service => "service"
    Agent => "agent"
  }
  Some({
    issuer: @evidence.Reference(person.issuer.text()),
    subject: @evidence.Reference(person.subject.text()),
    kind: @evidence.Reference(kind),
  })
}

///|
fn ImprovementAccess::transition_grant(
  self : ImprovementAccess,
  d : @execution.PromotionDecision,
  row : @execution.RunImpact,
) -> @execution.TransitionGrants? raise {
  let op = promotion_operation(d.mode)
  guard self.can_review(d) &&
    self.visible_run(row.run, row.rule) &&
    self.decision(op, Project) is Some(project) &&
    project.allowed() &&
    self.decision(op, Plan(Run(d.plan))) is Some(plan) &&
    plan.allowed() &&
    self.decision(op, WorkflowSource(d.source.location)) is Some(source) &&
    source.allowed() &&
    self.decision(op, Source(Automation(row.rule), Run(row.run))) is Some(rule) &&
    rule.allowed() &&
    self.decision(op, Plan(Run(row.run))) is Some(run) &&
    run.allowed() else {
    return None
  }
  Some({
    project: grantor_of(project),
    plan: grantor_of(plan),
    source: grantor_of(source),
    run: grantor_of(run),
    rule: grantor_of(rule),
  })
}

///|
/// The head lease encloses both the immutable archive write and the journal
/// append. A crash between the two leaves only an unreferenced archive.
async fn WorkflowPromotions::evaluate(
  self : WorkflowPromotions,
  caller : &@host_auth.AccessProvider,
  batch : @execution.PromotionBatch,
  row : @execution.RunImpact,
  head : PromotionHead,
) -> Unit {
  let d = batch.decision
  let project = d.project
  let exec = self.trials.execution
  let proof = head.verify(batch)
  let prior = exec.transact(project, view => {
      guard self.access(project, caller, d.mode).can_review(d) else {
        raise Denied
      }
      if view.proof(batch.promotion()) is Some(saved) {
        guard saved == proof else { raise DifferentMerge }
        return None
      }
      Some(Promotion(Verified(proof)))
    }).view
  if prior.transition(batch.id, row.run) is Some(_) {
    return
  }
  let matching = (d.mode == Automatic || head.commit == d.head) &&
    matches_promotion(project, d.source, head.files)
  let access = self.access(project, caller, d.mode)
  let mut candidate = None
  if matching &&
    prior.eligibility(batch, row, self.trials.now()) == Eligible &&
    access.transition_grant(d, row) is Some(_) {
    guard matches_promotion(project, d.source, promotion_files(self.folder)) else {
      raise NotSynchronized
    }
    let wf = self.trials.runs.promoted_definition(
      project,
      row.run,
      d.source,
      files=head.files,
    )
    guard prior.trial(d.trial) is Some(t) else { raise UnknownDecision }
    let change = promotion_rule(t.selection.pins[0])
    guard wf.triggers.iter().any(r => r.rule == change) else {
      raise DifferentMerge
    }
    candidate = Some(change)
  }
  let tx = exec.live_transaction(project, row.run, (view, pinned) => {
    if view.transition(batch.id, row.run) is Some(_) {
      return None
    }
    let latest = self.access(project, caller, d.mode)
    guard latest.author() == d.actor &&
      pinned is Some(bound) &&
      view.current(row.run) is Some(current) else {
      raise Denied
    }
    let grant = latest.transition_grant(d, row)
    let at = self.trials.now()
    let eligibility = if !row.selected {
      @execution.Eligibility::Skip(Excluded)
    } else if !matching {
      Skip(Superseded)
    } else if grant is None {
      Skip(Unauthorized)
    } else {
      view.eligibility(batch, row, at)
    }
    let (result, rule) : (@execution.TransitionResult, @execution.Rule?) = match
      eligibility {
      Skip(reason) => (Skipped(reason), None)
      Eligible => {
        guard candidate is Some(change) else { raise ChangedPreview }
        let proposed = bound.execution_rule(change)
        if bound.summary.stage != row.stage ||
          bound.summary.workflow_digest != row.structure ||
          bound.summary.status != Active ||
          proposed.id.text != row.rule.text {
          (Skipped(Incompatible), None)
        } else {
          (Applied, Some(proposed))
        }
      }
    }
    Some(
      Promotion(
        Evaluated(
          {
            batch: batch.id,
            run: row.run,
            actor: d.actor,
            grants: grant,
            head: head.commit,
            version: current.version,
            generation: current.generation,
            at,
            result,
          },
          rule,
        ),
      ),
    )
  })
  if tx.event is Some(Promotion(Evaluated({ result: Applied, .. }, _))) {
    self.trials.runs.source_wake.signal()
  }
}

///|
pub struct PromotionReport {
  decision : @execution.PromotionDecision
  runs : ReadOnlyArray[@execution.RunImpact]
  receipt : @execution.MergeReceipt?
  outcomes : ReadOnlyArray[@execution.Transition]
  pending : Bool
}

///|
pub async fn WorkflowPromotions::report(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
) -> PromotionReport {
  let view = self.trials.execution.transact(project, _ => None).view
  guard view.batch(id) is Some(batch) else { raise UnknownDecision }
  let d = batch.decision
  let access = self.access(project, caller, d.mode)
  guard access.can_review(d) else { raise Denied }
  let outcomes = []
  let visible = batch.runs.filter(row => access.visible_run(row.run, row.rule))
  let mut pending = false
  for row in batch.runs {
    if view.transition(id, row.run) is Some(record) {
      if access.visible_run(row.run, row.rule) {
        outcomes.push(record)
      }
    } else {
      pending = true
    }
  }
  {
    decision: d,
    runs: visible,
    receipt: view.proof(batch.promotion()),
    outcomes: ReadOnlyArray::from_array(outcomes),
    pending,
  }
}

///|
/// Each row receives a fresh synchronized head and fresh permissions.
/// Duplicate deliveries skip durable results, including exclusions.
pub async fn WorkflowPromotions::reconcile(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
  limit~ : Int32 = 100,
) -> PromotionReport {
  let view = self.trials.execution.transact(project, _ => None).view
  guard view.batch(id) is Some(batch) else { raise UnknownDecision }
  guard self
    .access(project, caller, batch.decision.mode)
    .can_review(batch.decision) else {
    raise Denied
  }
  let mut left = limit
  for row in batch.runs {
    if left <= 0 {
      break
    }
    if view.transition(id, row.run) is Some(_) {
      continue
    }
    let mut visited = false
    self.repository.with_head(project, Some(batch.promotion()), head => {
      self.evaluate(caller, batch, row, head)
      visited = true
    })
    guard visited else { raise MissingProof }
    left -= 1
  }
  self.report(project, caller, id)
}
