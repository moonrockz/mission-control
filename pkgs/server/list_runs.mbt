// The shell of `list_runs` (design RUN-2, RUN-3): it runs the pure plans of
// `@core` against a `Machine`, at most `max_tools_at_a_time` tools at a time,
// and keeps the pull requests of each project for `pull_request_cache_millis`.

///|
/// The most tools that one `list_runs` request runs at the same time.
pub let max_tools_at_a_time : Int32 = 8

///|
/// How long the server keeps the pull requests of a project, also a failure:
/// 60 seconds, in milliseconds.
pub let pull_request_cache_millis : Int64 = 60_000L

///|
/// A limit of the inquiries that run at the same time. Each inquiry runs one
/// tool at a time, so the limit is also a limit of the tools.
priv struct Gate {
  slots : @semaphore.Semaphore
}

///|
fn Gate::Gate(size : Int32) -> Gate {
  { slots: @semaphore.Semaphore(size), }
}

///|
/// Answers an inquiry when the gate has a free slot.
async fn[T] Gate::answer(
  self : Gate,
  inquiry : @core.Inquiry[T],
  machine : &Machine,
) -> T noraise {
  self.slots.acquire()
  defer self.slots.release()
  answer(inquiry, machine)
}

///|
/// Answers independent inquiries at the same time, at most as many as the gate
/// has slots, and gives the answers in the order of the inquiries. The first
/// failure is the result.
async fn[T] Gate::answer_all(
  self : Gate,
  inquiries : Array[@core.Inquiry[Result[T, @core.RunsUnavailable]]],
  machine : &Machine,
) -> Result[Array[T], @core.RunsUnavailable] {
  let answers = @async.with_task_group(group => {
    let tasks = inquiries.map(inquiry => {
      group.spawn(() => self.answer(inquiry, machine))
    })
    let results = []
    for task in tasks {
      results.push(task.wait())
    }
    results
  })
  let values = []
  for result in answers {
    match result {
      Ok(value) => values.push(value)
      Err(failure) => return Err(failure)
    }
  }
  Ok(values)
}

///|
/// Derives the runs of the repository in `folder` at the time `now`, with at
/// most `limit` tools at a time. `pull_requests` gives the pull requests of
/// the project. It runs at the same time as the reads of the base and the
/// candidates and holds one slot of the limit; the reads of the branches wait
/// for it, because a parked branch gets fewer reads. A failure of Git makes the reply unavailable, with no
/// partial list of runs.
pub async fn derive_runs(
  machine : &Machine,
  folder : @core.FolderPath,
  pull_requests~ : async () -> @core.GitHubReport noraise,
  now~ : @app.UnixMillis,
  limit~ : Int32 = max_tools_at_a_time,
  tips? : ReadOnlyArray[(@app.LineName, @app.RevisionId)],
) -> @app.ProjectRuns noraise {
  let gate = Gate(limit)
  @async.with_task_group(group => {
    let report = group.spawn(no_wait=true, () => {
      gate.slots.acquire()
      defer gate.slots.release()
      pull_requests()
    })
    let base_ref = match gate.answer(@core.base_ref_plan(folder), machine) {
      Ok(base_ref) => base_ref
      Err(failure) => return Unavailable(failure.reason())
    }
    let base_task = group.spawn(no_wait=true, () => {
      gate.answer(@core.base_time_plan(folder, base_ref), machine)
    })
    let plans = match tips {
      Some(selected) =>
        @core.tracked_candidate_plan(folder, base_ref.tip, selected)
      None => @core.candidate_plan(folder, base_ref.tip)
    }
    let candidates = match gate.answer_all(plans, machine) {
      Ok(facts) => @core.RunCandidates::of(facts[:])
      Err(failure) => return Unavailable(failure.reason())
    }
    let base = match base_task.wait() {
      Ok(base) => base
      Err(failure) => return Unavailable(failure.reason())
    }
    // The parked branches need the pull requests before the reads of phase 2
    // (design RUN-6). The cache gives them at once when it is warm.
    let pull_requests = match tips {
      None => report.wait()
      Some(selected) => report.wait().tracked(selected.map(t => t.0))
    }
    let candidates = candidates.park(pull_requests, now~)
    let batch = match
      gate.answer(
        @core.branch_batch_plan(folder, base.tip, candidates),
        machine,
      ) {
      Ok(batch) => batch
      Err(failure) => return Unavailable(failure.reason())
    }
    let final_plans = @core.final_facts_plan(folder, base.tip, batch)
    match gate.answer_all(final_plans, machine) {
      Ok(final_facts) => {
        let facts = @core.assemble_run_facts(base.tip, batch, final_facts[:])
        @core.fold_runs(base, candidates, facts[:], pull_requests, now~)
      }
      Err(failure) => Unavailable(failure.reason())
    }
  }) catch {
    error => Unavailable("The runs could not be read: \{reason_of(error)}")
  }
}

///|
/// The pull requests of each project, kept for `pull_request_cache_millis`
/// after each read, also when the read failed.
priv struct PullRequestCache {
  reports : Map[@app.ProjectId, (@app.UnixMillis, @core.GitHubReport)]
}

///|
fn PullRequestCache::PullRequestCache() -> PullRequestCache {
  { reports: Map([]), }
}

///|
/// The report of `project` that is younger than the time of the cache at the
/// time `now`, or `None`.
fn PullRequestCache::fresh(
  self : PullRequestCache,
  project : @app.ProjectId,
  now : @app.UnixMillis,
) -> @core.GitHubReport? {
  guard self.reports.get(project) is Some((read_at, report)) else {
    return None
  }
  let age = now.to_int64() - read_at.to_int64()
  if age >= 0L && age < pull_request_cache_millis {
    Some(report)
  } else {
    None
  }
}

///|
fn PullRequestCache::keep(
  self : PullRequestCache,
  project : @app.ProjectId,
  now : @app.UnixMillis,
  report : @core.GitHubReport,
) -> Unit {
  self.reports[project] = (now, report)
}
