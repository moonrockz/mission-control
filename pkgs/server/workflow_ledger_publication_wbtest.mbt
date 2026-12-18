// Server whitebox tests for `add-workflow-ledger` Group 3 Task 3.1:
// local-only disabled journal, unsupported target adapter with zero fallback
// writes, and read-only status inspection. Runs on both native and wasm.

///|
async test "disabled workflow ledger journal keeps local-only reads working and refuses publication with zero writes" {
  with_server(async fn(place, running) {
    let proj_dir = below(place.folder, "local-only-proj")
    @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
    let proj_id = running.call(@app.add_project, {
        path: proj_dir,
        title: None,
        caption: None,
      }).project.id
    let disc_id = @app.WireDiscoveryId("offline-search")
    let _ = running.call(@app.record_ledger_discovery, {
      project: proj_id,
      discovery_id: disc_id,
      title: @app.WireDiscoveryTitle("Offline Search"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("notes/offline-search.md"),
      rationale: @app.WireRationale("Local-only exploration"),
    })
    let show_res = running.call(@app.show_ledger_discovery, {
      project: proj_id,
      discovery_id: disc_id,
    })
    let status_res = running.call(@app.show_ledger_publication_status, {
      project: proj_id,
      workspace: None,
    })
    let preview_res = running.call(@app.preview_ledger_publication, {
      project: proj_id,
      workspace: None,
      selection: AllEligible,
    })
    let confirm_res = running.call(@app.confirm_ledger_publication, {
      project: proj_id,
      workspace: None,
      branch: @app.WireJournalBranchName::default_branch(),
      selection: AllEligible,
      expected_digest: @app.WirePreviewDigest("sha256:" + "0".repeat(64)),
      queue_only: false,
      attempts: None,
    })
    let sync_res = running.call(@app.sync_ledger_publication, {
      project: proj_id,
      workspace: None,
      attempts: None,
    })
    let git_dir_created = @fs.exists(below(proj_dir, ".git"))
    @expect.expect_all(s => {
      s
      .expect(
        match show_res {
          Ready(detail~) =>
            !detail.freshness.journal_configured &&
            detail.freshness.publication_state == LocalOnly
          _ => false
        },
      )
      .to_be_true()
      s
      .expect(
        match status_res {
          Ready(status~) =>
            !status.journal_configured() &&
            status.branch() is None &&
            status.publication_state == LocalOnly &&
            status.receipts.is_empty()
          _ => false
        },
      )
      .to_be_true()
      s
      .expect(preview_res is Refused(code=JournalNotConfigured, ..))
      .to_be_true()
      s
      .expect(confirm_res is Refused(code=JournalNotConfigured, ..))
      .to_be_true()
      s.expect(sync_res is Refused(code=JournalNotConfigured, ..)).to_be_true()
      s.expect(git_dir_created).to_be_false()
    })
  })
}

///|
async test "unsupported Git journal target refuses publication commands with AdapterUnavailable and performs zero fallback writes" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let fixed_now = @app.UnixMillis(1_765_700_000_000L)
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        workflow_ledger_git_journal=UnsupportedGitJournalAdapter(target="wasm"),
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let proj_dir = below(place.folder, "unsupported-target-proj")
      @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
        create_mode=CreateOrTruncate,
      )
      let added = app.add_project({
        path: proj_dir,
        title: None,
        caption: None,
      })
      let proj_id = added.project.id
      let disc_id = @app.WireDiscoveryId("offline-search")
      let _ = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: disc_id,
        title: @app.WireDiscoveryTitle("Offline Search"),
        producer: @app.WireProducerRef("researcher:maya"),
        source_ref: @app.WireSourceRef("notes/offline-search.md"),
        rationale: @app.WireRationale("Check unsupported target"),
      })
      let preview_res = app.preview_ledger_publication({
        project: proj_id,
        workspace: None,
        selection: AllEligible,
      })
      let confirm_res = app.confirm_ledger_publication({
        project: proj_id,
        workspace: None,
        branch: @app.WireJournalBranchName::default_branch(),
        selection: AllEligible,
        expected_digest: @app.WirePreviewDigest("sha256:" + "a".repeat(64)),
        queue_only: true,
        attempts: None,
      })
      let sync_res = app.sync_ledger_publication({
        project: proj_id,
        workspace: None,
        attempts: None,
      })
      let status_res = app.show_ledger_publication_status({
        project: proj_id,
        workspace: None,
      })
      let show_res = app.show_ledger_discovery({
        project: proj_id,
        discovery_id: disc_id,
      })
      let receipts_written = app.workflow_ledger.store.val.read_export_receipts(
        proj_id,
      )
      let git_created = @fs.exists(below(proj_dir, ".git"))
      app.workflow_ledger.close()
      @expect.expect_all(s => {
        s
        .expect(preview_res is Refused(code=AdapterUnavailable, ..))
        .to_be_true()
        s
        .expect(confirm_res is Refused(code=AdapterUnavailable, ..))
        .to_be_true()
        s.expect(sync_res is Refused(code=AdapterUnavailable, ..)).to_be_true()
        s
        .expect(
          match status_res {
            Ready(status~) =>
              status.journal_configured() &&
              !status.adapter_available() &&
              status.adapter_unavailable_reason() is Some(_) &&
              status.publication_state == LocalOnly
            _ => false
          },
        )
        .to_be_true()
        s.expect(show_res is Ready(..)).to_be_true()
        s.expect(receipts_written.is_empty()).to_be_true()
        s.expect(git_created).to_be_false()
      })
    })
  })
}

///|
priv struct FailSecondAppendJournal {
  appends : Ref[Int32]
  queued : Array[@journal.Batch]
}

///|
impl WorkflowLedgerGitJournal for FailSecondAppendJournal with fn adapter_available(
  _self,
) {
  Ok(())
}

///|
impl WorkflowLedgerGitJournal for FailSecondAppendJournal with fn published(
  _self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  let empty = @journal.History::from_committed([]) catch {
    _ => abort("empty history")
  }
  {
    commit_id: None,
    history: empty,
    archive_count: 0,
    archive_bytes: 0,
    largest_archive_bytes: 0,
    archive_ids: [],
  }
}

///|
impl WorkflowLedgerGitJournal for FailSecondAppendJournal with fn pending(
  self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  ReadOnlyArray::from_array(self.queued)
}

///|
impl WorkflowLedgerGitJournal for FailSecondAppendJournal with fn append(
  self,
  repo_dir~,
  branch~,
  batch~,
) {
  ignore(repo_dir)
  ignore(branch)
  self.appends.val += 1
  if self.appends.val >= 2 {
    raise JournalLocalContention
  }
  self.queued.push(batch)
  Queued(batch)
}

///|
impl WorkflowLedgerGitJournal for FailSecondAppendJournal with fn sync(
  _self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  ignore(repo_dir)
  ignore(branch)
  ignore(attempts)
  ignore(replay)
  raise JournalLocalContention
}

///|
async test "mid-batch journal.append failure preserves batch 1 receipt, invalid config refuses status, and closed store refuses receipt I/O" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let fixed_now = @app.UnixMillis(1_765_700_000_000L)
      let mock_journal : FailSecondAppendJournal = {
        appends: Ref(0),
        queued: [],
      }
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        workflow_ledger_git_journal=mock_journal as &WorkflowLedgerGitJournal,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      let proj_dir = below(place.folder, "partial-append-proj")
      @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
        create_mode=CreateOrTruncate,
      )
      let proj_id = app.add_project({
          path: proj_dir,
          title: None,
          caption: None,
        }).project.id
      let _ = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: @app.WireDiscoveryId("disc-alpha"),
        title: @app.WireDiscoveryTitle("Alpha"),
        producer: @app.WireProducerRef("pm:alex"),
        source_ref: @app.WireSourceRef("notes/alpha.md"),
        rationale: @app.WireRationale("First batch"),
      })
      let _ = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: @app.WireDiscoveryId("disc-beta"),
        title: @app.WireDiscoveryTitle("Beta"),
        producer: @app.WireProducerRef("pm:alex"),
        source_ref: @app.WireSourceRef("notes/beta.md"),
        rationale: @app.WireRationale("Second batch"),
      })
      let preview = match
        app.preview_ledger_publication({
          project: proj_id,
          workspace: None,
          selection: AllEligible,
        }) {
        Ready(preview~) => preview
        Refused(code~, reason~) =>
          fail("preview failed: \{code.label()} \{reason}")
      }
      let confirm_res = app.confirm_ledger_publication({
        project: proj_id,
        workspace: None,
        branch: @app.WireJournalBranchName::default_branch(),
        selection: AllEligible,
        expected_digest: preview.selection_digest,
        queue_only: true,
        attempts: None,
      })
      // Batch 1 succeeded before batch 2 failed, so batch 1's receipt MUST be persisted!
      let persisted_receipts = app.workflow_ledger.store.val.read_export_receipts(
        proj_id,
      )
      // Now break config (`branch = "factory-ledger"`) -> status MUST refuse with InvalidInput!
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        "[workflow_ledger]\nenabled = true\nbranch = \"factory-ledger\"\n",
        create_mode=CreateOrTruncate,
      )
      let bad_cfg_status = app.show_ledger_publication_status({
        project: proj_id,
        workspace: None,
      })
      // Close the store -> both read_export_receipts and save_export_receipts MUST refuse!
      app.workflow_ledger.close()
      let read_closed : Result[
        ReadOnlyArray[@workflow_ledger.ExportReceiptRecord],
        WorkflowLedgerStoreError,
      ] = Ok(app.workflow_ledger.store.val.read_export_receipts(proj_id)) catch {
        err => Err(err)
      }
      let save_closed : Result[Unit, WorkflowLedgerStoreError] = Ok(
        app.workflow_ledger.store.val.save_export_receipts(
          proj_id, persisted_receipts,
        ),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s.expect(preview.batches.length()).to_equal(2)
        s.expect(confirm_res is Refused(code=StorageFailure, ..)).to_be_true()
        s.expect(persisted_receipts.length()).to_equal(1)
        s
        .expect(persisted_receipts[0].export_id().as_str())
        .to_equal(preview.batches[0].export_id.to_string())
        s.expect(bad_cfg_status is Refused(code=InvalidInput, ..)).to_be_true()
        s.expect(read_closed is Err(LedgerIoError(..))).to_be_true()
        s.expect(save_closed is Err(LedgerIoError(..))).to_be_true()
      })
    })
  })
}

///|
priv struct FailFirstReceiptSaveStore {
  inner : &WorkflowLedgerStore
  remaining_failures : Ref[Int32]
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn with_project_lock(
  self,
  project_id,
  work,
) {
  self.inner.with_project_lock(project_id, work)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn append(
  self,
  project_id,
  discovery_id,
  expected,
  events,
) {
  self.inner.append(project_id, discovery_id, expected, events)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn stream_version(
  self,
  project_id,
  discovery_id,
) {
  self.inner.stream_version(project_id, discovery_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_stream(
  self,
  project_id,
  discovery_id,
) {
  self.inner.read_stream(project_id, discovery_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn list_project_discoveries(
  self,
  project_id,
) {
  self.inner.list_project_discoveries(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn append_links(
  self,
  project_id,
  expected,
  events,
) {
  self.inner.append_links(project_id, expected, events)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_links_stream(
  self,
  project_id,
) {
  self.inner.read_links_stream(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_export_receipts(
  self,
  project_id,
) {
  self.inner.read_export_receipts(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn save_export_receipts(
  self,
  project_id,
  records,
) {
  if self.remaining_failures.val > 0 {
    self.remaining_failures.val -= 1
    raise LedgerIoError(
      operation="save_export_receipts",
      reason="injected post-append receipt persistence failure",
    )
  }
  self.inner.save_export_receipts(project_id, records)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn append_retention(
  self,
  project_id,
  expected_version,
  events,
) {
  self.inner.append_retention(project_id, expected_version, events)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_retention_stream(
  self,
  project_id,
) {
  self.inner.read_retention_stream(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_files(
  self,
  project_id,
) {
  self.inner.read_files(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_files_under_lock(
  self,
  project_id,
) {
  self.inner.read_files_under_lock(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn save_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
  bytes,
) {
  self.inner.save_retained_archive_snapshot(project_id, archive_id, bytes)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_retained_archive_snapshot(
  self,
  project_id,
  archive_id,
) {
  self.inner.read_retained_archive_snapshot(project_id, archive_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn write_local_attempt_detail(
  self,
  project_id,
  archive_id,
  bytes,
) {
  self.inner.write_local_attempt_detail(project_id, archive_id, bytes)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  self.inner.read_local_attempt_detail(project_id, archive_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn remove_local_attempt_detail(
  self,
  project_id,
  archive_id,
) {
  self.inner.remove_local_attempt_detail(project_id, archive_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn discard_uncommitted_retained_snapshot(
  self,
  project_id,
  archive_id,
) {
  self.inner.discard_uncommitted_retained_snapshot(project_id, archive_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn confirm_repair(
  self,
  project_id,
  spec,
) {
  self.inner.confirm_repair(project_id, spec)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn undo_repair(
  self,
  project_id,
  repair_id,
  producer,
  undone_at,
) {
  self.inner.undo_repair(project_id, repair_id, producer, undone_at)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_repair_history(
  self,
  project_id,
) {
  self.inner.read_repair_history(project_id)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn read_repair_before_copy(
  self,
  project_id,
  repair_id,
  copy_name,
) {
  self.inner.read_repair_before_copy(project_id, repair_id, copy_name)
}

///|
impl WorkflowLedgerStore for FailFirstReceiptSaveStore with fn close(self) {
  self.inner.close()
}

///|
priv struct SyncingMemoryJournal {
  history : Ref[@journal.History]
  queued : Array[@journal.Batch]
  commit_id : Ref[String?]
}

///|
impl WorkflowLedgerGitJournal for SyncingMemoryJournal with fn adapter_available(
  _self,
) {
  Ok(())
}

///|
impl WorkflowLedgerGitJournal for SyncingMemoryJournal with fn published(
  self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  {
    commit_id: self.commit_id.val,
    history: self.history.val,
    archive_count: 0,
    archive_bytes: 0,
    largest_archive_bytes: 0,
    archive_ids: [],
  }
}

///|
impl WorkflowLedgerGitJournal for SyncingMemoryJournal with fn pending(
  self,
  repo_dir~,
  branch~,
) {
  ignore(repo_dir)
  ignore(branch)
  ReadOnlyArray::from_array(self.queued)
}

///|
impl WorkflowLedgerGitJournal for SyncingMemoryJournal with fn append(
  self,
  repo_dir~,
  branch~,
  batch~,
) {
  ignore(repo_dir)
  ignore(branch)
  self.queued.push(batch)
  Queued(batch)
}

///|
impl WorkflowLedgerGitJournal for SyncingMemoryJournal with fn sync(
  self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  ignore(repo_dir)
  ignore(branch)
  ignore(attempts)
  let planned = self.history.val.plan(self.queued[:], replay~) catch {
    err => {
      let (_, reason) = journal_core_error_to_wire(err)
      raise JournalInvalidObject(detail=reason)
    }
  }
  self.history.val = planned.history
  self.queued.clear()
  for c in planned.conflicts {
    self.queued.push(c.proposal)
  }
  self.commit_id.val = Some("b".repeat(40))
  let outcome : JournalSyncOutcome = if planned.conflicts.is_empty() {
    Confirmed
  } else {
    Conflicted(planned.conflicts)
  }
  {
    revision: {
      commit_id: self.commit_id.val,
      history: self.history.val,
      archive_count: 0,
      archive_bytes: 0,
      largest_archive_bytes: 0,
      archive_ids: [],
    },
    pending: ReadOnlyArray::from_array(self.queued),
    outcome,
  }
}

///|
async test "post-append save_export_receipts failure recovers receipt mapping on sync retry and scopes freshness per discovery" {
  with_place(place => {
    @async.with_task_group(reads => {
      let opts = place.options()
      let folder = opts.folder
      @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
      let fixed_now = @app.UnixMillis(1_765_700_000_000L)
      let empty_hist = @journal.History::from_committed([]) catch {
        _ => abort("empty history")
      }
      let mem_journal : SyncingMemoryJournal = {
        history: Ref(empty_hist),
        queued: [],
        commit_id: Ref(None),
      }
      let app = App(
        folder,
        @contracts.version(),
        @core.ProjectList::empty(),
        states=place.machine.states,
        machine=RealMachine::RealMachine(reads) as &Machine,
        workflow_ledger_git_journal=mem_journal as &WorkflowLedgerGitJournal,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      // Wrap the ledger store so the very first `save_export_receipts` call
      // fails AFTER `journal.append` has already queued the batch.
      let failing_store : FailFirstReceiptSaveStore = {
        inner: app.workflow_ledger.store.val,
        remaining_failures: Ref(1),
      }
      app.workflow_ledger.store.val = failing_store as &WorkflowLedgerStore
      let proj_dir = below(place.folder, "recover-receipt-proj")
      @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
        create_mode=CreateOrTruncate,
      )
      let proj_id = app.add_project({
          path: proj_dir,
          title: None,
          caption: None,
        }).project.id
      let disc_a = @app.WireDiscoveryId("idea-a")
      let disc_b = @app.WireDiscoveryId("idea-b")
      let _ = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: disc_a,
        title: @app.WireDiscoveryTitle("Idea A"),
        producer: @app.WireProducerRef("pm:alex"),
        source_ref: @app.WireSourceRef("notes/a.md"),
        rationale: @app.WireRationale("Publish idea A"),
      })
      let preview_a = match
        app.preview_ledger_publication({
          project: proj_id,
          workspace: None,
          selection: Discoveries(
            discovery_ids=@app.WireNonEmptyDiscoveryIds([disc_a]),
          ),
        }) {
        Ready(preview~) => preview
        Refused(code~, reason~) =>
          fail("preview_a failed: \{code.label()} \{reason}")
      }
      let expected_export_id = preview_a.batches[0].export_id
      let expected_fact_id = preview_a.batches[0].facts[0].local_fact_id
      // Confirm fails during `save_export_receipts` AFTER `journal.append` succeeded!
      let failed_confirm = app.confirm_ledger_publication({
        project: proj_id,
        workspace: None,
        branch: @app.WireJournalBranchName::default_branch(),
        selection: Discoveries(
          discovery_ids=@app.WireNonEmptyDiscoveryIds([disc_a]),
        ),
        expected_digest: preview_a.selection_digest,
        queue_only: false,
        attempts: None,
      })
      // Read-only status BEFORE sync already reconstructs the missing Queued receipt in memory!
      let status_before_sync = match
        app.show_ledger_publication_status({
          project: proj_id,
          workspace: None,
        }) {
        Ready(status~) => status
        Refused(code~, reason~) =>
          fail("status_before_sync failed: \{code.label()} \{reason}")
      }
      // Retry via `sync_ledger_publication`: publishes batch AND recovers + persists receipt!
      let synced_status = match
        app.sync_ledger_publication({
          project: proj_id,
          workspace: None,
          attempts: None,
        }) {
        Ready(status~) => status
        Refused(code~, reason~) =>
          fail("sync retry failed: \{code.label()} \{reason}")
      }
      // Now create discovery B WITHOUT publishing it -> show B & list MUST report LocalOnly for B and Published for A!
      let _ = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: disc_b,
        title: @app.WireDiscoveryTitle("Idea B"),
        producer: @app.WireProducerRef("pm:alex"),
        source_ref: @app.WireSourceRef("notes/b.md"),
        rationale: @app.WireRationale("Local-only idea B"),
      })
      let show_a = app.show_ledger_discovery({
        project: proj_id,
        discovery_id: disc_a,
      })
      let show_b = app.show_ledger_discovery({
        project: proj_id,
        discovery_id: disc_b,
      })
      let listed = app.list_ledger_discoveries(proj_id)
      let mut list_a_pub = false
      let mut list_b_local = false
      if listed is Ready(discoveries~, ..) {
        for item in discoveries {
          if item.discovery_id == disc_a &&
            item.freshness.publication_state == Published {
            list_a_pub = true
          }
          if item.discovery_id == disc_b &&
            item.freshness.publication_state == LocalOnly {
            list_b_local = true
          }
        }
      }
      app.workflow_ledger.close()
      @expect.expect_all(s => {
        s
        .expect(failed_confirm is Refused(code=StorageFailure, ..))
        .to_be_true()
        s.expect(status_before_sync.receipts.length()).to_equal(1)
        s
        .expect(status_before_sync.receipts[0].export_id)
        .to_equal(expected_export_id)
        s.expect(status_before_sync.receipts[0].state is Queued).to_be_true()
        s.expect(synced_status.publication_state).to_equal(Published)
        s.expect(synced_status.receipts.length()).to_equal(1)
        s
        .expect(synced_status.receipts[0].export_id)
        .to_equal(expected_export_id)
        s
        .expect(
          synced_status.receipts[0].state is Published(commit_id=Some(_), ..),
        )
        .to_be_true()
        s
        .expect(synced_status.receipts[0].local_fact_ids)
        .to_equal([expected_fact_id])
        s
        .expect(
          match show_a {
            Ready(detail~) => detail.freshness.publication_state == Published
            _ => false
          },
        )
        .to_be_true()
        s
        .expect(
          match show_b {
            Ready(detail~) => detail.freshness.publication_state == LocalOnly
            _ => false
          },
        )
        .to_be_true()
        s.expect(list_a_pub).to_be_true()
        s.expect(list_b_local).to_be_true()
      })
    })
  })
}
