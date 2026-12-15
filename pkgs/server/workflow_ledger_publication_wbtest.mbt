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
  { commit_id: None, history: empty, }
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
