// Pure non-destructive enrichment of read-only Git+OpenSpec+PR `RunsReport`
// with durable live workflow run overlays (design LRUN-4).

///|
fn status_overlay_rank(status : @app.LiveRunStatus) -> Int32 {
  match status {
    Blocked => 0
    Active => 1
    Completed => 2
    Cancelled => 3
  }
}

///|
/// Deterministic tie-breaker when multiple live runs match one derived run:
/// prefers `Blocked`, then `Active`, then `Completed` (never `Cancelled`),
/// then newest `updated_at` first, then `LiveRunId` code-point order.
fn compare_live_overlay_candidate(
  a : @app.LiveRunSummary,
  b : @app.LiveRunSummary,
) -> Int32 {
  let by_status = Compare::compare(
    status_overlay_rank(a.status),
    status_overlay_rank(b.status),
  )
  if by_status != 0 {
    return by_status
  }
  let by_updated = Compare::compare(b.updated_at, a.updated_at)
  if by_updated != 0 {
    return by_updated
  }
  Compare::compare(a.run_id, b.run_id)
}

///|
/// Converts a `LiveRunSummary` into the compact `LiveRunOverlay` attached to
/// a matched derived `Run`.
pub fn live_run_overlay_of(
  summary : @app.LiveRunSummary,
) -> @app.LiveRunOverlay {
  {
    run_id: summary.run_id,
    parent_run_id: summary.binding.parent_run_id(),
    level: summary.binding.level(),
    workflow: summary.workflow,
    stage: summary.stage,
    step: summary.step,
    status: summary.status,
    open_blocked_count: summary.open_blocked_count,
    audit_count: summary.audit_count,
    last_model_audit: summary.last_model_audit,
  }
}

///|
/// Picks the best matching non-cancelled live run for a derived `Run`:
/// matches by `branch` (`LineName`) first; otherwise by `change` (`ChangeName`).
fn pick_matching_live_run(
  run : @app.Run,
  candidates : ReadOnlyArray[@app.LiveRunSummary],
) -> @app.LiveRunSummary? {
  // 1. Prefer exact branch match.
  if run.branch is Some(branch) {
    let branch_matches : Array[@app.LiveRunSummary] = []
    for item in candidates {
      if !(item.status is Cancelled) && item.binding.branch() == Some(branch) {
        branch_matches.push(item)
      }
    }
    if !branch_matches.is_empty() {
      branch_matches.sort_by(compare_live_overlay_candidate)
      return Some(branch_matches[0])
    }
  }
  // 2. Fall back to change name match.
  if !run.changes.is_empty() {
    let change_matches : Array[@app.LiveRunSummary] = []
    for item in candidates {
      if !(item.status is Cancelled) &&
        item.binding.change() is Some(live_change) {
        if run.changes.iter().any(ct => ct.change == live_change) {
          change_matches.push(item)
        }
      }
    }
    if !change_matches.is_empty() {
      change_matches.sort_by(compare_live_overlay_candidate)
      return Some(change_matches[0])
    }
  }
  None
}

///|
/// Enriches `report` with matching live workflow run overlays and attaches
/// `live_runs` without altering Git metrics, health, parked runs, or run order.
pub fn overlay_live_runs(
  report : @app.RunsReport,
  live_runs : @app.LiveRunsState,
) -> @app.RunsReport {
  let enriched_runs : ReadOnlyArray[@app.Run] = match live_runs {
    Unavailable(_) => report.runs
    Known(items) =>
      if items.is_empty() {
        report.runs
      } else {
        let out : Array[@app.Run] = []
        for run in report.runs {
          let overlay = pick_matching_live_run(run, items).map(
            live_run_overlay_of,
          )
          out.push(run.with_live(overlay))
        }
        ReadOnlyArray::from_array(out)
      }
  }
  @app.RunsReport::RunsReport(
    base=report.base,
    base_updated_at=report.base_updated_at,
    base_time_source=report.base_time_source,
    pull_requests=report.pull_requests,
    open_pull_requests=report.open_pull_requests,
    runs=enriched_runs,
    parked=report.parked,
    recent_merges=report.recent_merges,
    live_runs~,
  ) catch {
    _ => abort("overlay_live_runs preserves RunsReport invariants")
  }
}
