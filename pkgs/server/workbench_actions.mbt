///|
fn WorkbenchCall::pattern(self : WorkbenchCall) -> @improvements.Pattern raise {
  let pattern : @improvements.Pattern = {
    revision: self.receipt_key(self.input.request),
    subject: self.target(),
    start: self.time("start"),
    end: self.time("end"),
    minimum: @string.parse_int(self.field("minimum")),
    claim: self.reference("claim"),
  }
  ignore(pattern.matches([]))
  pattern
}

///|
fn ImprovementAccess::may_detect(
  self : ImprovementAccess,
  pattern : @improvements.Pattern,
) -> Bool {
  self.actor.actor() == self.policy.owner &&
  self.allows(Propose, Project) &&
  self.allows(Read, Project) &&
  self.allows(Propose, Plan(pattern.subject)) &&
  self.allows(Read, Plan(pattern.subject))
}

///|
async fn ImprovementService::detect_saved(
  self : ImprovementService,
  project : @app.ProjectId,
) -> Unit {
  let book = self.book(project, _ => None)
  for (pattern, owner) in book.patterns {
    guard (self.authority)(project) is Some(policy) else { return }
    let access = self.access(project, caller=policy.owner_access)
    if access.author() == owner && access.may_detect(pattern) {
      ignore(self.detect(project, pattern))
    }
  }
}

///|
async fn WorkbenchCall::learning(self : WorkbenchCall) -> Unit {
  let svc = self.service.trials.improvements
  let project = self.input.project
  let caller = self.caller
  let verb = self.input.operation
  let request = @evidence.Reference(self.input.request)
  match verb {
    Feedback =>
      svc.feedback(
        project,
        caller,
        self.target(),
        request,
        capture_feedback(self.input),
      )
    Detect => {
      let pattern = self.pattern()
      ignore(
        svc.book(project, _ => {
          guard self.authorize().may_detect(pattern) else { raise Denied }
          Some(Detection(pattern, self.actor))
        }),
      )
      svc.detect_saved(project)
    }
    Suggest | Assist => {
      let view = svc.review(project, caller)
      let by_id = Map([])
      for o in view.observations {
        by_id[observation_id(o.record.key)] = o.record.key
      }
      let keys = self
        .values("evidence")
        .map(id => {
          guard by_id.get(id) is Some(k) else { raise Denied }
          k
        })
      if verb == Assist {
        guard self.service.ports.suggest is Some(agent) else {
          raise ProviderUnavailable
        }
        ignore(svc.suggest(project, caller, request, keys, agent~))
      } else {
        ignore(
          svc.suggest(
            project,
            caller,
            request,
            keys,
            claim=self.reference("claim"),
          ),
        )
      }
    }
    Accept | Dismiss | Defer | Combine | Refine => {
      let review : @improvements.Review = match verb {
        Accept => Accept
        Defer => Defer
        Dismiss => Dismiss
        Combine => Merge(self.reference("peer"), self.reference("claim"))
        Refine => Refine(self.reference("claim"))
        _ => raise Denied
      }
      ignore(
        svc.decide_learning(project, caller, self.reference("learning"), review),
      )
    }
    _ => raise Denied
  }
}

///|
async fn WorkbenchCall::draft(self : WorkbenchCall) -> Unit {
  let trials = self.service.trials
  let project = self.input.project
  let caller = self.caller
  let runs = trials.runs
  let svc = trials.improvements
  if self.input.operation == Submit {
    let run = @app.LiveRunId(self.field("plan"))
    let plan = svc.plan(runs, project, caller, run)
    let (summary, _) = runs.trigger_run(project, run)
    let access = self.authorize()
    guard summary.stage.to_string() == "draft" &&
      summary.status == Active &&
      access.allows(Draft, Project) &&
      access.allows(Draft, Plan(plan.start.subject())) else {
      raise Denied
    }
    ignore(
      runs.advance_checked(
        {
          project,
          run_id: run,
          expected_version: Some(@string.parse_int64(self.field("version"))),
          action: AdvanceStage(
            stage=@app.WireStageId("trial-decision"),
            step=None,
            gate_satisfied=None,
          ),
        },
        self.folder,
        () => {
          let fresh = self.authorize() catch { _ => return false }
          fresh.allows(Draft, Project) &&
          fresh.allows(Draft, Plan(plan.start.subject())) &&
          fresh.allows(Read, Plan(plan.start.subject()))
        },
      ),
    )
    return
  }
  let start : PlanStart = match self.target() {
    Work(w) => Work(w)
    Product(p) => Product(p)
    Run(run) => {
      guard self.authorize().allows(Read, Plan(Run(run))) else { raise Denied }
      let (summary, _) = runs.trigger_run(project, run)
      Child(run, summary.version)
    }
    _ => raise Denied
  }
  let ids = self.values("learnings").map(id => @evidence.Reference(id))
  let request = @evidence.Reference(self.input.request)
  if self.input.operation == AssistDraft {
    guard self.service.ports.draft is Some(agent) else {
      raise ProviderUnavailable
    }
    ignore(
      svc.draft(runs, project, self.folder, caller, request, start, ids, agent~),
    )
  } else {
    let content : DraftContent = {
      change: self.reference("change"),
      measure: self.reference("measure"),
    }
    ignore(
      svc.draft(
        runs,
        project,
        self.folder,
        caller,
        request,
        start,
        ids,
        content~,
      ),
    )
  }
}

///|
fn WorkbenchCall::selection(
  self : WorkbenchCall,
) -> ReadOnlyArray[@app.LiveRunId] raise {
  self.values("runs").map(s => @app.LiveRunId(s))
}

///|
async fn WorkbenchCall::perform(self : WorkbenchCall) -> Unit {
  let i = self.input
  let p = i.project
  let caller = self.caller
  let trials = self.service.trials
  match i.operation {
    AssignFeedback
    | GroupFeedback
    | LinkIntent
    | PreviewHandoff
    | AuthorizeHandoff
    | RecordDelivery
    | CheckOutcome => self.feedback_operation()
    Overview => ()
    History => ()
    Feedback
    | Detect
    | Suggest
    | Assist
    | Defer
    | Accept
    | Dismiss
    | Combine
    | Refine => self.learning()
    Draft | AssistDraft | Submit => self.draft()
    PreviewTrial => {
      let start = self.time("start")
      let end = self.time("end")
      let request : TrialRequest = {
        plan: @app.LiveRunId(self.field("plan")),
        runs: self.selection(),
        change: @workflows.Trigger::parse(self.field("rule")),
        window: @execution.TrialWindow(
          start~,
          end~,
          duration_ms=end.to_int64() - start.to_int64(),
        ),
        replaces: i.get("replaces").map(s => @app.RevisionId(s)),
      }
      let preview = trials.preview(p, caller, request)
      self.trial_impact(preview)
      if request.replaces is Some(old) {
        self.replacement_impact(preview, trials.report(p, caller, old))
      }
      self.remember(preview.id, Trial(request, preview))
    }
    ApproveTrial => {
      guard self.reviewed() is Trial(request, preview) else {
        raise ChangedPreview
      }
      trials.approve(p, caller, request, preview)
    }
    CancelTrial => trials.cancel(p, caller, self.revision("trial"))
    ApproveClosure | DeclineClosure | CloseIssue => {
      let report = trials.report(p, caller, self.revision("trial"))
      let id = @execution.Reference(self.field("attempt"))
      guard report.results.iter().find_first(r => r.attempt == id) is Some(row) &&
        row.effect is Some(e) else {
        raise Denied
      }
      if i.operation == CloseIssue {
        let access = trials.owner(p, caller, Compensate)
        guard access.allows(Compensate, CloseIssue(e)) else { raise Denied }
        guard self.service.ports.issues is Some(issues) else {
          raise ProviderUnavailable
        }
        ignore(trials.dispatch_closure(p, id, issues))
      } else {
        trials.decide_closure(
          p,
          caller,
          e,
          approve=i.operation == ApproveClosure,
        )
      }
    }
    PreviewPromotion | PreviewAdoption => {
      let svc = self.promotions()
      let preview = if i.operation == PreviewPromotion {
        svc.preview(p, caller, self.revision("trial"))
      } else {
        svc.preview_adoption(
          p,
          caller,
          self.revision("promotion"),
          self.selection(),
        )
      }
      self.remember(preview.id, Promotion(preview))
      self.source_impact(preview)
    }
    ApprovePromotion | Adopt => {
      guard self.reviewed() is Promotion(preview) else { raise ChangedPreview }
      let svc = self.promotions()
      if i.operation == ApprovePromotion {
        svc.approve(p, caller, preview)
      } else {
        svc.select(p, caller, preview)
        ignore(svc.reconcile(p, caller, preview.id))
      }
    }
    Prepare => self.promotions().prepare(p, caller, self.revision("promotion"))
    Reconcile =>
      ignore(self.promotions().reconcile(p, caller, self.revision("decision")))
  }
}
