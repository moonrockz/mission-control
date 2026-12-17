///|
/// Bind the repository port to this project's synchronized checkout.
pub struct WorkflowPromotions {
  priv trials : WorkflowTrials
  priv repository : &PromotionRepository
  priv folder : @core.FolderPath
}

///|
pub fn WorkflowPromotions::WorkflowPromotions(
  trials : WorkflowTrials,
  repository : &PromotionRepository,
  folder : @core.FolderPath,
) -> WorkflowPromotions {
  { trials, repository, folder, }
}

///|
/// Constructed by the server. The selection, evidence and patch travel together.
pub struct PromotionPreview {
  id : @app.RevisionId
  decision : @execution.PromotionDecision
  runs : ReadOnlyArray[@execution.RunImpact]
  comparison : TrialReport?
  patch : PromotionPatch?
}

///|
fn promotion_operation(
  mode : @execution.TransitionMode,
) -> ImprovementOperation {
  match mode {
    Automatic => Promote
    Selective(_) => Adopt
  }
}

///|
fn WorkflowPromotions::access(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  mode : @execution.TransitionMode,
) -> ImprovementAccess raise {
  let access = match mode {
    Automatic => self.trials.owner(project, caller, Promote)
    Selective(_) => self.trials.improvements.access(project, caller~)
  }
  ignore(access.author())
  guard access.allows(Read, Project) &&
    access.allows(promotion_operation(mode), Project) else {
    raise Denied
  }
  access
}

///|
fn ImprovementAccess::can_review(
  self : ImprovementAccess,
  d : @execution.PromotionDecision,
) -> Bool raise {
  let op = promotion_operation(d.mode)
  self.author() == d.actor &&
  self.policy.project == d.project &&
  self.allows(op, Plan(Run(d.plan))) &&
  self.allows(Read, Plan(Run(d.plan))) &&
  self.allows(op, WorkflowSource(d.source.location)) &&
  self.allows(Read, WorkflowSource(d.source.location))
}

///|
fn ImprovementAccess::visible_run(
  self : ImprovementAccess,
  run : @app.LiveRunId,
  rule : @evidence.Reference,
) -> Bool {
  self.allows(Read, Plan(Run(run))) &&
  self.allows(Read, Source(RunLog, Run(run))) &&
  self.allows(Read, Source(Automation(rule), Run(run)))
}

///|
/// Bind the comparison to its observation interval, denominators and samples.
/// The original result details are retained by the trial journal.
fn comparison_revision(report : TrialReport) -> @app.RevisionId raise {
  let samples = report.comparisons.map(row => {
    let sample = (s : TrialSample) => {
      (
        s.since,
        s.until,
        s.active_ms,
        s.requests.map(r => r.text),
        s.completed.map(r => r.text),
      )
    }
    (row.run, sample(row.baseline), row.observed.map(sample))
  })
  trial_digest(
    ToJson::to_json(
      (
        report.trial.id,
        samples,
        report.results.map(r => {
          (
            r.attempt.text,
            r.participant,
            r.late,
            r.status.review_value(),
            r.remedy.map(x => (x.owner, x.status)),
          )
        }),
      ),
    ),
  )
}

///|
fn impact_reason(
  view : @execution.Ledger,
  bound : PinnedRun,
  d : @execution.PromotionDecision,
  t : @execution.TrialState,
  rule : @execution.Rule,
  current : @execution.Snapshot,
  permitted : Bool,
) -> @execution.Eligibility {
  let s = bound.summary
  if !permitted {
    return Skip(Unauthorized)
  }
  if s.status != Active || current.life != Active {
    return Skip(Inactive)
  }
  if s.workflow_digest != d.source.structure || s.workflow != d.source.workflow {
    return Skip(Incompatible)
  }
  let active = view.participation(s.run_id)
  if d.mode == Automatic &&
    t.selection.pins.iter().find_first(p => p.participant.run == s.run_id)
    is Some(pin) {
    if active != Some({ trial: t.id, participant: s.run_id, }) {
      return Skip(RolledBack)
    }
    if pin.participant.version != s.version {
      return Skip(Stale)
    }
    if pin.temporary != rule ||
      !current.rules.contains(rule) ||
      pin.original.revision.text != d.source.original.to_string() {
      return Skip(Incompatible)
    }
  } else {
    if active is Some(_) {
      return Skip(ConflictingTrial)
    }
    if current.rules.contains(rule) {
      return Skip(AlreadyCurrent)
    }
    if !current.rules
      .iter()
      .any(r => {
        r.id == rule.id &&
        t.selection.pins.iter().any(p => p.original.canonical == r.canonical) &&
        r.revision.text == d.source.original.to_string()
      }) {
      return Skip(Incompatible)
    }
  }
  Eligible
}

///|
/// Resolve all rows under the same live-run writer. Enter the journal only
/// after the asynchronous reads, so the final check and append are indivisible.
async fn WorkflowPromotions::inspect_locked(
  self : WorkflowPromotions,
  caller : &@host_auth.AccessProvider,
  d : @execution.PromotionDecision,
  selection : ReadOnlyArray[@app.LiveRunId],
  approval : PromotionPreview?,
  comparison : TrialReport?,
) -> ReadOnlyArray[@execution.RunImpact] {
  let project = d.project
  let before = self.access(project, caller, d.mode)
  guard before.can_review(d) else { raise Denied }
  let exec = self.trials.execution
  let runs = self.trials.runs
  let (plan, _) = runs.trigger_run(project, d.plan)
  guard runs.plan_unchanged(plan, d.plan_version) &&
    (
      plan.stage.to_string() == "trial-evaluation" ||
      plan.stage.to_string() == "promotion-decision"
    ) else {
    raise ChangedPreview
  }
  guard exec.transact(project, _ => None).view.trial(d.trial) is Some(t) else {
    raise UnknownDecision
  }
  let change = promotion_rule(t.selection.pins[0])
  let candidates = []
  let ids = runs.store.val.list_project_runs(project).iter().collect()
  ids.sort_by((a, b) => {
    if selection.contains(a) == selection.contains(b) {
      a.to_string().compare(b.to_string())
    } else if selection.contains(a) {
      -1
    } else {
      1
    }
  })
  for run in ids {
    if run == d.plan ||
      !before.allows(Read, Plan(Run(run))) ||
      !before.allows(Read, Source(RunLog, Run(run))) {
      continue
    }
    let bound = runs.trigger_binding(project, run)
    if bound.summary.workflow != d.source.workflow && !selection.contains(run) {
      continue
    }
    let rule = bound.execution_rule(change)
    let key = @evidence.Reference(rule.id.text)
    if !before.visible_run(run, key) {
      continue
    }
    ignore(exec.refresh_binding(bound))
    let definition = exec.transact(project, _ => None).view.definition(run)
    let expected = self.trials.runs.original_rules(
      project,
      bound,
      d.source,
      definition,
    ) catch {
      _ => None
    }
    candidates.push((bound, rule, key, expected, definition))
  }
  let mut impacts : ReadOnlyArray[@execution.RunImpact] = []
  ignore(
    exec.transact(project, view => {
      let access = self.access(project, caller, d.mode)
      guard access.can_review(d) && view.trial(d.trial) == Some(t) else {
        raise ChangedPreview
      }
      if comparison is Some(report) {
        guard report.trial == t &&
          access.trial_results(view, d.trial) == report.results else {
          raise ChangedPreview
        }
        for pin in t.selection.pins {
          access.read_samples(view, pin)
        }
        for sample in report.comparisons {
          guard view
            .participant({ trial: t.id, participant: sample.run, })
            .map(x => x.0) ==
            sample.participation else {
            raise ChangedPreview
          }
          if sample.observed is Some(period) {
            for key in period.requests {
              guard view.attempt(key) is Some(a) else { raise ChangedPreview }
              access.read_automation(sample.run, a.request.rule.id)
            }
          }
        }
      }
      let rows = []
      for (bound, rule, key, expected, definition) in candidates {
        let s = bound.summary
        let run = s.run_id
        guard access.visible_run(run, key) && view.current(run) is Some(current) else {
          raise Denied
        }
        let selected = selection.contains(run)
        let permitted = access.allows(
            promotion_operation(d.mode),
            Plan(Run(run)),
          ) &&
          access.allows(
            promotion_operation(d.mode),
            Source(Automation(key), Run(run)),
          )
        let prior = current.rules.iter().find_first(r => r.id == rule.id)
        let revision = match prior {
          None => None
          Some(r) => Some(@app.WorkflowDigest(r.revision.text))
        }
        let initial = impact_reason(view, bound, d, t, rule, current, permitted)
        let eligibility = if initial == Eligible {
          if expected is Some(original) &&
            definition == view.definition(run) &&
            current.rules ==
            original.map(r => {
              if d.mode == Automatic && selected && r.id == rule.id {
                rule
              } else {
                r
              }
            }) {
            initial
          } else {
            @execution.Eligibility::Skip(Incompatible)
          }
        } else {
          initial
        }
        rows.push(@execution.RunImpact::{
          run,
          version: s.version,
          generation: current.generation,
          stage: s.stage,
          structure: s.workflow_digest,
          rule: key,
          revision,
          selected,
          eligibility,
        })
      }
      guard rows.iter().filter(r => r.selected).count() == selection.length() else {
        raise Denied
      }
      impacts = ReadOnlyArray::from_array(rows)
      if approval is Some(p) {
        let now = self.trials.now()
        guard impacts == p.runs &&
          d == p.decision &&
          now >= d.previewed &&
          trial_digest(@execution.promotion_payload(d, impacts)) == p.id else {
          raise ChangedPreview
        }
        if view.batch(p.id) is Some(_) {
          return None
        }
        return Some(
          Promotion(
            Authorized({ id: p.id, decision: d, runs: impacts, approved: now, }),
          ),
        )
      }
      None
    }),
  )
  if approval is Some(_) && d.mode == Automatic {
    runs.record_plan_decision(project, d.plan, d.plan_version, promotion=true)
  }
  impacts
}

///|
async fn WorkflowPromotions::inspect(
  self : WorkflowPromotions,
  caller : &@host_auth.AccessProvider,
  d : @execution.PromotionDecision,
  selection : ReadOnlyArray[@app.LiveRunId],
  approval : PromotionPreview?,
  comparison? : TrialReport,
) -> ReadOnlyArray[@execution.RunImpact] {
  let mut result : Result[ReadOnlyArray[@execution.RunImpact], Error]? = None
  self.trials.runs.store.val.with_project_lock(d.project, () => {
    result = Some(
      Ok(self.inspect_locked(caller, d, selection, approval, comparison)) catch {
        err => Err(err)
      },
    )
  })
  match result {
    Some(Ok(rows)) => rows
    Some(Err(err)) => raise err
    None => raise ChangedPreview
  }
}

///|
/// A trial decision alone cannot prepare a change. Rebuild the entire preview
/// on consent, including evidence as of the original cutoff.
async fn WorkflowPromotions::review(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  trial : @app.RevisionId,
  approval : PromotionPreview?,
) -> PromotionPreview {
  let access = self.access(project, caller, Automatic)
  let previewed = match approval {
    Some(p) => p.decision.previewed
    None => self.trials.now()
  }
  let report = self.trials.report_at(project, caller, trial, previewed)
  let t = report.trial
  guard t.activated is Some(start) && start <= previewed else {
    raise ChangedPreview
  }
  if approval is Some(p) && p.comparison != Some(report) {
    raise ChangedPreview
  }
  let terms = t.selection.terms
  let plan = terms.plan
  ignore(self.trials.improvements.plan(self.trials.runs, project, caller, plan))
  let first = t.selection.pins[0]
  let (summary, _) = self.trials.runs.trigger_run(
    project,
    first.participant.run,
  )
  let mut result = None
  self.repository.with_head(project, None, head => {
    let patch = promotion_patch(
      project,
      head,
      summary.workflow,
      t.selection.pins,
    )
    guard self.repository.writable(project, patch.source.location) else {
      raise ProtectedSource
    }
    let decision : @execution.PromotionDecision = {
      project,
      plan,
      plan_version: terms.version,
      trial,
      comparison: comparison_revision(report),
      source: patch.source,
      actor: access.author(),
      mode: Automatic,
      head: head.commit,
      previewed,
    }
    let rows = self.inspect(
      caller,
      decision,
      t.selection.pins.map(p => p.participant.run),
      approval,
      comparison=report,
    )
    result = Some(PromotionPreview::{
      id: trial_digest(@execution.promotion_payload(decision, rows)),
      decision,
      runs: rows,
      comparison: Some(report),
      patch: Some(patch),
    })
  })
  guard result is Some(preview) else { raise MissingProof }
  preview
}

///|
pub async fn WorkflowPromotions::preview(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  trial : @app.RevisionId,
) -> PromotionPreview {
  self.review(project, caller, trial, None)
}

///|
pub async fn WorkflowPromotions::approve(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  preview : PromotionPreview,
) -> Unit {
  guard preview.decision.project == project &&
    preview.decision.mode == Automatic else {
    raise ChangedPreview
  }
  ignore(self.review(project, caller, preview.decision.trial, Some(preview)))
}

///|
pub async fn WorkflowPromotions::prepare(
  self : WorkflowPromotions,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @app.RevisionId,
) -> Unit {
  let access = self.access(project, caller, Automatic)
  let view = self.trials.execution.transact(project, _ => None).view
  guard view.batch(id) is Some(batch) &&
    batch.decision.mode == Automatic &&
    access.can_review(batch.decision) &&
    view.trial(batch.decision.trial) is Some(t) else {
    raise UnknownDecision
  }
  let source = batch.decision.source
  let mut result = None
  self.repository.with_head(project, None, head => {
    let patch = promotion_patch(
      project,
      head,
      source.workflow,
      t.selection.pins,
    )
    guard patch.source == source else { raise ChangedPreview }
    result = Some(patch)
  })
  guard result is Some(patch) &&
    self.repository.writable(project, source.location) else {
    raise ProtectedSource
  }
  guard self.access(project, caller, Automatic).can_review(batch.decision) else {
    raise Denied
  }
  self.repository.prepare(project, id, patch)
}
