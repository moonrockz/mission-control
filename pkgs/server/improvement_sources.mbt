///|
/// Catch up a committed stream, including a run which has already ended.
/// A gap cannot advance the source position, even for a partial page.
pub async fn ImprovementService::catch_up(
  self : ImprovementService,
  store : &LiveRunStore,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> Unit {
  let access = self.access(project)
  guard access.allows(Collect, Project) &&
    access.allows(Collect, Source(RunLog, Run(run))) else {
    raise Denied
  }
  guard store.stream_version(project, run) is Some(last) else {
    raise @evidence.MissingRange(1L, 1L)
  }
  let mut next = 1L
  self.transact(project, prior => {
    for o in prior {
      let k = o.record.key
      if k.source is RunLog && @improvements.run(k.subject) == Some(run) {
        guard k.occurrence.text == next.to_string() else {
          raise CorruptEvidence
        }
        next += 1L
      }
    }
    []
  })
  if next - 1L > last {
    raise @evidence.MissingRange(last + 1L, next - 1L)
  }
  if next > last {
    return
  }
  let events = store.read_stream_from(project, run, next)
  let batch = []
  for event in events {
    guard event.sequence == next else {
      raise @evidence.MissingRange(next, last)
    }
    batch.push(@improvements.committed(project, run, event))
    next += 1L
  }
  guard next > last else { raise @evidence.MissingRange(next, last) }
  self.transact(project, _ => {
    let current = self.access(project)
    guard current.allows(Collect, Source(RunLog, Run(run))) else {
      raise Denied
    }
    for o in batch {
      guard current.permits(Collect, o.record) else { raise Denied }
    }
    ReadOnlyArray::from_array(batch)
  })
}

///|
/// A head summary cannot prove how many individual check attempts ran.
pub async fn ImprovementService::sample(
  self : ImprovementService,
  observation : @trigger_sources.Observation,
) -> Unit {
  let project = observation.project
  let (source, fact, evidence) : (
    @evidence.Source,
    @evidence.Fact,
    @evidence.Reference,
  ) = match observation.event {
    HealthChanged(_, health) =>
      (
        Delivery(@evidence.Reference("health")),
        Health(health),
        @evidence.Reference(observation.occurrence),
      )
    BudgetExceeded(budget) =>
      (
        Delivery(@evidence.Reference("budget")),
        Budget(
          match budget {
            Commits => Commits
            RequirementLines => RequirementLines
          },
        ),
        @evidence.Reference(observation.occurrence),
      )
    ChecksChanged(_, checks, head) => {
      let status : @evidence.CheckState = match checks {
        Pending => Pending
        Passed => Passed
        Failed => Failed
        Cancelled => Cancelled
        Skipped => Skipped
      }
      (
        Ci(@evidence.Reference("pull-request")),
        ChecksChanged(status),
        @evidence.Reference(head.to_string()),
      )
    }
    _ => return
  }
  self.collect(project, [
    {
      key: {
        project,
        source,
        subject: Run(observation.run),
        occurrence: @evidence.Reference(observation.occurrence),
      },
      at: @app.UnixMillis(observation.at_ms),
      fact,
      evidence,
      trial: None,
    },
  ])
}

///|
/// Project closed attempts only. A provider reference is opaque. Correlate
/// with CI only when the host can establish the full external identity.
fn improvement_result(
  project : @app.ProjectId,
  attempt : @execution.Attempt,
  at : @app.UnixMillis,
  identify : (@app.ProjectId, @execution.Reference) -> @evidence.Attempt?,
  tag : @execution.TrialTag?,
) -> @evidence.Record? raise {
  guard attempt.status is Closed(result) else { return None }
  let request = attempt.request
  let occurrence = @evidence.Reference(request.id.text)
  let (fact, link) : (@evidence.Fact, @evidence.Reference) = match result {
    Check(passed, ref_) =>
      (
        Check({ passed, attempt: identify(project, ref_), }),
        @evidence.Reference(ref_.text),
      )
    Role(session, verdict) => {
      let value : @evidence.ReviewVerdict = match verdict {
        Continue(_) => Continue
        CutScope(_) => CutScope
        AskOwner(_, _) => AskOwner
      }
      (Verdict(value), @evidence.Reference(session.text))
    }
    _ => {
      let status : @evidence.ActionResult = match result {
        Agent(_) => Agent
        Item(_) => Item
        Draft(_) => Draft
        Issue(_, _) => Issue
        Failed(_) => Failed
        Unavailable => Unavailable
        Forbidden => Forbidden
        Obsolete => Obsolete
        InvalidResponse => InvalidResponse
        Check(_, _) | Role(_, _) => return None
      }
      (Outcome(status), occurrence)
    }
  }
  Some({
    key: {
      project,
      source: Automation(@evidence.Reference(request.rule.id.text)),
      subject: Run(request.run),
      occurrence,
    },
    at,
    evidence: link,
    fact,
    trial: match tag {
      None => None
      Some(tag) =>
        Some({
          trial: @evidence.Reference(tag.trial.to_string()),
          participant: tag.participant,
          phase: @evidence.Reference("trial"),
          action: occurrence,
        })
    },
  })
}

///|
/// Scan committed sources independently of trigger subscriptions. The
/// journal is the acknowledgement, so a missed wake or restart is harmless.
async fn TriggerRuntime::collect_improvements(
  self : TriggerRuntime,
  project : @app.ProjectId,
) -> Unit {
  let service = self.improvements
  guard service.access(project).allows(Collect, Project) else { return }
  let store = self.app.live_runs.store.val
  let mut interrupted : Error? = None
  for run in store.list_project_runs(project) {
    let version = store.stream_version(project, run)
    if version is Some(current) &&
      self.collected.get((project, run)) == Some(current) {
      continue
    }
    service.catch_up(store, project, run) catch {
      ImprovementError::Denied => continue
      err => {
        interrupted = Some(err)
        continue
      }
    }
    if version is Some(current) {
      self.collected[(project, run)] = current
    }
  }
  service.collect_attempts(
    project,
    self.service,
    identify=self.access.host.check_attempt,
  )
  if interrupted is Some(err) {
    raise err
  }
}

///|
/// Catch up from the trusted execution journal, retaining causal attribution.
pub async fn ImprovementService::collect_attempts(
  service : ImprovementService,
  project : @app.ProjectId,
  execution : TriggerExecution,
  identify~ : (@app.ProjectId, @execution.Reference) -> @evidence.Attempt? = (
    _,
    _,
  ) => None,
) -> Unit {
  guard service.access(project).allows(Collect, Project) else { raise Denied }
  let history = execution.transact(project, _ => None)
  let attempts = history.view.history()
  if !attempts.is_empty() {
    service.transact(project, prior => {
      let seen = Set([])
      for o in prior {
        seen.insert(o.record.key)
      }
      let access = service.access(project)
      let fresh = []
      for attempt in attempts {
        guard attempt.status is Closed(_) else { continue }
        let req = attempt.request
        let key : @evidence.Key = {
          project,
          source: Automation(@evidence.Reference(req.rule.id.text)),
          subject: Run(req.run),
          occurrence: @evidence.Reference(req.id.text),
        }
        // A receipt lookup is a fact at first collection. Never enrich or
        // invalidate a saved observation from a later provider response.
        guard !seen.contains(key) &&
          access.allows(Collect, Project) &&
          access.allows(Collect, Source(key.source, key.subject)) else {
          continue
        }
        let at = history.result_times.get(req.id).unwrap_or(attempt.admitted)
        if improvement_result(
            project,
            attempt,
            at,
            identify,
            history.view.trial_for(req.id),
          )
          is Some(r) {
          if access.permits(Collect, r) {
            fresh.push(@improvements.Observation::from_journal(r))
          }
        }
      }
      ReadOnlyArray::from_array(fresh)
    })
  }
}

///|
async fn TriggerRuntime::observe_improvements(self : TriggerRuntime) -> Unit {
  let failed = Set([])
  let sampler = self.improvement_observer()
  while !@async.is_being_cancelled() {
    for entry in self.app.projects.entries() {
      self.collect_improvements(entry.id) catch {
        ImprovementError::Denied => continue
        _ => {
          if !failed.contains(entry.id) {
            failed.insert(entry.id)
            self.app.record_diagnostic(
              source=ServerLifecycle,
              severity=Warn,
              name="improvement_capture_interrupted",
              summary="A source range or evidence journal is unavailable. Collection will retry.",
              ok=false,
            )
          }
          continue
        }
      }
      for pattern in (self.access.host.patterns)(entry.id, (self.app.now)()) {
        ignore(self.improvements.detect(entry.id, pattern)) catch {
          ImprovementError::Denied => continue
          _ =>
            self.app.record_diagnostic(
              source=ServerLifecycle,
              severity=Warn,
              name="improvement_pattern_interrupted",
              summary="Learning detection will retry.",
              ok=false,
            )
        }
      }
      self.improvements.detect_saved(entry.id) catch {
        _ => continue
      }
      failed.remove(entry.id)
    }
    sampler.poll((self.app.now)()) catch {
      _ =>
        self.app.record_diagnostic(
          source=ServerLifecycle,
          severity=Warn,
          name="improvement_sampling_interrupted",
          summary="Delivery evidence sampling will retry.",
          ok=false,
        )
    }
    @async.sleep(2000)
  }
}
