///|
fn observation_id(key : @evidence.Key) -> String raise {
  improvement_id(ToJson::to_json(key)).text
}

///|
fn sample_text(sample : TrialSample) -> String {
  let rate = sample.per_hour
    .map(x => x.to_string() + " requests per active hour")
    .unwrap_or("no rate yet")
  sample.since.iso8601() +
  " to " +
  sample.until.iso8601() +
  " · \{sample.requests.length()} requests · \{sample.completed.length()} completed · \{sample.active_ms} ms active · " +
  rate
}

///|
fn WorkbenchCall::trial_impact(self : WorkbenchCall, p : TrialPreview) -> Unit {
  let terms = p.selection.terms
  let w = terms.window
  self.push(
    Impact,
    p.id.to_string(),
    "Trial · \{w.duration_ms} ms",
    w.start.iso8601() + " to " + w.end.iso8601(),
    run=terms.plan,
  )
  for pin in p.selection.pins {
    let a = pin.participant
    self.push(
      Impact,
      p.id.to_string(),
      a.run.to_string() + " · version \{a.version}",
      a.source +
      "\nBefore · " +
      pin.original.canonical.unwrap_or(pin.original.revision.text) +
      "\nTrial · " +
      pin.temporary.canonical.unwrap_or(pin.temporary.revision.text) +
      "\nBaseline · \{pin.requests.length()} requests · \{pin.completed.length()} completed · \{a.active_ms} ms active",
      run=a.run,
    )
  }
}

///|
fn WorkbenchCall::source_impact(
  self : WorkbenchCall,
  p : PromotionPreview,
) -> Unit {
  let source = p.decision.source
  let location = source.location
  let patch = p.patch
    .map(x => "\n− " + x.removed + "\n+ " + x.inserted)
    .unwrap_or("")
  self.push(
    Impact,
    p.id.to_string(),
    location.repository.text +
    " · " +
    location.branch.to_string() +
    " · " +
    location.path.text,
    "Base " +
    source.base.to_string() +
    "\n" +
    source.original.to_string() +
    " → " +
    source.replacement.to_string() +
    patch,
  )
  if p.comparison is Some(report) {
    for row in report.comparisons {
      self.push(
        Impact,
        p.id.to_string(),
        row.run.to_string() +
        " · comparison at " +
        p.decision.previewed.iso8601(),
        "Baseline · " +
        sample_text(row.baseline) +
        "\nObserved · " +
        row.observed.map(sample_text).unwrap_or("no observations"),
        run=row.run,
      )
    }
  }
  for row in p.runs {
    let result = match row.eligibility {
      Eligible => "eligible"
      Skip(reason) => transition_reason(reason)
    }
    self.push(
      Impact,
      p.id.to_string(),
      row.run.to_string() +
      " · " +
      (if row.selected { "selected" } else { "excluded" }) +
      " · " +
      result,
      row.stage.to_string() +
      " · version \{row.version} · " +
      row.revision.map(x => x.to_string()).unwrap_or("no rule"),
      run=row.run,
    )
  }
}

///|
fn WorkbenchCall::replacement_impact(
  self : WorkbenchCall,
  preview : TrialPreview,
  previous : TrialReport,
) -> Unit raise {
  let old = previous.trial
  guard old.stopped is None else { raise ChangedPreview }
  let key = preview.id.to_string()
  self.push(
    Impact,
    key,
    "Replaces trial " + old.id.to_string(),
    "Activation stops the entire prior trial. Its queued work will be suppressed. Running actions may finish and any effects need a separate decision.",
  )
  for index, row in previous.comparisons {
    let included = preview.selection.pins
      .iter()
      .any(pin => pin.participant.run == row.run)
    let disposition = if included {
      "included in replacement"
    } else {
      match row.participation {
        Some(Active) => "restore previous rule"
        None => "will not start"
        _ => "no longer participating"
      }
    }
    let pin = old.selection.pins[index]
    self.push(
      Impact,
      key,
      row.run.to_string() + " · " + disposition,
      "Prior trial · " +
      pin.temporary.canonical.unwrap_or(pin.temporary.revision.text) +
      "\nOriginal · " +
      pin.original.canonical.unwrap_or(pin.original.revision.text),
      run=row.run,
    )
  }
}

///|
fn transition_reason(reason : @execution.TransitionReason) -> String {
  match reason {
    Excluded => "excluded"
    Inactive => "inactive"
    Incompatible => "incompatible workflow"
    Stale => "stale revision · preview again"
    Unauthorized => "permission changed"
    Superseded => "source superseded"
    RolledBack => "rolled back"
    ConflictingTrial => "another trial is active"
    AlreadyCurrent => "already current"
  }
}

///|
fn WorkbenchCall::trial_rows(
  self : WorkbenchCall,
  report : TrialReport,
  journal : @execution.Ledger,
  can_cancel : Bool,
) -> Unit {
  let t = report.trial
  let terms = t.selection.terms
  let id = t.id.to_string()
  let status = match t.stopped {
    Some((Expired, _)) => "expired"
    Some((Cancelled(_), _)) => "cancelled"
    Some((Invalidated, _)) => "invalidated"
    Some((Replaced(_), _)) => "replaced"
    Some((Finished, _)) => "finished"
    None => if t.activated is Some(_) { "active" } else { "scheduled" }
  }
  self.push(
    Trial,
    id,
    "Trial · " + status,
    "Owner " +
    terms.owner.subject.text +
    " · ends " +
    terms.window.end.iso8601(),
    run=terms.plan,
    state=status,
    waiting=!can_cancel,
    next?=if t.stopped is None { Some("Compare or cancel") } else { None },
  )
  for index, row in report.comparisons {
    let pin = t.selection.pins[index]
    let phase = match row.participation {
      Some(Active) => "active"
      Some(Restored) => "restored"
      Some(Promoted) => "promoted"
      Some(Finished) => "finished"
      None => if t.stopped is None { "scheduled" } else { "never started" }
    }
    let rule = if row.participation is Some(Active | Promoted) {
      pin.temporary
    } else {
      pin.original
    }
    self.push(
      Participant,
      id,
      row.run.to_string() + " · " + phase,
      "Trial " +
      id +
      " · ends " +
      terms.window.end.iso8601() +
      "\nBaseline · " +
      sample_text(row.baseline) +
      "\nObserved · " +
      row.observed
      .map(sample_text)
      .unwrap_or(
        if t.stopped is None {
          "waiting for activation"
        } else {
          "no trial period"
        },
      ) +
      "\nRule · " +
      rule.canonical.unwrap_or(rule.revision.text),
      run=row.run,
    )
  }
  for result in report.results {
    let may_decide = if result.effect is Some(e) {
      try
        self.service.trials.remedy_owner(
          self.input.project,
          self.caller,
          journal,
          e,
        ) ==
        self.actor
      catch {
        _ => false
      }
    } else {
      false
    }
    let status = match result.status {
      Suppressed(_) | Closed(Obsolete) => "Suppressed"
      Started => "Running"
      Uncertain => "Outcome unknown"
      Reserved | Pending => "Queued"
      Closed(_) => "Completed"
    }
    let effect = result.effect
      .map(e => {
        "\nIssue " +
        e.repository.text +
        " · " +
        e.issue.text +
        result.remedy
        .map(r => " · " + ToJson::to_json(r.status).stringify())
        .unwrap_or(" · needs a separate decision")
      })
      .unwrap_or("")
    self.push(
      Effect,
      result.attempt.text,
      status + (if result.late { " · late" } else { "" }),
      "Trial " + id + " · " + result.status.review_value().stringify() + effect,
      run=result.participant,
      trial=t.id,
      waiting=!may_decide,
      next?=if result.effect is Some(_) &&
        result.remedy is None &&
        t.stopped is Some(_) {
        Some("Owner · review issue closure")
      } else {
        None
      },
      state?=result.effect.map(_ => {
        match result.remedy {
          None => "pending"
          Some(r) =>
            match r.status {
              Approved => "approved"
              Declined => "declined"
              Sending => "sending"
              Revoked => "revoked"
              Unknown => "unknown"
              Closed(_) => "closed"
            }
        }
      }),
    )
  }
}

///|
fn WorkbenchCall::promotion_rows(
  self : WorkbenchCall,
  batch : @execution.PromotionBatch,
  report : PromotionReport,
) -> Unit {
  let id = batch.id.to_string()
  let title = match report.decision.mode {
    Automatic => "Promotion"
    Selective(_) => "Selective adoption"
  }
  let state = match report.receipt {
    None => "Awaiting verified review and merge"
    Some(r) =>
      "Reviewed by " +
      r.reviewer.subject.text +
      " · merged " +
      r.merged.to_string()
  }
  self.push(
    Promotion,
    id,
    title + " · " + report.decision.source.location.path.text,
    state,
    run=report.decision.plan,
    state=match report.decision.mode {
      Selective(_) => "selective"
      Automatic => if report.receipt is None { "pending" } else { "merged" }
    },
    next?=if report.pending { Some("Check merge and resume") } else { None },
    waiting=report.receipt is None,
  )
  for result in report.outcomes {
    let label = match result.result {
      Applied => "Applied"
      Skipped(reason) => "Skipped · " + transition_reason(reason)
    }
    self.push(
      Outcome,
      id,
      result.run.to_string() + " · " + label,
      result.actor.subject.text +
      " · " +
      result.at.iso8601() +
      " · version \{result.version} · " +
      result.head.to_string(),
      run=result.run,
    )
  }
}

///|
async fn WorkbenchCall::project_rows(self : WorkbenchCall) -> Unit {
  let t = self.service.trials
  let p = self.input.project
  let svc = t.improvements
  let caller = self.caller
  let view = svc.review(p, caller)
  let book = svc.book(p, _ => None)
  let access = self.authorize()
  let owner = access.policy.owner == access.actor.actor()
  let feedback : FeedbackContext = { call: self, access, view, book, }
  for observation in view.observations {
    guard access.permits(Read, observation.record) else { continue }
    let r = observation.record
    let title = match r.fact {
      Reported(f) => f.text
      _ => ToJson::to_json(r.fact).stringify()
    }
    let refs = match r.fact {
      Reported(f) => f.supporting.iter().map(x => x.text).collect().join(", ")
      _ => r.evidence.text
    }
    let available = if view.unavailable.contains(r.key) {
      " · unavailable"
    } else {
      ""
    }
    feedback.observation_row(r, title, available)
    self.push(
      Evidence,
      observation_id(r.key),
      title,
      r.at.iso8601() +
      " · " +
      (match r.key.subject {
        General => "General"
        Project(ref_) => "Project " + ref_.text
        Component(ref_) => "Component " + ref_.text
        Capability(ref_) => "Capability " + ref_.text
        Journey(ref_) => "Journey " + ref_.text
        Workflow(ref_) => "Workflow " + ref_.text
        Practice(ref_) => "Practice " + ref_.text
        Intent(ref_) => "Intent " + ref_.text
        Run(run) => "Run " + run.to_string()
        Work(work) => "Work item " + work.to_string()
        Product(product) => "Product " + product.to_string()
        Step(s) =>
          s.run.to_string() +
          " / " +
          s.stage.to_string() +
          " / " +
          s.step.to_string()
      }) +
      " · " +
      (match r.key.source {
        Agent(person) => "Agent feedback from " + person.subject.text
        Person(person) => "Feedback from " + person.subject.text
        RunLog => "Run history"
        Delivery(ref_) => "Delivery · " + ref_.text
        Automation(ref_) => "Automation · " + ref_.text
        Ci(ref_) => "CI · " + ref_.text
      }) +
      (if refs.is_empty() { "" } else { " · " + refs }) +
      available,
      run?=if feedback_scope(r) == p {
        @improvements.run(r.key.subject)
      } else {
        None
      },
    )
  }
  for (pattern, author) in book.patterns {
    if author == self.actor && access.may_detect(pattern) {
      self.push(
        Receipt,
        pattern.revision.text,
        "Detection · " + pattern.claim.text,
        "\{pattern.minimum} failed attempts · " +
        pattern.start.iso8601() +
        " to " +
        pattern.end.iso8601(),
      )
    }
  }
  for l in book.claims {
    ignore(view.selection(access, l.citations)) catch {
      _ => continue
    }
    let status = match l.status {
      Deferred => "Deferred"
      Pending => "Pending"
      Accepted => "Accepted"
      Dismissed => "Dismissed"
      Replaced(_) => "Replaced"
    }
    let source = match l.origin {
      Person => "Manual"
      Assisted => "Agent"
      Pattern(_) => "Detection"
    }
    let refs = l.citations
      .map(k => observation_id(k))
      .iter()
      .collect()
      .join(", ")
    feedback.claim_row(l, status, source)
    self.push(
      Learning,
      l.id.text,
      status + " · " + l.claim.text,
      source +
      " · " +
      l.actor.subject.text +
      l.reviewer.map(r => " · reviewed by " + r.subject.text).unwrap_or("") +
      "\nEvidence · " +
      refs,
      state=status,
      next?=if l.status == Pending && feedback.mine(l.id) {
        Some("Human review")
      } else {
        None
      },
      waiting=!access.allows(Review, Project) ||
        (
          book.feedback.responsible.get(l.id) is Some(person) &&
          person != self.actor
        ),
    )
  }
  feedback.history_rows()
  let visible = Set([])
  let journal = t.execution.transact(p, _ => None).view
  for plan in book.plans {
    if !access.allows(Read, Plan(plan.start.subject())) {
      continue
    }
    ignore(
      book.accepted(view, access, ReadOnlyArray::from_array(plan.revisions)),
    ) catch {
      _ => continue
    }
    let (s, _) = t.runs.trigger_run(p, plan.run) catch { _ => continue }
    if s.workflow.to_string() != "improvement-v1" ||
      s.binding != plan.start.binding() {
      continue
    }
    visible.insert(plan.run)
    let context = match plan.start {
      Child(run, _) => "Child of " + run.to_string()
      Product(product) => "Product " + product.to_string()
      Work(work) => "Work item " + work.to_string()
    }
    let origin = match plan.origin {
      Manual => "Manual"
      Assisted => "Agent draft"
      Trigger(run) =>
        if access.allows(Read, Plan(Run(run))) {
          "Trigger on " + run.to_string()
        } else {
          "Trigger"
        }
    }
    let draft = s.stage.to_string() == "draft"
    self.push(
      Plan,
      plan.run.to_string(),
      plan.content.change.text,
      context +
      " · " +
      origin +
      " · " +
      s.stage.to_string() +
      " · version \{s.version}\nAccepted learnings · " +
      plan.revisions.map(r => r.text).join(", ") +
      "\nMeasure · " +
      plan.content.measure.text +
      "\nOwner · " +
      access.policy.owner.subject.text(),
      run=plan.run,
      parent?=match plan.start {
        Child(r, _) => Some(r)
        _ => None
      },
      state=if s.status == Active { s.stage.to_string() } else { "inactive" },
      version=s.version.to_string(),
      next?=if s.status != Active ||
        s.stage.to_string() == "promotion-decision" ||
        journal
        .trials()
        .iter()
        .any(trial => {
          trial.selection.terms.plan == plan.run && trial.stopped is None
        }) {
        None
      } else if draft {
        Some("Submit the draft for trial review")
      } else {
        Some("Owner · review trial impact")
      },
      waiting=if draft {
        !(access.allows(Draft, Project) &&
        access.allows(Draft, Plan(plan.start.subject())))
      } else {
        !owner ||
        !access.allows(Trial, Project) ||
        !access.allows(Trial, Plan(Run(plan.run)))
      },
    )
  }
  for trial in journal.trials() {
    let plan = trial.selection.terms.plan
    let can_cancel = try {
      t
      .owner(p, caller, Trial)
      .trial_scope(
        plan,
        trial.selection.pins.map(pin => pin.participant.run),
        Trial,
      )
      true
    } catch {
      _ => false
    }
    if visible.contains(plan) {
      let report = Some(t.report(p, caller, trial.id)) catch {
        ImprovementError::Denied => None
        err => raise err
      }
      if report is Some(details) {
        self.trial_rows(details, journal, can_cancel)
        continue
      }
    }
    // An authorized owner can still stop a trial after a citation becomes
    // restricted. Do not disclose the original report or its participants.
    if trial.stopped is None && can_cancel {
      let status = if trial.activated is None { "scheduled" } else { "active" }
      self.push(
        Trial,
        trial.id.to_string(),
        "Trial · " + status,
        "Details restricted · ends " +
        trial.selection.terms.window.end.iso8601(),
        state=status,
        next="Cancel trial",
      )
    }
  }
  for batch in journal.promotion_batches() {
    if batch.decision.actor != self.actor ||
      !visible.contains(batch.decision.plan) {
      continue
    }
    let report = self.promotions().report(p, caller, batch.id) catch {
        ImprovementError::Denied | PromotionError::MissingProof => continue
        err => raise err
      }
    self.promotion_rows(batch, report)
  }
}
