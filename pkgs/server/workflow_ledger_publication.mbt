// Server-side `App` RPC handlers for `add-workflow-ledger` Group 3:
// explicit opt-in selection preview, digest-bound confirmation, remote
// synchronization with conflict preservation, and read-only status inspection.
//
// Reads (`show_ledger_discovery`, `list_ledger_discoveries`, `show_ledger_links`,
// `preview_ledger_publication`, `show_ledger_publication_status`) NEVER publish,
// NEVER fetch or push to `origin`, and NEVER modify Git references, the factory
// ledger, live runs, or external issue trackers.

///|
/// Reads layered workspace configuration (`mission-control.toml` through
/// `mission-control.local.toml`) and parses `[workflow_ledger]` strictly in
/// read-only mode.
async fn App::read_workflow_ledger_config_for(
  self : App,
  ws_root : @core.FolderPath,
) -> @core.WorkspaceWorkflowLedgerConfig noraise {
  let files = answer(
    @core.read_workspace_layered_config_files(ws_root),
    self.machine,
  )
  @core.parse_workspace_workflow_ledger_config(files[:])
}

///|
/// Read-only offline publication snapshot loaded once per query so individual
/// discoveries and the links stream compute strictly stream-scoped freshness
/// without N+1 Git subprocesses or cross-stream contamination.
priv struct PublicationFreshnessSnapshot {
  journal_configured : Bool
  published_history : @journal.History?
  pending : ReadOnlyArray[@journal.Batch]
  conflicts : ReadOnlyArray[@journal.Conflict]
  receipts : ReadOnlyArray[@workflow_ledger.ExportReceiptRecord]
}

///|
fn PublicationFreshnessSnapshot::aggregate_state(
  self : PublicationFreshnessSnapshot,
) -> @app.WirePublicationState {
  match self.published_history {
    Some(hist) =>
      @workflow_ledger.compute_publication_state(
        journal_configured=self.journal_configured,
        published_history=hist,
        pending_batches=self.pending[:],
        conflicts=self.conflicts[:],
        receipts=self.receipts[:],
      )
    None => LocalOnly
  }
}

///|
fn PublicationFreshnessSnapshot::stream_state(
  self : PublicationFreshnessSnapshot,
  stream_id : @eventing.StreamId,
) -> @app.WirePublicationState {
  match self.published_history {
    Some(hist) =>
      @workflow_ledger.compute_stream_publication_state(
        stream_id~,
        journal_configured=self.journal_configured,
        published_history=hist,
        pending_batches=self.pending[:],
        conflicts=self.conflicts[:],
        receipts=self.receipts[:],
      )
    None => LocalOnly
  }
}

///|
/// Strictly read-only, offline freshness snapshot used by `ledger show`,
/// `ledger list`, and `ledger links`. Never contacts `origin` and never writes
/// to Git or disk.
async fn App::read_ledger_publication_freshness_snapshot(
  self : App,
  project : @app.ProjectId,
) -> PublicationFreshnessSnapshot noraise {
  let empty : PublicationFreshnessSnapshot = {
    journal_configured: false,
    published_history: None,
    pending: [],
    conflicts: [],
    receipts: [],
  }
  let ws = match self.resolve_ledger_workspace(project, None) {
    Ok(rw) => rw
    Err(_) => return empty
  }
  let cfg = self.read_workflow_ledger_config_for(ws.root)
  guard cfg.is_configured() && cfg.branch is Some(wire_branch) else {
    return empty
  }
  let journal = self.workflow_ledger.git_journal()
  guard journal.adapter_available() is Ok(_) else {
    return { ..empty, journal_configured: true, }
  }
  let branch = @workflow_ledger.JournalBranchName(wire_branch.to_string()) catch {
    _ => return empty
  }
  let rev_opt : JournalRevisionSnapshot? = Some(
    journal.published(repo_dir=ws.root, branch~),
  ) catch {
    _ => None
  }
  let pend_opt : ReadOnlyArray[@journal.Batch]? = Some(
    journal.pending(repo_dir=ws.root, branch~),
  ) catch {
    _ => None
  }
  let receipts : ReadOnlyArray[@workflow_ledger.ExportReceiptRecord] = self.workflow_ledger.store.val.read_export_receipts(
    project,
  ) catch {
    _ => []
  }
  let branch_receipts = @workflow_ledger.filter_receipts_for_branch(
    receipts[:],
    branch,
  )
  match (rev_opt, pend_opt) {
    (Some(rev), Some(pend)) => {
      let conflicts : ReadOnlyArray[@journal.Conflict] = if pend.is_empty() {
        []
      } else {
        let planned : @journal.Plan? = Some(
          rev.history.plan(
            pend[:],
            replay=@workflow_ledger.evaluate_publication_replay,
          ),
        ) catch {
          _ => None
        }
        match planned {
          Some(p) => p.conflicts
          None => []
        }
      }
      {
        journal_configured: true,
        published_history: Some(rev.history),
        pending: pend,
        conflicts,
        receipts: branch_receipts,
      }
    }
    _ => { ..empty, journal_configured: true, }
  }
}

///|
/// Loads all discovery streams and the project links stream from the private
/// outside-Git `WorkflowLedgerStore` for publication planning.
async fn WorkflowLedgerService::load_all_project_streams(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
) -> (
  ReadOnlyArray[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ],
  ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
) raise WorkflowLedgerStoreError {
  let ids = self.store.val.list_project_discoveries(project)
  let disc_pairs : Array[
    (
      @workflow_ledger.DiscoveryId,
      ReadOnlyArray[@workflow_ledger.StoredLedgerEvent],
    ),
  ] = []
  for id in ids {
    let events = self.store.val.read_stream(project, id)
    disc_pairs.push((id, events))
  }
  let links = self.store.val.read_links_stream(project)
  (ReadOnlyArray::from_array(disc_pairs), links)
}

///|
/// Resolves workspace, `[workflow_ledger]` configuration, and adapter
/// availability for publication operations that require a configured journal.
async fn App::resolve_configured_publication_target(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
) -> Result[
  (ResolvedWorkspace, @workflow_ledger.JournalBranchName),
  (@app.WireLedgerRefusalCode, String),
] noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Err((InvalidInput, reason))
    Ok(_) => ()
  }
  let ws = match self.resolve_ledger_workspace(project, workspace) {
    Ok(rw) => rw
    Err(reason) => return Err((WorkspaceUnavailable, reason))
  }
  let cfg = self.read_workflow_ledger_config_for(ws.root)
  if !cfg.problems.is_empty() {
    return Err(
      (
        InvalidInput,
        "Invalid [workflow_ledger] configuration: \{cfg.problems[0]}",
      ),
    )
  }
  guard cfg.is_configured() && cfg.branch is Some(wire_branch) else {
    return Err(
      (
        JournalNotConfigured,
        "Shared workflow ledger journal is not enabled for this workspace. Configure [workflow_ledger] with enabled = true and branch = \"workflow-ledger\" in mission-control.toml to opt in.",
      ),
    )
  }
  match self.workflow_ledger.git_journal().adapter_available() {
    Err(reason) => return Err((AdapterUnavailable, reason))
    Ok(_) => ()
  }
  let branch = @workflow_ledger.JournalBranchName(wire_branch.to_string()) catch {
    err => return Err((InvalidInput, err.message()))
  }
  Ok((ws, branch))
}

///|
fn parse_wire_commit_id_opt(raw : String?) -> @app.WireGitCommitId? {
  match raw {
    Some(s) => Some(@app.WireGitCommitId(s)) catch { _ => None }
    None => None
  }
}

///|
fn build_publication_status_view(
  project~ : @app.ProjectId,
  branch~ : @workflow_ledger.JournalBranchName?,
  adapter~ : @app.WireJournalAdapterState,
  revision~ : JournalRevisionSnapshot?,
  pending~ : ReadOnlyArray[@journal.Batch],
  conflicts~ : ReadOnlyArray[@journal.Conflict],
  receipts~ : ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
  verified_at~ : @app.UnixMillis,
) -> @app.WirePublicationStatusView raise @app.WorkflowLedgerWireError {
  let journal : @app.WireJournalConfigState = match branch {
    Some(b) => Configured(branch=@app.WireJournalBranchName(b.as_str()))
    None => Disabled
  }
  let scoped_receipts : ReadOnlyArray[@workflow_ledger.ExportReceiptRecord] = match
    branch {
    Some(b) => @workflow_ledger.filter_receipts_for_branch(receipts[:], b)
    None => receipts
  }
  let empty_hist = @journal.History::from_committed([]) catch {
    _ => abort("empty journal history must succeed")
  }
  let hist = match revision {
    Some(r) => r.history
    None => empty_hist
  }
  let wire_commit : @app.WireGitCommitId? = match revision {
    Some({ commit_id: Some(raw), .. }) => Some(@app.WireGitCommitId(raw))
    _ => None
  }
  let pending_ids : Array[@app.WireExportId] = []
  for pb in pending {
    pending_ids.push(@app.WireExportId(pb.id.as_string()))
  }
  let wire_conflicts : Array[@app.WirePublicationConflict] = []
  for c in conflicts {
    wire_conflicts.push(@workflow_ledger.journal_conflict_to_wire(c))
  }
  let wire_receipts : Array[@app.WirePublicationReceipt] = []
  for r in scoped_receipts {
    wire_receipts.push(@workflow_ledger.export_receipt_to_wire(r))
  }
  let pub_state = @workflow_ledger.compute_publication_state(
    journal_configured=branch is Some(_),
    published_history=hist,
    pending_batches=pending[:],
    conflicts=conflicts[:],
    receipts=scoped_receipts[:],
  )
  {
    project,
    journal,
    adapter,
    publication_state: pub_state,
    published_commit_id: wire_commit,
    published_stream_count: hist.streams().length(),
    published_fact_count: @workflow_ledger.count_published_facts(hist),
    pending_export_ids: ReadOnlyArray::from_array(pending_ids),
    conflicts: ReadOnlyArray::from_array(wire_conflicts),
    receipts: ReadOnlyArray::from_array(wire_receipts),
    verified_at,
  }
}

///|
/// `preview_ledger_publication`: strictly read-only preview of shareable facts,
/// allowlist exclusions, target branch, and confirmation digest. Never mutates
/// Git, the pending queue, or local stores.
async fn App::preview_ledger_publication(
  self : App,
  request : @app.PreviewLedgerPublicationRequest,
) -> @app.LedgerPublicationPreviewReply noraise {
  let (ws, branch) = match
    self.resolve_configured_publication_target(
      request.project,
      request.workspace,
    ) {
    Ok(pair) => pair
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let selection = @workflow_ledger.domain_publication_selection(
    request.selection,
  ) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let (discoveries, links) = self.workflow_ledger.load_all_project_streams(
    request.project,
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let journal = self.workflow_ledger.git_journal()
  let published_rev = journal.published(repo_dir=ws.root, branch~) catch {
    err =>
      return Refused(code=journal_error_to_wire_code(err), reason=err.message())
  }
  let pending = journal.pending(repo_dir=ws.root, branch~) catch {
    err =>
      return Refused(code=journal_error_to_wire_code(err), reason=err.message())
  }
  let plan = @workflow_ledger.plan_publication(
    project=request.project,
    workspace=ws.ws_ref.workspace,
    branch~,
    selection~,
    discoveries=discoveries[:],
    links=links[:],
    published_history=published_rev.history,
    pending_batches=pending[:],
  ) catch {
    err => {
      let (code, reason) = journal_core_error_to_wire(err)
      return Refused(code~, reason~)
    }
  }
  let wire_preview = @workflow_ledger.publication_plan_to_wire(
    plan,
    verified_at=(self.now)(),
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  Ready(preview=wire_preview)
}

///|
/// `confirm_ledger_publication`: verifies permission scope and exact preview
/// digest under the project lock, queues selected batches via `eventing-git`,
/// persists local-to-export receipt mappings outside Git, and unless
/// `queue_only` is true, synchronizes to the configured remote branch.
async fn App::confirm_ledger_publication(
  self : App,
  request : @app.ConfirmLedgerPublicationRequest,
) -> @app.LedgerPublicationStatusReply noraise {
  let (ws, branch) = match
    self.resolve_configured_publication_target(
      request.project,
      request.workspace,
    ) {
    Ok(pair) => pair
    Err((code, reason)) => return Refused(code~, reason~)
  }
  if request.branch.to_string() != branch.as_str() {
    return Refused(
      code=PermissionScopeMismatch,
      reason="Requested confirmation branch '\{request.branch.to_string()}' does not match configured workspace workflow ledger branch '\{branch.as_str()}'.",
    )
  }
  let selection = @workflow_ledger.domain_publication_selection(
    request.selection,
  ) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let expected_digest = @workflow_ledger.PreviewDigest(
    request.expected_digest.to_string(),
  ) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let attempts = match request.attempts {
    Some(a) => a.to_int()
    None => 3
  }
  let outcome : Ref[@app.LedgerPublicationStatusReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized publication reply"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = try {
    self.workflow_ledger.store.val.with_project_lock(request.project, () => {
      // Re-verify `[workflow_ledger]` opt-in config & branch scope inside the
      // project lock to prevent TOCTOU races with concurrent config changes.
      let locked_cfg = self.read_workflow_ledger_config_for(ws.root)
      if !locked_cfg.problems.is_empty() {
        outcome.val = Refused(
          code=InvalidInput,
          reason="Invalid [workflow_ledger] configuration: \{locked_cfg.problems[0]}",
        )
        return
      }
      guard locked_cfg.is_configured() &&
        locked_cfg.branch is Some(locked_branch) else {
        outcome.val = Refused(
          code=JournalNotConfigured,
          reason="Shared workflow ledger journal is no longer enabled for this workspace.",
        )
        return
      }
      if locked_branch != request.branch {
        outcome.val = Refused(
          code=PermissionScopeMismatch,
          reason="Requested confirmation branch '\{request.branch.to_string()}' does not match configured workspace workflow ledger branch '\{locked_branch.to_string()}'.",
        )
        return
      }
      let (discoveries, links) = self.workflow_ledger.load_all_project_streams(
        request.project,
      )
      let local_fact_index = @workflow_ledger.build_local_export_mapping_index(
        discoveries=discoveries[:],
        links=links[:],
      )
      let journal = self.workflow_ledger.git_journal()
      let published_rev = journal.published(repo_dir=ws.root, branch~) catch {
        err => {
          outcome.val = Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
          return
        }
      }
      let pending = journal.pending(repo_dir=ws.root, branch~) catch {
        err => {
          outcome.val = Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
          return
        }
      }
      let plan = @workflow_ledger.plan_publication(
        project=request.project,
        workspace=ws.ws_ref.workspace,
        branch~,
        selection~,
        discoveries=discoveries[:],
        links=links[:],
        published_history=published_rev.history,
        pending_batches=pending[:],
      ) catch {
        err => {
          let (code, reason) = journal_core_error_to_wire(err)
          outcome.val = Refused(code~, reason~)
          return
        }
      }
      if plan.selection_digest() != expected_digest {
        outcome.val = Refused(
          code=SelectionDigestMismatch,
          reason="Publication selection changed since preview (expected \{expected_digest.as_str()}, current \{plan.selection_digest().as_str()}). Run preview again before confirming.",
        )
        return
      }
      let mut merged_receipts = self.workflow_ledger.store.val.read_export_receipts(
        request.project,
      )
      // Enforce consolidated state store reserved governance quotas (STORE-2, P1-5)
      // across every planned `wf/` batch BEFORE appending to the journal so `wf/`
      // writes can never starve `flags/ledger` kill switches or `attest/` revocations.
      let mut projected_usage = estimate_journal_usage(published_rev.history)
      let seen_streams : Map[String, Int64] = Map([])
      for planned in plan.batches() {
        let b = planned.batch()
        let stream_name = b.stream.as_string()
        if stream_name.has_prefix("wf/") {
          let state_stream = @state_store.StateStreamId(stream_name) catch {
            err => {
              outcome.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          let mut batch_bytes_i64 : Int64 = 0L
          for ev in b.events {
            batch_bytes_i64 += ev.payload.length().to_int64()
          }
          let batch_bytes = if batch_bytes_i64 > 2147483647L {
            2147483647
          } else {
            batch_bytes_i64.to_int()
          }
          let prev_bytes : Int64 = match seen_streams.get(stream_name) {
            Some(v) => v
            None =>
              existing_stream_bytes(published_rev.history, b.stream).to_int64()
          }
          let is_new_stream = !seen_streams.contains(stream_name) &&
            published_rev.history.read(b.stream).length() == 0
          let projected_blob_i64 = prev_bytes + batch_bytes_i64
          let projected_blob_bytes = if projected_blob_i64 > 2147483647L {
            2147483647
          } else {
            projected_blob_i64.to_int()
          }
          projected_usage = @state_store.admit_write(
            projected_usage,
            state_stream,
            is_new_stream~,
            projected_blob_bytes~,
            delta_bytes=batch_bytes,
          ) catch {
            err => {
              outcome.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          seen_streams[stream_name] = projected_blob_i64
        }
      }
      // Persist each batch's receipt immediately after `journal.append` succeeds
      // so a mid-loop error never orphans an already-queued batch without its
      // `export_id -> local_fact_ids` receipt mapping.
      for planned in plan.batches() {
        let receipt = journal.append(
          repo_dir=ws.root,
          branch~,
          batch=planned.batch(),
        ) catch {
          err => {
            outcome.val = Refused(
              code=journal_error_to_wire_code(err),
              reason=err.message(),
            )
            return
          }
        }
        let rec_state : @workflow_ledger.ExportReceiptState = match receipt {
          Queued(_) => Queued
          Published(entry) =>
            Published(
              commit_id=parse_wire_commit_id_opt(published_rev.commit_id),
              tail_version=entry.tail.version
                .map(v => v.to_int64())
                .unwrap_or(1L),
              tail_digest=entry.tail.digest,
            )
        }
        let rec = @workflow_ledger.receipt_record_for_planned_batch(
          planned,
          branch~,
          selection_digest=plan.selection_digest(),
          state=rec_state,
        )
        merged_receipts = @workflow_ledger.upsert_export_receipts(
          merged_receipts[:],
          [rec],
        )
        self.workflow_ledger.store.val.save_export_receipts(
          request.project,
          merged_receipts,
        )
      }
      if request.queue_only {
        let after_rev = journal.published(repo_dir=ws.root, branch~) catch {
          err => {
            outcome.val = Refused(
              code=journal_error_to_wire_code(err),
              reason=err.message(),
            )
            return
          }
        }
        let after_pend = journal.pending(repo_dir=ws.root, branch~) catch {
          err => {
            outcome.val = Refused(
              code=journal_error_to_wire_code(err),
              reason=err.message(),
            )
            return
          }
        }
        let reconciled = @workflow_ledger.reconcile_export_receipts(
          merged_receipts[:],
          branch~,
          published_commit_id=parse_wire_commit_id_opt(after_rev.commit_id),
          published_history=after_rev.history,
          pending_batches=after_pend[:],
          conflicts=[],
          local_fact_index~,
        )
        self.workflow_ledger.store.val.save_export_receipts(
          request.project,
          reconciled,
        )
        let status = build_publication_status_view(
          project=request.project,
          branch=Some(branch),
          adapter=Available,
          revision=Some(after_rev),
          pending=after_pend,
          conflicts=[],
          receipts=reconciled,
          verified_at=(self.now)(),
        ) catch {
          err => {
            outcome.val = Refused(code=StorageFailure, reason=err.message())
            return
          }
        }
        outcome.val = Ready(status~)
        return
      }
      let sync_res = journal.sync(
        repo_dir=ws.root,
        branch~,
        attempts~,
        replay=@workflow_ledger.evaluate_publication_replay,
      ) catch {
        err => {
          outcome.val = Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
          return
        }
      }
      let conflicts : ReadOnlyArray[@journal.Conflict] = match
        sync_res.outcome {
        Conflicted(cs) => cs
        Confirmed | Deferred => []
      }
      let reconciled = @workflow_ledger.reconcile_export_receipts(
        merged_receipts[:],
        branch~,
        published_commit_id=parse_wire_commit_id_opt(
          sync_res.revision.commit_id,
        ),
        published_history=sync_res.revision.history,
        pending_batches=sync_res.pending[:],
        conflicts=conflicts[:],
        local_fact_index~,
      )
      self.workflow_ledger.store.val.save_export_receipts(
        request.project,
        reconciled,
      )
      let status = build_publication_status_view(
        project=request.project,
        branch=Some(branch),
        adapter=Available,
        revision=Some(sync_res.revision),
        pending=sync_res.pending,
        conflicts~,
        receipts=reconciled,
        verified_at=(self.now)(),
      ) catch {
        err => {
          outcome.val = Refused(code=StorageFailure, reason=err.message())
          return
        }
      }
      outcome.val = Ready(status~)
    })
    Ok(())
  } catch {
    err => Err(err)
  }
  match lock_res {
    Ok(_) => outcome.val
    Err(err) => Refused(code=StorageFailure, reason=err.message())
  }
}

///|
/// `sync_ledger_publication`: synchronizes queued batches with the configured
/// remote journal branch, resolving interrupted acknowledgements by export ID
/// and keeping conflicting decisions recoverable and out of shared history.
async fn App::sync_ledger_publication(
  self : App,
  request : @app.SyncLedgerPublicationRequest,
) -> @app.LedgerPublicationStatusReply noraise {
  let (ws, branch) = match
    self.resolve_configured_publication_target(
      request.project,
      request.workspace,
    ) {
    Ok(pair) => pair
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let attempts = match request.attempts {
    Some(a) => a.to_int()
    None => 3
  }
  let outcome : Ref[@app.LedgerPublicationStatusReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized sync reply"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = try {
    self.workflow_ledger.store.val.with_project_lock(request.project, () => {
      // Re-verify `[workflow_ledger]` opt-in config & branch scope inside the
      // project lock to prevent TOCTOU races with concurrent config changes.
      let locked_cfg = self.read_workflow_ledger_config_for(ws.root)
      if !locked_cfg.problems.is_empty() {
        outcome.val = Refused(
          code=InvalidInput,
          reason="Invalid [workflow_ledger] configuration: \{locked_cfg.problems[0]}",
        )
        return
      }
      guard locked_cfg.is_configured() &&
        locked_cfg.branch is Some(locked_branch) else {
        outcome.val = Refused(
          code=JournalNotConfigured,
          reason="Shared workflow ledger journal is no longer enabled for this workspace.",
        )
        return
      }
      if locked_branch.to_string() != branch.as_str() {
        outcome.val = Refused(
          code=PermissionScopeMismatch,
          reason="Configured workspace workflow ledger branch changed concurrently to '\{locked_branch.to_string()}'.",
        )
        return
      }
      let journal = self.workflow_ledger.git_journal()
      let sync_res = journal.sync(
        repo_dir=ws.root,
        branch~,
        attempts~,
        replay=@workflow_ledger.evaluate_publication_replay,
      ) catch {
        err => {
          outcome.val = Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
          return
        }
      }
      let conflicts : ReadOnlyArray[@journal.Conflict] = match
        sync_res.outcome {
        Conflicted(cs) => cs
        Confirmed | Deferred => []
      }
      let existing_receipts = self.workflow_ledger.store.val.read_export_receipts(
        request.project,
      )
      let (discoveries, links) = self.workflow_ledger.load_all_project_streams(
        request.project,
      )
      let local_fact_index = @workflow_ledger.build_local_export_mapping_index(
        discoveries=discoveries[:],
        links=links[:],
      )
      let reconciled = @workflow_ledger.reconcile_export_receipts(
        existing_receipts[:],
        branch~,
        published_commit_id=parse_wire_commit_id_opt(
          sync_res.revision.commit_id,
        ),
        published_history=sync_res.revision.history,
        pending_batches=sync_res.pending[:],
        conflicts=conflicts[:],
        local_fact_index~,
      )
      self.workflow_ledger.store.val.save_export_receipts(
        request.project,
        reconciled,
      )
      let status = build_publication_status_view(
        project=request.project,
        branch=Some(branch),
        adapter=Available,
        revision=Some(sync_res.revision),
        pending=sync_res.pending,
        conflicts~,
        receipts=reconciled,
        verified_at=(self.now)(),
      ) catch {
        err => {
          outcome.val = Refused(code=StorageFailure, reason=err.message())
          return
        }
      }
      outcome.val = Ready(status~)
    })
    Ok(())
  } catch {
    err => Err(err)
  }
  match lock_res {
    Ok(_) => outcome.val
    Err(err) => Refused(code=StorageFailure, reason=err.message())
  }
}

///|
/// `show_ledger_publication_status`: read-only inspection of configured branch,
/// adapter availability, locally observed published tip, pending queue, export
/// receipts, and unresolved conflicts. Never fetches, pushes, or mutates Git.
async fn App::show_ledger_publication_status(
  self : App,
  request : @app.ShowLedgerPublicationStatusRequest,
) -> @app.LedgerPublicationStatusReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let receipts = self.workflow_ledger.store.val.read_export_receipts(
    request.project,
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let journal = self.workflow_ledger.git_journal()
  let adapter : @app.WireJournalAdapterState = match
    journal.adapter_available() {
    Ok(_) => Available
    Err(reason) => Unavailable(reason~)
  }
  let ws_opt : ResolvedWorkspace? = match
    self.resolve_ledger_workspace(request.project, request.workspace) {
    Ok(rw) => Some(rw)
    Err(_) => None
  }
  let branch_opt : @workflow_ledger.JournalBranchName? = match ws_opt {
    Some(ws) => {
      let cfg = self.read_workflow_ledger_config_for(ws.root)
      if !cfg.problems.is_empty() {
        return Refused(
          code=InvalidInput,
          reason="Invalid [workflow_ledger] configuration: \{cfg.problems[0]}",
        )
      }
      if cfg.is_configured() && cfg.branch is Some(wb) {
        Some(@workflow_ledger.JournalBranchName(wb.to_string())) catch {
          err => return Refused(code=InvalidInput, reason=err.message())
        }
      } else {
        None
      }
    }
    None => None
  }
  let (revision_opt, pending) : (
    JournalRevisionSnapshot?,
    ReadOnlyArray[@journal.Batch],
  ) = match (ws_opt, branch_opt) {
    (Some(ws), Some(branch)) if adapter is Available => {
      let rev = journal.published(repo_dir=ws.root, branch~) catch {
        err =>
          return Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
      }
      let pend = journal.pending(repo_dir=ws.root, branch~) catch {
        err =>
          return Refused(
            code=journal_error_to_wire_code(err),
            reason=err.message(),
          )
      }
      (Some(rev), pend)
    }
    _ => (None, [])
  }
  // Surface any active conflicts from the local pending queue without mutating
  // anything on disk or remote.
  let conflicts : ReadOnlyArray[@journal.Conflict] = match revision_opt {
    Some(rev) if !pending.is_empty() => {
      let plan : @journal.Plan? = Some(
        rev.history.plan(
          pending[:],
          replay=@workflow_ledger.evaluate_publication_replay,
        ),
      ) catch {
        _ => None
      }
      match plan {
        Some(p) => p.conflicts
        None => []
      }
    }
    _ => []
  }
  // Reconcile persisted receipts purely in memory (zero disk writes) so status
  // views never display stale Queued states alongside computed conflicts or
  // published batches, and recover any missing receipt mappings after a crash.
  let view_receipts : ReadOnlyArray[@workflow_ledger.ExportReceiptRecord] = match
    (branch_opt, revision_opt) {
    (Some(branch), Some(rev)) => {
      let local_fact_index : Map[
        @eventing.EventId,
        @workflow_ledger.ExportMappingEntry,
      ] = match
        (Some(self.workflow_ledger.load_all_project_streams(request.project)) catch {
          _ => None
        }) {
        Some((discoveries, links)) =>
          @workflow_ledger.build_local_export_mapping_index(
            discoveries=discoveries[:],
            links=links[:],
          )
        None => Map([])
      }
      @workflow_ledger.reconcile_export_receipts(
        receipts[:],
        branch~,
        published_commit_id=parse_wire_commit_id_opt(rev.commit_id),
        published_history=rev.history,
        pending_batches=pending[:],
        conflicts=conflicts[:],
        local_fact_index~,
      )
    }
    _ => receipts
  }
  let status = build_publication_status_view(
    project=request.project,
    branch=branch_opt,
    adapter~,
    revision=revision_opt,
    pending~,
    conflicts~,
    receipts=view_receipts,
    verified_at=(self.now)(),
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  Ready(status~)
}
