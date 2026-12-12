///|
/// Read the exact bound local branch. Never infer a live run from a Git row.
async fn trigger_head(
  machine : &Machine,
  folder : @core.FolderPath,
  line : @app.LineName,
) -> @app.RevisionId? noraise {
  let call = @core.ToolCall(program=@core.ToolName::git(), cwd=folder, args=[
    "rev-parse",
    "--verify",
    "--end-of-options",
    "refs/heads/\{line}",
  ])
  guard machine.run(call) is Exited(code=0, stdout~, ..) else { return None }
  try @app.RevisionId(stdout.trim().to_owned()) catch {
    _ => None
  } noraise {
    head => Some(head)
  }
}

///|
/// GitHub supplies both check runs and legacy status contexts. Reject an
/// unknown state instead of silently treating it as a successful result.
fn trigger_checks(raw : String) -> (@app.RevisionId, @trigger_sources.Checks)? {
  let json = @json.parse(raw) catch { _ => return None }
  guard json
    is { "headRefOid": String(oid), "statusCheckRollup": Array(checks), .. } &&
    !checks.is_empty() else {
    return None
  }
  let head = @app.RevisionId(oid) catch { _ => return None }
  let mut pending = false
  let mut failed = false
  let mut cancelled = false
  let mut passed = false
  for item in checks {
    let value = match item {
      { "state": String(state), .. } => state
      { "status": "COMPLETED", "conclusion": String(result), .. } => result
      { "status": String(status), .. } => status
      _ => return None
    }
    match value {
      "FAILURE"
      | "TIMED_OUT"
      | "ERROR"
      | "ACTION_REQUIRED"
      | "STALE"
      | "STARTUP_FAILURE" => failed = true
      "PENDING"
      | "EXPECTED"
      | "IN_PROGRESS"
      | "WAITING"
      | "QUEUED"
      | "REQUESTED" => pending = true
      "CANCELLED" => cancelled = true
      "SUCCESS" => passed = true
      "SKIPPED" | "NEUTRAL" => ()
      _ => return None
    }
  }
  let result : @trigger_sources.Checks = if failed {
    Failed
  } else if cancelled {
    Cancelled
  } else if pending {
    Pending
  } else if passed {
    Passed
  } else {
    Skipped
  }
  Some((head, result))
}

///|
// Cache by repository and head within one pass. A second read of the
// branch after a provider reply prevents a stale result from advancing it.
priv struct TriggerPolls {
  machine : &Machine
  github : &@core.GitHubSource
  reports : Map[(String, @app.RevisionId), @app.ProjectRuns]
  results : Map[
    (String, @app.LineName, @app.RevisionId),
    (@app.RevisionId, @trigger_sources.Checks)?,
  ]
}

///|
async fn TriggerPolls::sample(
  self : TriggerPolls,
  binding : TriggerBinding,
  line : @app.LineName,
  now : @app.UnixMillis,
) -> @trigger_sources.Sample {
  let folder = binding.worktree
  let repo = folder.canonical_key()
  guard trigger_head(self.machine, folder, line) is Some(head) else {
    return Unavailable
  }
  if binding.subscription.source is PullRequest(_) {
    let key = (repo, line, head)
    let response = match self.results.get(key) {
      Some(result) => result
      None => {
        let call = @core.ToolCall(program=@core.ToolName::gh(), cwd=folder, args=[
          "pr",
          "view",
          "--json",
          "headRefOid,statusCheckRollup",
          "--",
          line.to_string(),
        ])
        let result = match self.machine.run(call) {
          Exited(code=0, stdout~, ..) => trigger_checks(stdout)
          _ => None
        }
        self.results[key] = result
        result
      }
    }
    guard response is Some((revision, result)) &&
      revision == head &&
      trigger_head(self.machine, folder, line) is Some(current) else {
      return Unavailable
    }
    return Results(revision, result, current)
  }
  let report = match self.reports.get((repo, head)) {
    Some(report) => report
    None => {
      let report = derive_runs(self.machine, folder, now~, limit=3, pull_requests=() => {
        answer(@core.pull_request_report(self.github, folder), self.machine)
      })
      self.reports[(repo, head)] = report
      report
    }
  }
  guard report is Available(runs) &&
    trigger_head(self.machine, folder, line) == Some(head) else {
    return Unavailable
  }
  for run in runs.runs {
    if run.branch == Some(line) && run.size is Some(size) {
      return Metrics(
        @trigger_sources.Branch(
          run.health,
          size,
          pull_requests_known=runs.pull_requests is Known(_),
        ),
      )
    }
  }
  Unavailable
}
