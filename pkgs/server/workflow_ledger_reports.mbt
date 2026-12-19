// Server-side `App` RPC handlers for `add-workflow-ledger` Group 4:
// local handoff, progress, outcome, and historical reports plus explicit
// verified SQLite report index rebuilds (`IDX-1`).
//
// All four report queries are strictly read-only with respect to Git
// references, pending publication queues, the factory ledger, live runs, and
// external issue trackers. Only the application-owned outside-Git SQLite
// report cache (`reports_index.sqlite`) is refreshed on native hosts.

///|
fn report_index_error_to_wire_code(
  err : WorkflowLedgerReportIndexError,
) -> @app.WireLedgerRefusalCode {
  match err {
    ReportIndexAdapterUnavailable(..) => AdapterUnavailable
    ReportIndexInsideGitRepository(..)
    | ReportIndexPathEscapesRoot(..)
    | ReportIndexCorrupt(..)
    | ReportIndexVerificationFailed(..)
    | ReportIndexInterrupted(..)
    | ReportIndexIoError(..) => StorageFailure
  }
}

///|
priv struct ReadOnlyPublishedJournalInput {
  journal_configured : Bool
  branch : @workflow_ledger.JournalBranchName?
  published_commit_id : @app.WireGitCommitId?
  published_history : @journal.History?
  pending_batches : ReadOnlyArray[@journal.Batch]
  pending_conflicts : ReadOnlyArray[@journal.Conflict]
  missing_reason : String?
}

///|
/// Reads the published Git journal and offline pending-proposal conflicts in
/// strictly read-only mode (never fetches, never pushes, never edits Git refs).
async fn App::read_report_published_journal(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
) -> ReadOnlyPublishedJournalInput noraise {
  let ws = match self.resolve_ledger_workspace(project, workspace) {
    Ok(rw) => rw
    Err(reason) =>
      return {
        journal_configured: false,
        branch: None,
        published_commit_id: None,
        published_history: None,
        pending_batches: [],
        pending_conflicts: [],
        missing_reason: Some(reason),
      }
  }
  let cfg = self.read_workflow_ledger_config_for(ws.root)
  if !cfg.problems.is_empty() {
    return {
      journal_configured: false,
      branch: None,
      published_commit_id: None,
      published_history: None,
      pending_batches: [],
      pending_conflicts: [],
      missing_reason: Some(
        "Invalid [workflow_ledger] configuration: \{cfg.problems[0]}",
      ),
    }
  }
  guard cfg.is_configured() && cfg.branch is Some(wire_branch) else {
    return {
      journal_configured: false,
      branch: None,
      published_commit_id: None,
      published_history: None,
      pending_batches: [],
      pending_conflicts: [],
      missing_reason: None,
    }
  }
  let journal = self.workflow_ledger.git_journal()
  match journal.adapter_available() {
    Err(reason) =>
      return {
        journal_configured: true,
        branch: None,
        published_commit_id: None,
        published_history: None,
        pending_batches: [],
        pending_conflicts: [],
        missing_reason: Some(reason),
      }
    Ok(_) => ()
  }
  let branch = @workflow_ledger.JournalBranchName(wire_branch.to_string()) catch {
    err =>
      return {
        journal_configured: true,
        branch: None,
        published_commit_id: None,
        published_history: None,
        pending_batches: [],
        pending_conflicts: [],
        missing_reason: Some(err.message()),
      }
  }
  let rev_res : Result[JournalRevisionSnapshot, JournalAdapterError] = Ok(
    journal.published(repo_dir=ws.root, branch~),
  ) catch {
    err => Err(err)
  }
  let rev = match rev_res {
    Ok(r) => r
    Err(err) =>
      return {
        journal_configured: true,
        branch: Some(branch),
        published_commit_id: None,
        published_history: None,
        pending_batches: [],
        pending_conflicts: [],
        missing_reason: Some(err.message()),
      }
  }
  let pending_batches : ReadOnlyArray[@journal.Batch] = journal.pending(
    repo_dir=ws.root,
    branch~,
  ) catch {
    _ => []
  }
  let conflicts : ReadOnlyArray[@journal.Conflict] = if !pending_batches.is_empty() {
    let planned : @journal.Plan? = Some(
      rev.history.plan(
        pending_batches[:],
        replay=@workflow_ledger.evaluate_publication_replay,
      ),
    ) catch {
      _ => None
    }
    match planned {
      Some(p) => p.conflicts
      None => []
    }
  } else {
    []
  }
  {
    journal_configured: true,
    branch: Some(branch),
    published_commit_id: parse_wire_commit_id_opt(rev.commit_id),
    published_history: Some(rev.history),
    pending_batches,
    pending_conflicts: conflicts,
    missing_reason: None,
  }
}

///|
/// Builds strictly scope-isolated `ReportSourceBundle` inputs for `Private` or
/// `Published` reports. `Published` scope NEVER reads private local JSONL
/// streams (`IDX-1`).
async fn App::load_report_source_bundle(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
  scope : @app.WireReportScope,
) -> Result[
  @workflow_ledger.ReportSourceBundle,
  (@app.WireLedgerRefusalCode, String),
] noraise {
  match self.load_report_sources(project, workspace, scope) {
    Ok(sources) => Ok(sources)
    Err(Refused(code, reason)) => Err((code, reason))
    Err(Unread(err)) => Err((StorageFailure, err.message()))
  }
}

///|
/// Why there are no sources for a report.
priv enum ReportSourceFault {
  Refused(@app.WireLedgerRefusalCode, String)
  /// The store cannot read the private records.
  Unread(WorkflowLedgerStoreError)
}

///|
/// The sources of `load_report_source_bundle`, or the fault with its type.
async fn App::load_report_sources(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
  scope : @app.WireReportScope,
) -> Result[@workflow_ledger.ReportSourceBundle, ReportSourceFault] noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Err(Refused(InvalidInput, reason))
    Ok(_) => ()
  }
  if workspace is Some(_) {
    match self.resolve_ledger_workspace(project, workspace) {
      Err(reason) => return Err(Refused(WorkspaceUnavailable, reason))
      Ok(_) => ()
    }
  }
  let pub_in = self.read_report_published_journal(project, workspace)
  match scope {
    Published =>
      Ok(
        @workflow_ledger.ReportSourceBundle::PublishedSources(
          project~,
          journal_configured=pub_in.journal_configured,
          published_commit_id=pub_in.published_commit_id,
          published_history=pub_in.published_history,
          pending_conflicts=pub_in.pending_conflicts,
          missing_reason=pub_in.missing_reason,
        ),
      )
    Private => {
      let loaded : Result[
        (
          ReadOnlyArray[
            (
              @workflow_ledger.DiscoveryId,
              ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
            ),
          ],
          ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
        ),
        WorkflowLedgerStoreError,
      ] = Ok(self.workflow_ledger.load_all_project_streams(project)) catch {
        err => Err(err)
      }
      match loaded {
        Err(err) => Err(Unread(err))
        Ok((discoveries, links)) => {
          let retention_events : Result[
            ReadOnlyArray[@workflow_ledger.StoredRetentionEvent],
            WorkflowLedgerStoreError,
          ] = Ok(self.workflow_ledger.store.val.read_retention_stream(project)) catch {
            err => Err(err)
          }
          let retention_markers : Int32 = match retention_events {
            Ok(evs) => {
              let mut count : Int32 = 0
              for ev in evs {
                if ev.event() is RecordSetAside(..) {
                  count += 1
                }
              }
              count
            }
            Err(_) => {
              self.workflow_ledger.notify_read_failure(project)
              0
            }
          }
          let repair_history : ReadOnlyArray[
            (
              @workflow_ledger.RepairArchiveRecord,
              @workflow_ledger.RepairUndoState,
            ),
          ] = self.workflow_ledger.store.val.read_repair_history(project) catch {
            _ => []
          }
          let repair_state = @workflow_ledger.summarize_repair_history(
            repair_history[:],
            retention_set_aside_records=retention_markers,
          )
          Ok(
            @workflow_ledger.ReportSourceBundle::PrivateSources(
              project~,
              discoveries~,
              links~,
              published_commit_id=pub_in.published_commit_id,
              published_history=pub_in.published_history,
              pending_conflicts=pub_in.pending_conflicts,
              repair_state~,
            ),
          )
        }
      }
    }
  }
}

///|
/// RPC `query_ledger_handoffs_report`: returns ready backlog, handed-off
/// revisions, blockers, and unresolved decisions with explicit freshness and
/// coverage metadata.
async fn App::query_ledger_handoffs_report(
  self : App,
  request : @app.QueryLedgerHandoffsReportRequest,
) -> @app.LedgerHandoffsReportReply noraise {
  let bundle = match
    self.load_report_source_bundle(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(b) => b
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let verified_at = (self.now)()
  let snap : Result[IndexedReportsSnapshot, WorkflowLedgerReportIndexError] = Ok(
    self.workflow_ledger.report_index().load_or_refresh(bundle, verified_at~),
  ) catch {
    err => Err(err)
  }
  match snap {
    Err(err) =>
      Refused(code=report_index_error_to_wire_code(err), reason=err.message())
    Ok(s) =>
      Ready(
        report=@workflow_ledger.filter_handoffs_report(
          s.handoffs,
          request.discovery_id,
        ),
      )
  }
}

///|
/// RPC `query_ledger_progress_report`: returns deduplicated effort rollups with
/// multi-path attribution across overlapping epics, sprints, sprees, feature
/// pushes, and campaigns.
async fn App::query_ledger_progress_report(
  self : App,
  request : @app.QueryLedgerProgressReportRequest,
) -> @app.LedgerProgressReportReply noraise {
  let bundle = match
    self.load_report_source_bundle(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(b) => b
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let verified_at = (self.now)()
  let snap : Result[IndexedReportsSnapshot, WorkflowLedgerReportIndexError] = Ok(
    self.workflow_ledger.report_index().load_or_refresh(bundle, verified_at~),
  ) catch {
    err => Err(err)
  }
  match snap {
    Err(err) =>
      Refused(code=report_index_error_to_wire_code(err), reason=err.message())
    Ok(s) =>
      Ready(
        report=@workflow_ledger.filter_progress_report(
          s.progress,
          request.effort_id,
        ),
      )
  }
}

///|
/// RPC `query_ledger_outcomes_report`: returns release and effort goal outcomes
/// (keeping unassessed outcomes `Unknown` with explicit `missing_evidence`) and
/// release feedback trails.
async fn App::query_ledger_outcomes_report(
  self : App,
  request : @app.QueryLedgerOutcomesReportRequest,
) -> @app.LedgerOutcomesReportReply noraise {
  let bundle = match
    self.load_report_source_bundle(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(b) => b
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let verified_at = (self.now)()
  let snap : Result[IndexedReportsSnapshot, WorkflowLedgerReportIndexError] = Ok(
    self.workflow_ledger.report_index().load_or_refresh(bundle, verified_at~),
  ) catch {
    err => Err(err)
  }
  match snap {
    Err(err) =>
      Refused(code=report_index_error_to_wire_code(err), reason=err.message())
    Ok(s) =>
      Ready(
        report=@workflow_ledger.filter_outcomes_report(
          s.outcomes,
          request.release,
          request.effort_id,
        ),
      )
  }
}

///|
/// RPC `query_ledger_history_report`: returns the chronological, provenance-rich
/// discovery, effort, and timeline view over private or published facts.
async fn App::query_ledger_history_report(
  self : App,
  request : @app.QueryLedgerHistoryReportRequest,
) -> @app.LedgerHistoryReportReply noraise {
  let bundle = match
    self.load_report_source_bundle(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(b) => b
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let verified_at = (self.now)()
  let snap : Result[IndexedReportsSnapshot, WorkflowLedgerReportIndexError] = Ok(
    self.workflow_ledger.report_index().load_or_refresh(bundle, verified_at~),
  ) catch {
    err => Err(err)
  }
  match snap {
    Err(err) =>
      Refused(code=report_index_error_to_wire_code(err), reason=err.message())
    Ok(s) =>
      Ready(
        report=@workflow_ledger.filter_history_report(
          s.history,
          request.discovery_id,
          request.effort_id,
        ),
      )
  }
}

///|
/// RPC `rebuild_ledger_report_index`: stages a clean native SQLite rebuild,
/// verifies equivalence against the pure portable folds, and swaps it in
/// atomically (refusing with `AdapterUnavailable` on targets without SQLite).
async fn App::rebuild_ledger_report_index(
  self : App,
  request : @app.RebuildLedgerReportIndexRequest,
) -> @app.LedgerReportIndexStatusReply noraise {
  let bundle = match
    self.load_report_source_bundle(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(b) => b
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let verified_at = (self.now)()
  let started_ms = (self.diagnostic_now)().to_int64()
  let rebuilt : Result[
    @app.WireReportIndexStatusView,
    WorkflowLedgerReportIndexError,
  ] = Ok(self.workflow_ledger.report_index().rebuild(bundle, verified_at~)) catch {
    err => Err(err)
  }
  match rebuilt {
    Err(err) =>
      Refused(code=report_index_error_to_wire_code(err), reason=err.message())
    Ok(st) => {
      let elapsed = (self.diagnostic_now)().to_int64() - started_ms
      let elapsed_ms = if elapsed < 0L { 0L } else { elapsed }
      Ready(status={ ..st, elapsed_ms, })
    }
  }
}
