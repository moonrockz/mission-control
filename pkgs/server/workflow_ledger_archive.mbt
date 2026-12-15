// Server-side `App` RPC handlers for `add-workflow-ledger` Group 5:
// explicit completion dispositions, named retention holds, read-only retention
// previews, digest-bound verified archive sealing, verified local compaction
// with trial-rebuild equivalence checks, missing-detail reporting, and
// retained-source restoration (`ARC-1` & `workflow-history/spec.md`).

///|
/// Reads `[workflow_ledger.retention]` from layered workspace configuration in
/// strictly read-only mode. Absent by default (`configured: false`).
async fn App::read_workflow_ledger_retention_config_for(
  self : App,
  ws_root : @core.FolderPath,
) -> @core.WorkspaceWorkflowLedgerRetentionConfig noraise {
  let files = answer(
    @core.read_workspace_layered_config_files(ws_root),
    self.machine,
  )
  @core.parse_workspace_workflow_ledger_retention_config(files[:])
}

///|
fn retention_policy_from_config(
  cfg : @core.WorkspaceWorkflowLedgerRetentionConfig,
) -> @workflow_ledger.RetentionPolicyInput {
  if !cfg.is_configured() {
    @workflow_ledger.RetentionPolicyInput::none()
  } else {
    {
      configured: true,
      allow_archive: cfg.allow_archive,
      allow_local_compaction: cfg.allow_local_compaction,
      allow_withdrawn_without_delivery: cfg.allow_withdrawn_without_delivery,
      min_completed_age_ms: cfg.min_completed_age_ms,
      allowed_scopes: cfg.allowed_scopes,
      allowed_detail_classes: cfg.allowed_detail_classes,
    }
  }
}

///|
async fn WorkflowLedgerService::load_retention_state(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
) -> @workflow_ledger.LedgerRetentionState raise WorkflowLedgerStoreError {
  let events = self.store.val.read_retention_stream(project)
  @workflow_ledger.LedgerRetentionState::fold(project, events[:]) catch {
    err =>
      raise LedgerCorruptEvent(
        stream=@workflow_ledger.project_retention_stream_name,
        sequence=0L,
        reason=err.message(),
      )
  }
}

///|
/// Encodes canonical retained snapshot bytes outside the local eviction set.
/// Stores immutable archive identity metadata plus execution attempts without
/// duplicating self-referential outer `retained_sources`/`summary_digest` fields.
fn encode_retained_snapshot_bytes(
  summary : @app.WireArchiveSummaryRecord,
  attempts : ArrayView[@app.WireArchivedAttemptDetail],
) -> Bytes {
  let payload = Json::object({
    "archive_schema_version": @json.to_json(
      @workflow_ledger.workflow_ledger_archive_schema_version,
    ),
    "archive_id": summary.archive_id.to_json(),
    "project": summary.project.to_json(),
    "subject": summary.subject.to_json(),
    "scope": summary.scope.to_json(),
    "disposition": summary.disposition.to_json(),
    "title": summary.title.to_json(),
    "rationale": summary.rationale.to_json(),
    "covered_prefixes": Json::array(
      summary.covered_prefixes.iter().map(p => p.to_json()).collect(),
    ),
    "attempts": Json::array(attempts.iter().map(a => a.to_json()).collect()),
  })
  @utf8.encode(payload.stringify())
}

///|
fn encode_local_attempts_bytes(
  attempts : ArrayView[@app.WireArchivedAttemptDetail],
) -> Bytes {
  let payload = Json::object({
    "attempts": Json::array(attempts.iter().map(a => a.to_json()).collect()),
  })
  @utf8.encode(payload.stringify())
}

///|
fn decode_attempts_from_json_bytes(
  bytes : Bytes,
) -> Result[ReadOnlyArray[@app.WireArchivedAttemptDetail], String] {
  let text = @utf8.decode_lossy(bytes[:])
  let parsed = @json.parse(text) catch {
    err => return Err("invalid JSON in attempt detail: \{err}")
  }
  guard parsed is Object(obj) && obj.get("attempts") is Some(arr_json) else {
    return Err("missing 'attempts' array in attempt detail payload")
  }
  let items : Array[@app.WireArchivedAttemptDetail] = @json.from_json(arr_json) catch {
    err => return Err("failed to decode attempts: \{err}")
  }
  Ok(ReadOnlyArray::from_array(items))
}

///|
priv struct RetentionEvalContext {
  retention_state : @workflow_ledger.LedgerRetentionState
  policy : @workflow_ledger.RetentionPolicyInput
  bundle : @workflow_ledger.ReportSourceBundle
  pending_batches : ReadOnlyArray[@journal.Batch]
  published_branch : @app.WireJournalBranchName?
  ws_root : @core.FolderPath?
  retained_copies : Map[String, @app.WireRetainedSourceLocator]
  tampered_archives : Map[String, String]
}

///|
/// Loads all retention evaluation inputs in strictly read-only mode.
/// Fails closed on `[workflow_ledger]` or `[workflow_ledger.retention]` config
/// errors, pending-queue I/O errors, or containment/storage errors.
async fn App::load_retention_eval_context(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
  scope : @app.WireReportScope,
) -> Result[RetentionEvalContext, (@app.WireLedgerRefusalCode, String)] noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Err((InvalidInput, reason))
    Ok(_) => ()
  }
  let ws_opt : ResolvedWorkspace? = match
    self.resolve_ledger_workspace(project, workspace) {
    Ok(rw) => Some(rw)
    Err(reason) =>
      if workspace is Some(_) {
        return Err((WorkspaceUnavailable, reason))
      } else {
        None
      }
  }
  let (policy, published_branch, pending_batches) : (
    @workflow_ledger.RetentionPolicyInput,
    @app.WireJournalBranchName?,
    ReadOnlyArray[@journal.Batch],
  ) = match ws_opt {
    Some(ws) => {
      let ret_cfg = self.read_workflow_ledger_retention_config_for(ws.root)
      if !ret_cfg.problems.is_empty() {
        return Err(
          (
            InvalidInput,
            "Invalid [workflow_ledger.retention] configuration: \{ret_cfg.problems[0]}",
          ),
        )
      }
      let wl_cfg = self.read_workflow_ledger_config_for(ws.root)
      if !wl_cfg.problems.is_empty() {
        return Err(
          (
            InvalidInput,
            "Invalid [workflow_ledger] configuration: \{wl_cfg.problems[0]}",
          ),
        )
      }
      let mut p_batches : ReadOnlyArray[@journal.Batch] = []
      let mut pub_branch : @app.WireJournalBranchName? = None
      if wl_cfg.is_configured() && wl_cfg.branch is Some(wb) {
        pub_branch = Some(wb)
        let journal = self.workflow_ledger.git_journal()
        if journal.adapter_available() is Ok(_) {
          let dom_b : @workflow_ledger.JournalBranchName = @workflow_ledger.JournalBranchName(
            wb.to_string(),
          ) catch {
            err => return Err((InvalidInput, err.message()))
          }
          p_batches = journal.pending(repo_dir=ws.root, branch=dom_b) catch {
            err =>
              return Err(
                (
                  StorageFailure,
                  "Failed to read pending Git journal batches on '\{wb.to_string()}': \{err.message()}",
                ),
              )
          }
        }
      }
      (retention_policy_from_config(ret_cfg), pub_branch, p_batches)
    }
    None => (@workflow_ledger.RetentionPolicyInput::none(), None, [])
  }
  let bundle = match self.load_report_source_bundle(project, workspace, scope) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let ret_state : @workflow_ledger.LedgerRetentionState = self.workflow_ledger.load_retention_state(
    project,
  ) catch {
    err => return Err((StorageFailure, err.message()))
  }
  // Verify any existing outside-eviction retained archive snapshots without
  // swallowing storage/containment errors, and record hash mismatches so
  // retention previews surface `RetainedSourceMismatch` explicitly.
  let retained_copies : Map[String, @app.WireRetainedSourceLocator] = Map([])
  let tampered_archives : Map[String, String] = Map([])
  for arc in ret_state.all_archives() {
    if arc.scope != scope {
      continue
    }
    for loc in arc.retained_sources {
      if loc is RetainedArchiveCopy(location~, digest~, verified_at~) {
        let bytes_opt = self.workflow_ledger.store.val.read_retained_archive_snapshot(
          project,
          arc.archive_id,
        ) catch {
          err => return Err((StorageFailure, err.message()))
        }
        match bytes_opt {
          None =>
            tampered_archives[arc.archive_id.to_string()] = "Retained archive snapshot '\{location.to_string()}' is missing on disk."
          Some(bytes) => {
            let actual = @workflow_ledger.compute_bytes_sha256_digest(bytes) catch {
              err => return Err((StorageFailure, err.message()))
            }
            if actual == digest {
              let verified_loc : @app.WireRetainedSourceLocator = RetainedArchiveCopy(
                location~,
                digest~,
                verified_at~,
              )
              retained_copies[arc.archive_id.to_string()] = verified_loc
              retained_copies[arc.subject.key()] = verified_loc
            } else {
              tampered_archives[arc.archive_id.to_string()] = "Retained archive snapshot '\{location.to_string()}' SHA-256 digest mismatch (expected \{digest.to_string()}, actual \{actual.to_string()})."
            }
          }
        }
      }
    }
  }
  Ok({
    retention_state: ret_state,
    policy,
    bundle,
    pending_batches,
    published_branch,
    ws_root: ws_opt.map(w => w.root),
    retained_copies,
    tampered_archives,
  })
}

///|
/// Single-read verification result carrying verified locators alongside the
/// exact verified snapshot bytes and/or verified Git journal history (preventing
/// TOCTOU double-reads during compaction and restoration).
priv struct VerifiedRetainedSources {
  locators : ReadOnlyArray[@app.WireRetainedSourceLocator]
  snapshot_bytes : Bytes?
  snapshot_locator : @app.WireRetainedSourceLocator?
  git_history : @journal.History?
  git_commit_id : @app.WireGitCommitId?
  git_locator : @app.WireRetainedSourceLocator?
}

///|
/// Verifies `summary.summary_digest` and every retained source locator of
/// `summary` byte-for-byte in a single read before local compaction or
/// restoration.
async fn App::verify_retained_sources_for_summary(
  self : App,
  project : @app.ProjectId,
  ws_root : @core.FolderPath?,
  summary : @app.WireArchiveSummaryRecord,
) -> Result[VerifiedRetainedSources, String] noraise {
  match @workflow_ledger.verify_archive_summary_digest(summary) {
    Err(reason) => return Err("UnrecoverableInput: \{reason}")
    Ok(_) => ()
  }
  if summary.retained_sources.is_empty() {
    return Err(
      "UnrecoverableInput: archive '\{summary.archive_id.to_string()}' has no retained source outside the local eviction set.",
    )
  }
  let verified : Array[@app.WireRetainedSourceLocator] = []
  let errors : Array[String] = []
  let mut snap_bytes_opt : Bytes? = None
  let mut snap_loc_opt : @app.WireRetainedSourceLocator? = None
  let sealed_git_batches : Array[@journal.Batch] = []
  let seen_git_batches : Map[String, Unit] = Map([])
  let mut git_commit_opt : @app.WireGitCommitId? = None
  let mut git_loc_opt : @app.WireRetainedSourceLocator? = None
  for loc in summary.retained_sources {
    match loc {
      RetainedArchiveCopy(location~, digest~, ..) => {
        let bytes_res : Result[Bytes?, WorkflowLedgerStoreError] = Ok(
          self.workflow_ledger.store.val.read_retained_archive_snapshot(
            project,
            summary.archive_id,
          ),
        ) catch {
          err => Err(err)
        }
        match bytes_res {
          Err(err) =>
            errors.push(
              "retained archive copy '\{location.to_string()}' unreadable: \{err.message()}",
            )
          Ok(None) =>
            errors.push(
              "retained archive copy '\{location.to_string()}' is missing",
            )
          Ok(Some(bytes)) => {
            let actual_opt = Some(
              @workflow_ledger.compute_bytes_sha256_digest(bytes),
            ) catch {
              _ => None
            }
            if actual_opt == Some(digest) {
              verified.push(loc)
              snap_bytes_opt = Some(bytes)
              snap_loc_opt = Some(loc)
            } else {
              errors.push(
                "retained archive copy '\{location.to_string()}' SHA-256 digest mismatch (expected \{digest.to_string()})",
              )
            }
          }
        }
      }
      GitJournal(branch~, stream_id~, version~, digest~, ..) =>
        match ws_root {
          None =>
            errors.push(
              "workspace unavailable to verify GitJournal retained source on branch '\{branch.to_string()}'",
            )
          Some(root) => {
            let journal = self.workflow_ledger.git_journal()
            match journal.adapter_available() {
              Err(reason) =>
                errors.push(
                  "Git journal adapter unavailable to verify retained source: \{reason}",
                )
              Ok(_) => {
                let dom_b : @workflow_ledger.JournalBranchName? = Some(
                  @workflow_ledger.JournalBranchName(branch.to_string()),
                ) catch {
                  _ => None
                }
                match dom_b {
                  None =>
                    errors.push(
                      "invalid journal branch name '\{branch.to_string()}'",
                    )
                  Some(b) => {
                    let rev_res : Result[
                      JournalRevisionSnapshot,
                      JournalAdapterError,
                    ] = Ok(journal.published(repo_dir=root, branch=b)) catch {
                      err => Err(err)
                    }
                    match rev_res {
                      Err(err) =>
                        errors.push(
                          "failed to read GitJournal branch '\{branch.to_string()}': \{err.message()}",
                        )
                      Ok(rev) => {
                        let sid_opt : @eventing.StreamId? = Some(
                          @eventing.StreamId(stream_id.to_string()),
                        ) catch {
                          _ => None
                        }
                        match sid_opt {
                          None =>
                            errors.push(
                              "invalid stream_id '\{stream_id.to_string()}'",
                            )
                          Some(sid) => {
                            let prefix_batches : Array[@journal.Batch] = []
                            let mut matched = false
                            for entry in rev.history.read(sid) {
                              prefix_batches.push(entry.batch)
                              if entry.tail.version.map(v => v.to_int64()) ==
                                Some(version.to_int64()) &&
                                entry.tail.digest == digest.to_string() {
                                matched = true
                                break
                              }
                            }
                            if matched {
                              verified.push(loc)
                              for batch in prefix_batches {
                                let key = batch.id.as_string()
                                if !seen_git_batches.contains(key) {
                                  seen_git_batches[key] = ()
                                  sealed_git_batches.push(batch)
                                }
                              }
                              git_commit_opt = match rev.commit_id {
                                Some(cid) =>
                                  Some(@app.WireGitCommitId(cid)) catch {
                                    _ => None
                                  }
                                None => None
                              }
                              if git_loc_opt is None {
                                git_loc_opt = Some(loc)
                              }
                            } else {
                              errors.push(
                                "GitJournal stream '\{stream_id.to_string()}' does not contain verified prefix version=\{version.to_int64()} digest=\{digest.to_string()}",
                              )
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
    }
  }
  if verified.is_empty() || !errors.is_empty() {
    return Err(
      "UnrecoverableInput: retained source verification failed: \{errors.join("; ")}",
    )
  }
  let git_hist_opt : @journal.History? = if sealed_git_batches.is_empty() {
    None
  } else {
    let built : Result[@journal.History, @journal.JournalError] = Ok(
      @journal.History::from_committed(sealed_git_batches[:]),
    ) catch {
      err => Err(err)
    }
    match built {
      Ok(h) => Some(h)
      Err(err) =>
        return Err(
          "UnrecoverableInput: failed to reconstruct sealed GitJournal prefix history: \{journal_core_error_to_wire(err).1}",
        )
    }
  }
  Ok({
    locators: ReadOnlyArray::from_array(verified),
    snapshot_bytes: snap_bytes_opt,
    snapshot_locator: snap_loc_opt,
    git_history: git_hist_opt,
    git_commit_id: git_commit_opt,
    git_locator: git_loc_opt,
  })
}

///|
/// Reconstructs archived attempt details strictly from already-verified
/// single-read retained sources (`RetainedArchiveCopy` bytes first, else
/// prefix-sliced `GitJournal` history). Shared by both pre-compaction
/// recoverability verification and post-compaction restoration.
fn recover_attempts_from_verified_sources(
  project : @app.ProjectId,
  summary : @app.WireArchiveSummaryRecord,
  verified : VerifiedRetainedSources,
) -> Result[
  (
    ReadOnlyArray[@app.WireArchivedAttemptDetail],
    @app.WireRetainedSourceLocator,
  ),
  String,
] {
  match (verified.snapshot_bytes, verified.snapshot_locator) {
    (Some(bytes), Some(snap_loc)) =>
      match decode_attempts_from_json_bytes(bytes) {
        Ok(items) => Ok((items, snap_loc))
        Err(reason) => Err(reason)
      }
    _ =>
      match (verified.git_history, verified.git_locator) {
        (Some(gh), Some(git_loc)) => {
          let pub_bundle : @workflow_ledger.ReportSourceBundle = PublishedSources(
            project~,
            journal_configured=true,
            published_commit_id=verified.git_commit_id,
            published_history=Some(gh),
            pending_conflicts=[],
            missing_reason=None,
          )
          let (pub_links_st, _) = @workflow_ledger.fold_links_for_report_sources(
            pub_bundle,
          )
          let items = @workflow_ledger.collect_attempts_for_summary(
            summary, pub_links_st,
          ) catch {
            err => return Err(err.message())
          }
          Ok((items, git_loc))
        }
        _ =>
          Err(
            "No verified retained snapshot or GitJournal history available to recover archive '\{summary.archive_id.to_string()}'.",
          )
      }
  }
}

///|
fn first_blocker_refusal_code(
  blockers : ArrayView[@app.WireRetentionBlocker],
) -> @app.WireLedgerRefusalCode {
  for b in blockers {
    match b {
      NoPolicy(..) => return RetentionPolicyMissing
      NoRetainedSource(..) | RetainedSourceMismatch(..) =>
        return UnrecoverableInput
      TrialRebuildDiverged(..) => return TrialRebuildDiverged
      _ => ()
    }
  }
  RetentionBlocked
}

///|
fn format_blockers_reason(
  blockers : ArrayView[@app.WireRetentionBlocker],
) -> String {
  let parts : Array[String] = []
  for b in blockers {
    match b {
      NoPolicy(reason~) => parts.push("NoPolicy: \{reason}")
      NotCompleted(reason~, ..) => parts.push("NotCompleted: \{reason}")
      OpenChildEffort(reason~, ..) => parts.push("OpenChildEffort: \{reason}")
      LinkedIntentInRefinement(reason~, ..) =>
        parts.push("LinkedIntentInRefinement: \{reason}")
      UnresolvedEvidence(reason~, ..) =>
        parts.push("UnresolvedEvidence: \{reason}")
      UnresolvedConflict(reason~, ..) =>
        parts.push("UnresolvedConflict: \{reason}")
      PendingExport(reason~, ..) => parts.push("PendingExport: \{reason}")
      ActiveHold(reason~, ..) => parts.push("ActiveHold: \{reason}")
      MinimumAgeNotMet(required_age_ms~, actual_age_ms~) =>
        parts.push(
          "MinimumAgeNotMet: required \{required_age_ms}ms, actual \{actual_age_ms}ms",
        )
      NoRetainedSource(reason~) => parts.push("NoRetainedSource: \{reason}")
      RetainedSourceMismatch(reason~) =>
        parts.push("RetainedSourceMismatch: \{reason}")
      TrialRebuildDiverged(report_kind~, reason~) =>
        parts.push("TrialRebuildDiverged(\{report_kind}): \{reason}")
    }
  }
  parts.join("; ")
}

///|
/// Normalizes volatile index backend / timestamp metadata on an active report
/// index snapshot so `verify_compaction_trial_rebuild` compares every semantic
/// report field against a fresh independent portable rebuild.
fn normalized_bundle_from_indexed(
  snap : IndexedReportsSnapshot,
  verified_at : @app.UnixMillis,
) -> @workflow_ledger.MaterializedReportBundle {
  {
    project: snap.handoffs.project,
    scope: snap.handoffs.freshness.scope,
    published_commit_id: snap.handoffs.freshness.published_commit_id,
    stream_progress: snap.handoffs.freshness.stream_progress,
    entities: [],
    links: [],
    identities: [],
    handoffs: {
      ..snap.handoffs,
      freshness: {
        ..snap.handoffs.freshness,
        index_backend: PortableFold,
        verified_at,
      },
    },
    progress: {
      ..snap.progress,
      freshness: {
        ..snap.progress.freshness,
        index_backend: PortableFold,
        verified_at,
      },
    },
    outcomes: {
      ..snap.outcomes,
      freshness: {
        ..snap.outcomes.freshness,
        index_backend: PortableFold,
        verified_at,
      },
    },
    history: {
      ..snap.history,
      freshness: {
        ..snap.history.freshness,
        index_backend: PortableFold,
        verified_at,
      },
    },
  }
}

///|
/// RPC `record_ledger_completion`: records an explicit completion disposition
/// on an existing discovery or effort without archiving or evicting any data.
async fn App::record_ledger_completion(
  self : App,
  request : @app.RecordLedgerCompletionRequest,
) -> @app.LedgerCompletionReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let producer = @workflow_ledger.ProducerRef(request.producer.to_string()) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = @workflow_ledger.Rationale(request.rationale.to_string()) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let reply_ref : Ref[@app.LedgerCompletionReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
      // Verify the subject exists in this project.
      match request.subject {
        Discovery(discovery_id~) => {
          let dom_did = @workflow_ledger.DiscoveryId(discovery_id.to_string()) catch {
            err => {
              reply_ref.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          let evs = self.workflow_ledger.store.val.read_stream(
            request.project,
            dom_did,
          )
          if evs.is_empty() {
            reply_ref.val = Refused(
              code=DiscoveryNotFound,
              reason="Discovery '\{discovery_id.to_string()}' not found in project '\{request.project.to_string()}'.",
            )
            return
          }
        }
        Effort(effort_id~) => {
          let links_st = self.workflow_ledger.load_links_state(request.project)
          let dom_eid = @workflow_ledger.EffortId(effort_id.to_string()) catch {
            err => {
              reply_ref.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          if !links_st.efforts().iter().any(e => e.effort_id() == dom_eid) {
            reply_ref.val = Refused(
              code=DiscoveryNotFound,
              reason="Effort '\{effort_id.to_string()}' not found in project '\{request.project.to_string()}'.",
            )
            return
          }
        }
      }
      let ret_state = self.workflow_ledger.load_retention_state(request.project)
      let now_ts = (self.now)()
      let ev = @workflow_ledger.LedgerRetentionEvent::CompletionRecorded(
        fact_id=self.workflow_ledger.next_fact_id("cmp"),
        subject=request.subject,
        disposition=request.disposition,
        producer~,
        rationale~,
        recorded_at=now_ts,
      )
      let seq = self.workflow_ledger.store.val.append_retention(
        request.project,
        expected_version_of(ret_state.last_sequence()),
        [ev],
      )
      let next_state = ret_state.apply_event(seq, ev) catch {
        err => {
          reply_ref.val = Refused(code=StorageFailure, reason=err.message())
          return
        }
      }
      match next_state.completion_for(request.subject) {
        Some(completion) => reply_ref.val = Recorded(completion~)
        None =>
          reply_ref.val = Refused(
            code=StorageFailure,
            reason="failed to project recorded completion",
          )
      }
    }),
  ) catch {
    err => Err(err)
  }
  match lock_res {
    Err(err) => Refused(code=StorageFailure, reason=err.message())
    Ok(_) => reply_ref.val
  }
}

///|
/// RPC `manage_ledger_retention_hold`: places or releases an explicit named
/// retention hold on a discovery or effort.
async fn App::manage_ledger_retention_hold(
  self : App,
  request : @app.ManageLedgerRetentionHoldRequest,
) -> @app.LedgerRetentionHoldReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let producer = @workflow_ledger.ProducerRef(request.producer.to_string()) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = @workflow_ledger.Rationale(request.rationale.to_string()) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let reply_ref : Ref[@app.LedgerRetentionHoldReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
      let ret_state = self.workflow_ledger.load_retention_state(request.project)
      let now_ts = (self.now)()
      let ev : @workflow_ledger.LedgerRetentionEvent = match request.action {
        Place => {
          if ret_state.hold_by_id(request.hold_id) is Some(existing) &&
            existing.status.is_active() {
            reply_ref.val = Refused(
              code=HoldAlreadyActive,
              reason="Retention hold '\{request.hold_id.to_string()}' is already active on '\{existing.subject.key()}'.",
            )
            return
          }
          RetentionHoldPlaced(
            fact_id=self.workflow_ledger.next_fact_id("hld"),
            hold_id=request.hold_id,
            subject=request.subject,
            producer~,
            rationale~,
            recorded_at=now_ts,
          )
        }
        Release =>
          match ret_state.hold_by_id(request.hold_id) {
            None => {
              reply_ref.val = Refused(
                code=HoldNotFound,
                reason="Retention hold '\{request.hold_id.to_string()}' not found.",
              )
              return
            }
            Some(existing) => {
              if !existing.status.is_active() {
                reply_ref.val = Refused(
                  code=HoldNotFound,
                  reason="Retention hold '\{request.hold_id.to_string()}' is already released.",
                )
                return
              }
              if existing.subject != request.subject {
                reply_ref.val = Refused(
                  code=InvalidInput,
                  reason="Retention hold '\{request.hold_id.to_string()}' belongs to '\{existing.subject.key()}', not '\{request.subject.key()}'.",
                )
                return
              }
              RetentionHoldReleased(
                fact_id=self.workflow_ledger.next_fact_id("rel"),
                hold_id=request.hold_id,
                subject=request.subject,
                producer~,
                rationale~,
                recorded_at=now_ts,
              )
            }
          }
      }
      let seq = self.workflow_ledger.store.val.append_retention(
        request.project,
        expected_version_of(ret_state.last_sequence()),
        [ev],
      )
      let next_state = ret_state.apply_event(seq, ev) catch {
        err => {
          reply_ref.val = Refused(code=StorageFailure, reason=err.message())
          return
        }
      }
      match next_state.hold_by_id(request.hold_id) {
        Some(hold) => reply_ref.val = Recorded(hold~)
        None =>
          reply_ref.val = Refused(
            code=StorageFailure,
            reason="failed to project retention hold",
          )
      }
    }),
  ) catch {
    err => Err(err)
  }
  match lock_res {
    Err(err) => Refused(code=StorageFailure, reason=err.message())
    Ok(_) => reply_ref.val
  }
}

///|
/// RPC `preview_ledger_retention`: strictly read-only evaluation of retention
/// policy, holds, open children, Draft intents, discrepancies, conflicts,
/// pending exports, and compaction eligibility. Changes no data.
async fn App::preview_ledger_retention(
  self : App,
  request : @app.PreviewLedgerRetentionRequest,
) -> @app.LedgerRetentionPreviewReply noraise {
  let ctx = match
    self.load_retention_eval_context(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(c) => c
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let now_ts = (self.now)()
  let preview = @workflow_ledger.evaluate_retention_preview(
    ctx.bundle,
    retention_state=ctx.retention_state,
    policy=ctx.policy,
    scope=request.scope,
    detail_class=request.detail_class,
    filter_subject=request.subject,
    pending_batches=ctx.pending_batches[:],
    published_branch=ctx.published_branch,
    retained_copies=ctx.retained_copies,
    tampered_archives=ctx.tampered_archives,
    evaluated_at=now_ts,
  ) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  Ready(preview~)
}

///|
/// Pure synchronous candidate resolution for `confirm_ledger_archive`.
/// Keeps the `async` lock handler small and avoids carrying large preview
/// structures across suspension points.
fn resolve_archive_confirmation_candidate(
  ctx : RetentionEvalContext,
  request : @app.ConfirmLedgerArchiveRequest,
  now_ts : @app.UnixMillis,
) -> Result[
  (@app.WireArchiveSummaryRecord, ReadOnlyArray[@app.WireArchivedAttemptDetail]),
  (@app.WireLedgerRefusalCode, String),
] {
  if ctx.retention_state.archive_for_subject(
      request.subject,
      scope=request.scope,
    )
    is Some(ex) {
    return Err(
      (
        ArchiveAlreadyExists,
        "Subject '\{request.subject.key()}' is already archived in scope '\{request.scope.label()}' as '\{ex.archive_id.to_string()}'.",
      ),
    )
  }
  // Find the EXACT candidate whose `preview_digest == request.expected_digest`
  // across the detail classes and bind eligibility strictly to THAT matched
  // candidate (so a Blocked preview digest can never bypass policy via
  // another detail class, and a LocalAttemptDetail-only policy works).
  let mut matched_cand : @app.WireRetentionCandidatePreview? = None
  let mut default_digest : @app.WirePreviewDigest? = None
  for
    cls in [
      @app.WireRetentionDetailClass::SummaryOnly,
      @app.WireRetentionDetailClass::LocalAttemptDetail,
      @app.WireRetentionDetailClass::LocalDetailMirror,
    ] {
    let prev = @workflow_ledger.evaluate_retention_preview(
      ctx.bundle,
      retention_state=ctx.retention_state,
      policy=ctx.policy,
      scope=request.scope,
      detail_class=cls,
      filter_subject=Some(request.subject),
      pending_batches=ctx.pending_batches[:],
      published_branch=ctx.published_branch,
      retained_copies=ctx.retained_copies,
      tampered_archives=ctx.tampered_archives,
      evaluated_at=now_ts,
    ) catch {
      err => return Err((InvalidInput, err.message()))
    }
    if prev.candidates.is_empty() {
      return Err(
        (
          DiscoveryNotFound,
          "Subject '\{request.subject.key()}' not found in scope '\{request.scope.label()}'.",
        ),
      )
    }
    let c = prev.candidates[0]
    if cls is SummaryOnly {
      default_digest = Some(c.preview_digest)
    }
    if c.preview_digest == request.expected_digest {
      matched_cand = Some(c)
      break
    }
  }
  guard matched_cand is Some(cand) else {
    let cur_dig = match default_digest {
      Some(d) => d.to_string()
      None => "<none>"
    }
    return Err(
      (
        SelectionDigestMismatch,
        "Retention preview digest mismatch: expected \{request.expected_digest.to_string()}, current \{cur_dig}. Re-run `ledger archive preview`.",
      ),
    )
  }
  let summary = match cand.eligibility {
    Eligible(proposed_summary~) => proposed_summary
    Blocked(blockers~) =>
      return Err(
        (
          first_blocker_refusal_code(blockers[:]),
          format_blockers_reason(blockers[:]),
        ),
      )
  }
  // Derive attempt detail strictly from the scope-matched source bundle
  // (Private uses local `g_links`; Published uses ONLY verified `wf/links`,
  // never leaking private local observations into Published archives!).
  let (scoped_links_state, _) = @workflow_ledger.fold_links_for_report_sources(
    ctx.bundle,
  )
  let attempts = @workflow_ledger.collect_attempts_for_summary(
    summary, scoped_links_state,
  ) catch {
    err => return Err((InvalidInput, err.message()))
  }
  Ok((summary, attempts))
}

///|
/// Recomputes the archive summary digest after binding an outside-eviction
/// retained snapshot copy. Pure synchronous helper.
fn reseal_archive_summary_with_snapshot(
  summary : @app.WireArchiveSummaryRecord,
  rel_loc : String,
  snap_bytes : Bytes,
  verified_at : @app.UnixMillis,
) -> Result[@app.WireArchiveSummaryRecord, String] {
  let snap_digest = @workflow_ledger.compute_bytes_sha256_digest(snap_bytes) catch {
    err => return Err(err.message())
  }
  let loc_ref = @app.WireSourceRef(rel_loc) catch {
    err => return Err(err.message())
  }
  let sources_arr = summary.retained_sources.iter().collect()
  sources_arr.push(
    RetainedArchiveCopy(location=loc_ref, digest=snap_digest, verified_at~),
  )
  let new_retained = ReadOnlyArray::from_array(sources_arr)
  let new_digest = @workflow_ledger.compute_archive_summary_digest(
    archive_id=summary.archive_id,
    project=summary.project,
    subject=summary.subject,
    scope=summary.scope,
    disposition=summary.disposition,
    title=summary.title,
    rationale=summary.rationale,
    source_refs=summary.source_refs[:],
    revision_links=summary.revision_links[:],
    workflow_digests=summary.workflow_digests[:],
    evidence_refs=summary.evidence_refs[:],
    decision_fact_ids=summary.decision_fact_ids[:],
    distinct_pull_requests=summary.distinct_pull_requests[:],
    distinct_runs=summary.distinct_runs[:],
    distinct_work_items=summary.distinct_work_items[:],
    distinct_releases=summary.distinct_releases[:],
    outcomes=summary.outcomes[:],
    missing_evidence=summary.missing_evidence[:],
    covered_prefixes=summary.covered_prefixes[:],
    projection_schema_version=summary.projection_schema_version,
    retained_sources=new_retained[:],
  ) catch {
    err => return Err(err.message())
  }
  Ok({ ..summary, retained_sources: new_retained, summary_digest: new_digest, })
}

///|
/// Best-effort cleanup of uncommitted local detail and retained snapshot files
/// when archive confirmation fails before committing `WorkArchived`.
async fn App::cleanup_uncommitted_archive_files(
  self : App,
  project : @app.ProjectId,
  archive_id : @app.WireArchiveId,
  wrote_snapshot : Bool,
) -> Unit noraise {
  ignore(
    self.workflow_ledger.store.val.remove_local_attempt_detail(
      project, archive_id,
    ) catch {
      _ => None
    },
  )
  if wrote_snapshot {
    self.workflow_ledger.store.val.discard_uncommitted_retained_snapshot(
      project, archive_id,
    ) catch {
      _ => ()
    }
  }
}

///|
/// Persists an immutable verified retained snapshot outside the local eviction
/// set and binds its SHA-256 digest into the summary.
async fn App::persist_retained_archive_snapshot(
  self : App,
  project : @app.ProjectId,
  summary : @app.WireArchiveSummaryRecord,
  attempts : ArrayView[@app.WireArchivedAttemptDetail],
  now_ts : @app.UnixMillis,
) -> Result[@app.WireArchiveSummaryRecord, String] raise WorkflowLedgerStoreError {
  let snap_bytes = encode_retained_snapshot_bytes(summary, attempts)
  let rel_loc = self.workflow_ledger.store.val.save_retained_archive_snapshot(
    project,
    summary.archive_id,
    snap_bytes,
  )
  match
    reseal_archive_summary_with_snapshot(summary, rel_loc, snap_bytes, now_ts) {
    Ok(updated) => Ok(updated)
    Err(reason) => {
      self.cleanup_uncommitted_archive_files(project, summary.archive_id, true)
      Err(reason)
    }
  }
}

///|
/// Appends the `WorkArchived` retention event, cleaning up uncommitted files
/// if the append fails so no orphans remain on disk.
async fn App::append_archive_event_or_cleanup(
  self : App,
  project : @app.ProjectId,
  retention_seq : Int64,
  summary : @app.WireArchiveSummaryRecord,
  wrote_snapshot : Bool,
) -> @app.LedgerArchiveConfirmReply raise WorkflowLedgerStoreError {
  let ev = @workflow_ledger.LedgerRetentionEvent::WorkArchived(
    fact_id=self.workflow_ledger.next_fact_id("arc"),
    summary~,
  )
  let append_res : Result[Int64, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.append_retention(
      project,
      expected_version_of(retention_seq),
      [ev],
    ),
  ) catch {
    err => Err(err)
  }
  match append_res {
    Err(err) => {
      self.cleanup_uncommitted_archive_files(
        project,
        summary.archive_id,
        wrote_snapshot,
      )
      raise err
    }
    Ok(_) => Archived(summary~)
  }
}

///|
/// Locked body of `confirm_ledger_archive`, kept small for predictable
/// native codegen on all target architectures.
async fn App::confirm_ledger_archive_locked(
  self : App,
  request : @app.ConfirmLedgerArchiveRequest,
) -> @app.LedgerArchiveConfirmReply raise WorkflowLedgerStoreError {
  let ctx = match
    self.load_retention_eval_context(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(c) => c
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let retention_seq = ctx.retention_state.last_sequence()
  let now_ts = (self.now)()
  let (summary, attempts) = match
    resolve_archive_confirmation_candidate(ctx, request, now_ts) {
    Ok(pair) => pair
    Err((code, reason)) => return Refused(code~, reason~)
  }
  // Materialize recoverable local attempt detail file for this archive.
  let _ = self.workflow_ledger.store.val.write_local_attempt_detail(
    request.project,
    summary.archive_id,
    encode_local_attempts_bytes(attempts[:]),
  )
  // When explicitly requested, write an immutable verified retained snapshot
  // outside the local eviction set and bind its SHA-256 digest into the summary.
  let final_summary = if request.retain_snapshot {
    match
      self.persist_retained_archive_snapshot(
        request.project,
        summary,
        attempts[:],
        now_ts,
      ) {
      Ok(updated) => updated
      Err(reason) => return Refused(code=StorageFailure, reason~)
    }
  } else {
    summary
  }
  self.append_archive_event_or_cleanup(
    request.project,
    retention_seq,
    final_summary,
    request.retain_snapshot,
  )
}

///|
/// RPC `confirm_ledger_archive`: digest-bound confirmation sealing an immutable
/// versioned `WireArchiveSummaryRecord` into `g_retention` and optionally
/// persisting an outside-eviction verified retained snapshot (`ARC-1`).
async fn App::confirm_ledger_archive(
  self : App,
  request : @app.ConfirmLedgerArchiveRequest,
) -> @app.LedgerArchiveConfirmReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let reply_ref : Ref[@app.LedgerArchiveConfirmReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
      reply_ref.val = self.confirm_ledger_archive_locked(request)
    }),
  ) catch {
    err => Err(err)
  }
  match lock_res {
    Err(err) => Refused(code=StorageFailure, reason=err.message())
    Ok(_) => reply_ref.val
  }
}

///|
/// Validates archive existence, scope, and non-compacted status before
/// verifying retained sources. Pure synchronous helper.
fn resolve_compaction_target_summary(
  ctx : RetentionEvalContext,
  request : @app.CompactLedgerDetailRequest,
) -> Result[@app.WireArchiveSummaryRecord, (@app.WireLedgerRefusalCode, String)] {
  let summary = match ctx.retention_state.archive_by_id(request.archive_id) {
    Some(s) => s
    None =>
      return Err(
        (
          ArchiveNotFound,
          "Archive '\{request.archive_id.to_string()}' not found in project '\{request.project.to_string()}'.",
        ),
      )
  }
  if summary.scope != request.scope {
    return Err(
      (
        InvalidInput,
        "Archive '\{request.archive_id.to_string()}' belongs to scope '\{summary.scope.label()}', not '\{request.scope.label()}'.",
      ),
    )
  }
  if ctx.retention_state.is_locally_compacted(request.archive_id) {
    return Err(
      (
        RetentionBlocked,
        "Archive '\{request.archive_id.to_string()}' is already LocallyCompacted.",
      ),
    )
  }
  Ok(summary)
}

///|
/// Validates verified snapshot payload readability, preview digest match, and
/// compaction policy eligibility under lock. Pure synchronous helper.
fn validate_compaction_eligibility(
  ctx : RetentionEvalContext,
  request : @app.CompactLedgerDetailRequest,
  summary : @app.WireArchiveSummaryRecord,
  verified : VerifiedRetainedSources,
  now_ts : @app.UnixMillis,
) -> Result[Unit, (@app.WireLedgerRefusalCode, String)] {
  if verified.snapshot_bytes is Some(snap_bytes) {
    if decode_attempts_from_json_bytes(snap_bytes) is Err(reason) {
      return Err(
        (
          UnrecoverableInput,
          "Retained archive snapshot payload is corrupt: \{reason}",
        ),
      )
    }
  }
  let preview = @workflow_ledger.evaluate_retention_preview(
    ctx.bundle,
    retention_state=ctx.retention_state,
    policy=ctx.policy,
    scope=request.scope,
    detail_class=request.detail_class,
    filter_subject=Some(summary.subject),
    pending_batches=ctx.pending_batches[:],
    published_branch=ctx.published_branch,
    retained_copies=ctx.retained_copies,
    tampered_archives=ctx.tampered_archives,
    evaluated_at=now_ts,
  ) catch {
    err => return Err((InvalidInput, err.message()))
  }
  guard preview.candidates.length() == 1 else {
    return Err(
      (
        ArchiveNotFound,
        "Subject '\{summary.subject.key()}' not found in scope '\{request.scope.label()}'.",
      ),
    )
  }
  let cand = preview.candidates[0]
  if cand.preview_digest != request.expected_digest {
    return Err(
      (
        SelectionDigestMismatch,
        "Compaction preview digest mismatch: expected \{request.expected_digest.to_string()}, current \{cand.preview_digest.to_string()}. Re-run `ledger archive preview`.",
      ),
    )
  }
  match cand.compaction {
    Eligible => Ok(())
    Blocked(blockers~) =>
      Err(
        (
          first_blocker_refusal_code(blockers[:]),
          format_blockers_reason(blockers[:]),
        ),
      )
  }
}

///|
/// Runs the 4-report trial rebuild equivalence check and verifies that every
/// locally stored attempt is recoverable strictly from verified retained
/// sources before evicting local detail. Pure synchronous helper.
fn verify_compaction_trial_and_attempts(
  bundle : @workflow_ledger.ReportSourceBundle,
  pre_indexed : IndexedReportsSnapshot,
  summary : @app.WireArchiveSummaryRecord,
  verified : VerifiedRetainedSources,
  existing_bytes : Bytes,
  project : @app.ProjectId,
  now_ts : @app.UnixMillis,
  tamper_hook : ((@workflow_ledger.MaterializedReportBundle) -> @workflow_ledger.MaterializedReportBundle)?,
) -> Result[Unit, (@app.WireLedgerRefusalCode, String)] {
  let pre_mat = normalized_bundle_from_indexed(pre_indexed, now_ts)
  let raw_trial = @workflow_ledger.materialize_report_index_bundle(
    bundle,
    index_backend=PortableFold,
    verified_at=now_ts,
  ) catch {
    err => return Err((StorageFailure, err.message()))
  }
  let trial_mat = match tamper_hook {
    Some(hook) => hook(raw_trial)
    None => raw_trial
  }
  match
    @workflow_ledger.verify_compaction_trial_rebuild(
      pre=pre_mat,
      trial=trial_mat,
      summary~,
    ) {
    Err((report_kind, reason)) =>
      return Err(
        (
          TrialRebuildDiverged,
          "TrialRebuildDiverged(\{report_kind}): \{reason}. Local detail preserved intact.",
        ),
      )
    Ok(_) => ()
  }
  let existing_attempts = match
    decode_attempts_from_json_bytes(existing_bytes) {
    Ok(items) => items
    Err(reason) => return Err((UnrecoverableInput, reason))
  }
  let (recoverable_attempts, _) = match
    recover_attempts_from_verified_sources(project, summary, verified) {
    Ok(pair) => pair
    Err(reason) => return Err((UnrecoverableInput, reason))
  }
  if recoverable_attempts != existing_attempts {
    return Err(
      (
        UnrecoverableInput,
        "Retained sources do not cover all locally stored attempts for archive '\{summary.archive_id.to_string()}' (retained recovers \{recoverable_attempts.length()}, local detail has \{existing_attempts.length()}). Retain a verified snapshot copy before compacting.",
      ),
    )
  }
  Ok(())
}

///|
/// Evicts recoverable local attempt detail, appends `LocalDetailCompacted`
/// (rolling back the file if the append fails), and refreshes the report index.
async fn App::evict_and_record_compaction(
  self : App,
  project : @app.ProjectId,
  retention_seq : Int64,
  summary : @app.WireArchiveSummaryRecord,
  detail_class : @app.WireRetentionDetailClass,
  verified_locators : ReadOnlyArray[@app.WireRetainedSourceLocator],
  existing_bytes : Bytes,
  bundle : @workflow_ledger.ReportSourceBundle,
  now_ts : @app.UnixMillis,
) -> @app.LedgerCompactionReply raise WorkflowLedgerStoreError {
  let removed_path_opt = self.workflow_ledger.store.val.remove_local_attempt_detail(
    project,
    summary.archive_id,
  )
  guard removed_path_opt is Some(removed_path) else {
    return Refused(
      code=RetentionBlocked,
      reason="No local attempt detail file exists to compact for archive '\{summary.archive_id.to_string()}'.",
    )
  }
  let removed_items : ReadOnlyArray[String] = [removed_path]
  let ev = @workflow_ledger.LedgerRetentionEvent::LocalDetailCompacted(
    fact_id=self.workflow_ledger.next_fact_id("cmp"),
    archive_id=summary.archive_id,
    subject=summary.subject,
    detail_class~,
    removed_items~,
    verified_sources=verified_locators,
    compacted_at=now_ts,
  )
  let append_res : Result[Int64, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.append_retention(
      project,
      expected_version_of(retention_seq),
      [ev],
    ),
  ) catch {
    err => Err(err)
  }
  match append_res {
    Err(err) => {
      // Restore local detail bytes cleanly so crash/I/O error never splits state.
      ignore(
        self.workflow_ledger.store.val.write_local_attempt_detail(
          project,
          summary.archive_id,
          existing_bytes,
        ) catch {
          _ => ""
        },
      )
      raise err
    }
    Ok(_) => ()
  }
  // Refresh local report index cleanly after compaction (propagating errors).
  let _ = self.workflow_ledger
    .report_index()
    .load_or_refresh(bundle, verified_at=now_ts) catch {
      err => return Refused(code=StorageFailure, reason=err.message())
    }
  let report = @workflow_ledger.build_compaction_scope_report(
    project~,
    archive_id=summary.archive_id,
    subject=summary.subject,
    detail_class~,
    local_detail_removed=removed_items,
    retained_sources_verified=verified_locators,
    compacted_at=now_ts,
  )
  Compacted(report~)
}

///|
/// Locked body of `compact_ledger_detail`, kept small for predictable native
/// codegen on all target architectures.
async fn App::compact_ledger_detail_locked(
  self : App,
  request : @app.CompactLedgerDetailRequest,
) -> @app.LedgerCompactionReply raise WorkflowLedgerStoreError {
  let ctx = match
    self.load_retention_eval_context(
      request.project,
      request.workspace,
      request.scope,
    ) {
    Ok(c) => c
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let summary = match resolve_compaction_target_summary(ctx, request) {
    Ok(s) => s
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let now_ts = (self.now)()
  let verified = match
    self.verify_retained_sources_for_summary(
      request.project,
      ctx.ws_root,
      summary,
    ) {
    Ok(v) => v
    Err(reason) => return Refused(code=UnrecoverableInput, reason~)
  }
  match
    validate_compaction_eligibility(ctx, request, summary, verified, now_ts) {
    Ok(_) => ()
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let pre_indexed = self.workflow_ledger
    .report_index()
    .load_or_refresh(ctx.bundle, verified_at=now_ts) catch {
      err => return Refused(code=StorageFailure, reason=err.message())
    }
  let backup_bytes = self.workflow_ledger.store.val.read_local_attempt_detail(
    request.project,
    summary.archive_id,
  )
  guard backup_bytes is Some(existing_bytes) else {
    return Refused(
      code=RetentionBlocked,
      reason="No local attempt detail file exists to compact for archive '\{summary.archive_id.to_string()}'.",
    )
  }
  match
    verify_compaction_trial_and_attempts(
      ctx.bundle,
      pre_indexed,
      summary,
      verified,
      existing_bytes,
      request.project,
      now_ts,
      self.workflow_ledger.tamper_compaction_trial_hook.val,
    ) {
    Ok(_) => ()
    Err((code, reason)) => return Refused(code~, reason~)
  }
  if self.workflow_ledger.before_compaction_commit_hook.val is Some(hook) {
    hook()
  }
  self.evict_and_record_compaction(
    request.project,
    ctx.retention_state.last_sequence(),
    summary,
    request.detail_class,
    verified.locators,
    existing_bytes,
    ctx.bundle,
    now_ts,
  )
}

///|
/// RPC `compact_ledger_detail`: verifies policy, holds, retained sources, and
/// full 4-report trial rebuild equivalence (comparing the active report index
/// against an independent fresh portable rebuild from verified sources) under
/// project lock before compacting recoverable local detail (`ARC-1` &
/// `Retention limits`).
async fn App::compact_ledger_detail(
  self : App,
  request : @app.CompactLedgerDetailRequest,
) -> @app.LedgerCompactionReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let reply_ref : Ref[@app.LedgerCompactionReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
      reply_ref.val = self.compact_ledger_detail_locked(request)
    }),
  ) catch {
    err => Err(err)
  }
  match lock_res {
    Err(err) => Refused(code=StorageFailure, reason=err.message())
    Ok(_) => reply_ref.val
  }
}

///|
/// RPC `show_ledger_archive_detail`: strictly read-only inspection of sealed
/// archive summaries, scope-isolated late-correction overlays, and granular
/// attempt-detail availability (`Missing detail` & `Late observation`).
async fn App::show_ledger_archive_detail(
  self : App,
  request : @app.ShowLedgerArchiveDetailRequest,
) -> @app.LedgerArchiveDetailReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let ret_state = self.workflow_ledger.load_retention_state(request.project) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let matched : Array[@app.WireArchiveSummaryRecord] = []
  for arc in ret_state.all_archives() {
    if request.archive_id is Some(aid) && arc.archive_id != aid {
      continue
    }
    if request.subject is Some(sub) && arc.subject != sub {
      continue
    }
    matched.push(arc)
  }
  if matched.is_empty() &&
    (request.archive_id is Some(_) || request.subject is Some(_)) {
    return Refused(
      code=ArchiveNotFound,
      reason="No matching sealed archive found in project '\{request.project.to_string()}'.",
    )
  }
  // Load Private and Published link streams lazily and strictly isolated by scope!
  let mut priv_links_opt : (
    @workflow_ledger.LedgerLinkState,
    ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
  )? = None
  let mut pub_links_opt : (
    @workflow_ledger.LedgerLinkState,
    ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
  )? = None
  let out : Array[@app.WireArchiveDetailView] = []
  for arc in matched {
    let (links_state, link_events) = match arc.scope {
      Private =>
        match priv_links_opt {
          Some(pair) => pair
          None => {
            let raw = self.workflow_ledger.store.val.read_links_stream(
              request.project,
            ) catch {
              err => return Refused(code=StorageFailure, reason=err.message())
            }
            let mut st = @workflow_ledger.LedgerLinkState::initial(
              request.project,
            )
            for sev in raw {
              st = st.apply_event(sev.sequence(), sev.event())
            }
            let pair = (st, raw)
            priv_links_opt = Some(pair)
            pair
          }
        }
      Published =>
        match pub_links_opt {
          Some(pair) => pair
          None => {
            let pub_bundle = match
              self.load_report_source_bundle(request.project, None, Published) {
              Ok(b) => b
              Err((code, reason)) => return Refused(code~, reason~)
            }
            let pair = @workflow_ledger.fold_links_for_report_sources(
              pub_bundle,
            )
            pub_links_opt = Some(pair)
            pair
          }
        }
    }
    let compacted = ret_state.is_locally_compacted(arc.archive_id)
    let display_summary : @app.WireArchiveSummaryRecord = if compacted {
      { ..arc, stage: LocallyCompacted, }
    } else {
      arc
    }
    let late = @workflow_ledger.collect_late_corrections_for_summary(
      arc,
      link_events[:],
    ) catch {
      err => return Refused(code=StorageFailure, reason=err.message())
    }
    let availability : @app.WireArchiveDetailAvailability = if !request.include_attempts {
      NotRequested
    } else if compacted {
      DetailUnavailable(
        reason="Local attempt detail was compacted; restore from a verified retained source via `ledger archive restore` to inspect individual attempts.",
        archive_id=arc.archive_id,
        summary_digest=arc.summary_digest,
        retained_sources=arc.retained_sources,
      )
    } else {
      let cached_opt = self.workflow_ledger.store.val.read_local_attempt_detail(
        request.project,
        arc.archive_id,
      ) catch {
        err => return Refused(code=StorageFailure, reason=err.message())
      }
      let attempts : ReadOnlyArray[@app.WireArchivedAttemptDetail] = match
        cached_opt {
        Some(bytes) =>
          match decode_attempts_from_json_bytes(bytes) {
            Ok(items) => items
            Err(reason) =>
              return Refused(
                code=StorageFailure,
                reason="Corrupt local attempt detail for archive '\{arc.archive_id.to_string()}': \{reason}",
              )
          }
        None =>
          @workflow_ledger.collect_attempts_for_summary(arc, links_state) catch {
            err => return Refused(code=StorageFailure, reason=err.message())
          }
      }
      Available(attempts~)
    }
    out.push({
      summary: display_summary,
      late_corrections: late,
      detail_availability: availability,
    })
  }
  Ready(archives=ReadOnlyArray::from_array(out))
}

///|
/// RPC `restore_ledger_detail`: verifies summary_digest and retained source
/// digest byte-for-byte in a single read and restores locally compacted attempt
/// detail strictly from the verified source (`Missing detail`).
async fn App::restore_ledger_detail(
  self : App,
  request : @app.RestoreLedgerDetailRequest,
) -> @app.LedgerDetailRestorationReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let reply_ref : Ref[@app.LedgerDetailRestorationReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = Ok(
    self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
      let ret_state = self.workflow_ledger.load_retention_state(request.project)
      let summary = match ret_state.archive_by_id(request.archive_id) {
        Some(s) => s
        None => {
          reply_ref.val = Refused(
            code=ArchiveNotFound,
            reason="Archive '\{request.archive_id.to_string()}' not found in project '\{request.project.to_string()}'.",
          )
          return
        }
      }
      let ws_root : @core.FolderPath? = match
        self.resolve_ledger_workspace(request.project, request.workspace) {
        Ok(rw) => Some(rw.root)
        Err(reason) =>
          if request.workspace is Some(_) {
            reply_ref.val = Refused(code=WorkspaceUnavailable, reason~)
            return
          } else {
            None
          }
      }
      let verified = match
        self.verify_retained_sources_for_summary(
          request.project,
          ws_root,
          summary,
        ) {
        Ok(v) => v
        Err(reason) => {
          reply_ref.val = Refused(code=UnrecoverableInput, reason~)
          return
        }
      }
      // Recover attempts strictly from the already-verified single-read source:
      // 1. Verified RetainedArchiveCopy bytes (no second disk read / no TOCTOU).
      // 2. Verified prefix-sliced GitJournal history (NEVER unverified local g_links).
      let (restored_attempts, primary_source) = match
        recover_attempts_from_verified_sources(
          request.project,
          summary,
          verified,
        ) {
        Ok(pair) => pair
        Err(reason) => {
          reply_ref.val = Refused(code=UnrecoverableInput, reason~)
          return
        }
      }
      let _ = self.workflow_ledger.store.val.write_local_attempt_detail(
        request.project,
        summary.archive_id,
        encode_local_attempts_bytes(restored_attempts[:]),
      )
      let now_ts = (self.now)()
      let ev = @workflow_ledger.LedgerRetentionEvent::LocalDetailRestored(
        fact_id=self.workflow_ledger.next_fact_id("rest"),
        archive_id=summary.archive_id,
        subject=summary.subject,
        restored_attempts_count=restored_attempts.length(),
        verified_source=primary_source,
        restored_at=now_ts,
      )
      let _ = self.workflow_ledger.store.val.append_retention(
        request.project,
        expected_version_of(ret_state.last_sequence()),
        [ev],
      )
      reply_ref.val = Restored(restoration={
        project: request.project,
        archive_id: summary.archive_id,
        subject: summary.subject,
        restored_attempts_count: restored_attempts.length(),
        verified_source: primary_source,
        restored_at: now_ts,
      })
    }),
  ) catch {
    err => Err(err)
  }
  match lock_res {
    Err(err) => Refused(code=StorageFailure, reason=err.message())
    Ok(_) => reply_ref.val
  }
}
