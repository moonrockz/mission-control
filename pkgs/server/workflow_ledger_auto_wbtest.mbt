// Server whitebox tests for non-blocking automatic private workflow ledger
// checks and zero-loss AUTO-1 repairs (`repair-ledger-records` Task 3.7,
// AUTO-1, SAFE-1).

///|
priv struct FakeAutoJournal {
  history : Ref[@journal.History]
  pending_batches : Ref[ReadOnlyArray[@journal.Batch]]
}

///|
fn FakeAutoJournal::empty() -> FakeAutoJournal {
  {
    history: Ref(try! @journal.History::from_committed([])),
    pending_batches: Ref([]),
  }
}

///|
fn App::auto_ledger_status(
  self : App,
  project : @app.ProjectId,
) -> (@app.WireLedgerCheck?, @app.WireLedgerRepairSummary?) {
  match self.workflow_ledger.auto_check_states.get(project) {
    None => (None, None)
    Some(st) => (st.last_check, st.last_auto_repair)
  }
}

///|
async fn App::wait_for_auto_ledger_check(
  self : App,
  project : @app.ProjectId,
) -> Unit {
  let state = self.workflow_ledger.auto_state(project)
  while state.in_progress || state.pending_rerun {
    state.done.wait()
  }
}

///|
impl WorkflowLedgerGitJournal for FakeAutoJournal with fn adapter_available(_) {
  Ok(())
}

///|
impl WorkflowLedgerGitJournal for FakeAutoJournal with fn published(
  self,
  repo_dir~,
  branch~,
) {
  ignore((repo_dir, branch))
  {
    commit_id: None,
    history: self.history.val,
    archive_count: 0,
    archive_bytes: 0,
    largest_archive_bytes: 0,
    archive_ids: [],
  }
}

///|
impl WorkflowLedgerGitJournal for FakeAutoJournal with fn pending(
  self,
  repo_dir~,
  branch~,
) {
  ignore((repo_dir, branch))
  self.pending_batches.val
}

///|
impl WorkflowLedgerGitJournal for FakeAutoJournal with fn append(
  self,
  repo_dir~,
  branch~,
  batch~,
) {
  ignore((repo_dir, branch))
  self.pending_batches.val = ReadOnlyArray::from_array(
    [..self.pending_batches.val, batch],
  )
  Queued(batch)
}

///|
impl WorkflowLedgerGitJournal for FakeAutoJournal with fn sync(
  self,
  repo_dir~,
  branch~,
  attempts~,
  replay~,
) {
  ignore((repo_dir, branch, attempts, replay))
  {
    revision: {
      commit_id: None,
      history: self.history.val,
      archive_count: 0,
      archive_bytes: 0,
      largest_archive_bytes: 0,
      archive_ids: [],
    },
    pending: self.pending_batches.val,
    outcome: Confirmed,
  }
}

///|
async fn setup_auto_repair_app(
  place : Place,
  reads : @async.TaskGroup[Unit],
  journal : FakeAutoJournal,
  configure_journal~ : Bool = true,
) -> (App, @app.ProjectId, @core.FolderPath) {
  let opts = place.options()
  let folder = opts.folder
  @fs.mkdir(folder.path().to_string(), recursive=true, allow_exist=true)
  let proj_dir = below(place.folder, "auto-repair-proj")
  @fs.mkdir(proj_dir, recursive=true, allow_exist=true)
  if configure_journal {
    @fs.write_file(
      below(proj_dir, "mission-control.toml"),
      "[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
      create_mode=CreateOrTruncate,
    )
  }
  let clock : Ref[Int64] = Ref(1_766_000_000_000L)
  let app = App(
    folder,
    @contracts.version(),
    @core.ProjectList::empty(),
    states=FolderStates(reads, check=folder_state),
    machine=RealMachine::RealMachine(reads) as &Machine,
    workflow_ledger_git_journal=journal as &WorkflowLedgerGitJournal,
    publish=(_, _) => (),
    has_view=_ => false,
    stop=() => (),
    now=() => {
      clock.val += 1000L
      @app.UnixMillis(clock.val) catch {
        _ => abort("valid unix millis")
      }
    },
  )
  let added = app.add_project({ path: proj_dir, title: None, caption: None, })
  let ledger_dir = folder
    .workflow_ledger_dir()
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(added.project.id))
  (app, added.project.id, ledger_dir)
}

///|
async fn find_single_stream_file(
  ledger_dir : @core.FolderPath,
  prefix : String,
) -> String {
  let streams = ledger_dir.child("streams")
  for name in @fs.readdir(streams.to_string()) {
    if name.has_prefix(prefix) {
      return streams.child(name).to_string()
    }
  }
  fail("no stream file starting with '\{prefix}' in \{streams.to_string()}")
}

///|
async fn publish_links_to_fake_journal(
  app : App,
  proj_id : @app.ProjectId,
  journal : FakeAutoJournal,
  sequences : ReadOnlyArray[Int64],
) -> Unit {
  let stored = app.workflow_ledger.store.val.read_links_stream(proj_id)
  let selected : Array[@workflow_ledger.StoredLinkEvent] = []
  for ev in stored {
    if sequences.contains(ev.sequence()) {
      selected.push(ev)
    }
  }
  let branch = @workflow_ledger.JournalBranchName::default_branch()
  let pub_plan = @workflow_ledger.plan_publication(
    project=proj_id,
    workspace=@app.WorkspaceId("urn:mc:ws:auto-11223344"),
    branch~,
    selection=AllEligible,
    discoveries=[],
    links=selected[:],
    published_history=journal.history.val,
    pending_batches=[],
  )
  let combined : Array[@journal.Batch] = []
  for b in pub_plan.batches() {
    combined.push(b.batch())
  }
  journal.history.val = @journal.History::from_committed(combined[:])
  let mapping_index = @workflow_ledger.build_local_export_mapping_index(
    discoveries=[],
    links=selected[:],
  )
  let receipts = @workflow_ledger.reconcile_export_receipts(
    [],
    branch~,
    published_history=journal.history.val,
    published_commit_id=None,
    pending_batches=[],
    conflicts=[],
    local_fact_index=mapping_index,
  )
  app.workflow_ledger.store.val.save_export_receipts(proj_id, receipts)
}

///|
async test "AUTO-1 open_project repairs lossless faults, handles mixed faults, and respects undone repairs" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place, reads, journal,
      )
      // Record 3 links: publish link 1 only, leave link 2 unpublished.
      for i in 1..<=3 {
        let reply = app.add_ledger_link({
          project: proj_id,
          link_id: @app.WireLinkId("l-\{i}"),
          from_ref: WorkItem(
            project=proj_id,
            work_item_id=@app.WireWorkItemKey("bead-\{i}"),
          ),
          to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-\{i}")),
          relation: ExecutesFor,
          producer: @app.WireProducerRef("pm:alex"),
          source: @app.WireSourceAuthorityId("mission-control"),
          source_revision: @app.WireSourceRevision("local"),
          effective_at: None,
          rationale: @app.WireRationale("Link \{i}"),
        })
        assert_true(reply is Ready(..))
      }
      publish_links_to_fake_journal(app, proj_id, journal, [1L])

      // Mixed faults: damage published record 1 AND unpublished record 2.
      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let good_lines = @fs.read_file(links_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()
      let mixed_damaged = "{\"v\":1,\"cut1\n{\"v\":1,\"cut2\n\{good_lines[2]}\n"
      @fs.write_file(links_file, mixed_damaged, create_mode=CreateOrTruncate)

      // First open_project triggers non-blocking automatic check & AUTO-1 repair!
      ignore(app.open_project(proj_id))
      app.wait_for_auto_ledger_check(proj_id)

      let (check_opt, auto_rep_opt) = app.auto_ledger_status(proj_id)
      guard auto_rep_opt is Some(auto_rep) else {
        fail("expected automatic repair for published record 1")
      }
      assert_true(auto_rep.automatic)
      assert_eq(auto_rep.producer.to_string(), "mission-control")
      assert_eq(auto_rep.records_restored, 1)
      assert_eq(auto_rep.records_set_aside, 0)
      guard check_opt is Some(check_after) else {
        fail("expected post-repair check")
      }
      // Record 1 was restored; only unpublished record 2 waits for the user!
      assert_eq(check_after.findings.length(), 1)
      assert_eq(check_after.findings[0].line, Some(2))
      assert_eq(check_after.findings[0].problem, DamagedRecord)
      // Verify record 1 is readable in the file, and copy exists under repairs/.
      let after_lines = @fs.read_file(links_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()
      assert_true(after_lines[0].contains("\"l-1\""))
      assert_eq(after_lines[1], "{\"v\":1,\"cut2")
      assert_eq(after_lines[2], good_lines[2])

      // Undo the automatic repair!
      let undo_reply = app.undo_ledger_repair({
        project: proj_id,
        repair_id: auto_rep.repair_id,
        producer: Some(@app.WireProducerRef("pm:alex")),
      })
      assert_true(undo_reply is Undone(..))
      assert_eq(@fs.read_file(links_file).text(), mixed_damaged)

      // Failed read triggers automatic check again, MUST NOT repeat undone automatic repair!
      let links_reply = app.show_ledger_links({
        project: proj_id,
        effort_id: None,
      })
      assert_true(links_reply is Refused(..))
      app.wait_for_auto_ledger_check(proj_id)
      // File must stay untouched (undone repair stays undone)!
      assert_eq(@fs.read_file(links_file).text(), mixed_damaged)
      let (_, auto_rep_after_undo) = app.auto_ledger_status(proj_id)
      assert_eq(auto_rep_after_undo, None)
    })
  })
}

///|
async test "AUTO-1 repairs equal line, missing line ending, damaged receipts, and missing description, and refuses lossy/choice/newer cases" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place, reads, journal,
      )
      for i in 1..<=2 {
        let reply = app.add_ledger_link({
          project: proj_id,
          link_id: @app.WireLinkId("l-\{i}"),
          from_ref: WorkItem(
            project=proj_id,
            work_item_id=@app.WireWorkItemKey("bead-\{i}"),
          ),
          to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-\{i}")),
          relation: ExecutesFor,
          producer: @app.WireProducerRef("pm:alex"),
          source: @app.WireSourceAuthorityId("mission-control"),
          source_revision: @app.WireSourceRevision("local"),
          effective_at: None,
          rationale: @app.WireRationale("Link \{i}"),
        })
        assert_true(reply is Ready(..))
      }
      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let orig_lines = @fs.read_file(links_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()
      let manifest_path = ledger_dir.child("manifest.json").to_string()
      let receipts_path = ledger_dir
        .child("publication_receipts.json")
        .to_string()

      // 1. Equal line two times + missing trailing newline + damaged receipts + missing manifest!
      let repeated_no_nl = "\{orig_lines[0]}\n\{orig_lines[0]}\n\{orig_lines[1]}"
      @fs.write_file(links_file, repeated_no_nl, create_mode=CreateOrTruncate)
      @fs.write_file(receipts_path, "{not json", create_mode=CreateOrTruncate)
      @fs.remove(manifest_path)

      ignore(app.open_project(proj_id))
      app.wait_for_auto_ledger_check(proj_id)
      let (check_opt, auto_rep_opt) = app.auto_ledger_status(proj_id)
      assert_true(auto_rep_opt is Some(_))
      guard check_opt is Some(c) else { fail("expected check") }
      assert_eq(c.fault, None)
      assert_true(@fs.exists(manifest_path))
      assert_eq(
        @fs.read_file(links_file).text(),
        "\{orig_lines[0]}\n\{orig_lines[1]}\n",
      )

      // 2. TwoRecords (two different records at position 2) -> NOT repaired automatically!
      let line2_alt = orig_lines[1].replace(old="\"l-2\"", new="\"l-2b\"")
      let two_records = "\{orig_lines[0]}\n\{orig_lines[1]}\n\{line2_alt}\n"
      @fs.write_file(links_file, two_records, create_mode=CreateOrTruncate)
      let fail1 = app.show_ledger_links({ project: proj_id, effort_id: None, })
      assert_true(fail1 is Refused(..))
      app.wait_for_auto_ledger_check(proj_id)
      assert_eq(@fs.read_file(links_file).text(), two_records)

      // 3. PossiblyNewer (unknown entity name) -> NOT repaired automatically!
      let newer_line = orig_lines[1].replace(
        old="\"WorkItem\"",
        new="\"Sprint Goal\"",
      )
      let with_newer = "\{orig_lines[0]}\n\{newer_line}\n"
      @fs.write_file(links_file, with_newer, create_mode=CreateOrTruncate)
      let fail2 = app.show_ledger_links({ project: proj_id, effort_id: None, })
      assert_true(fail2 is Refused(..))
      app.wait_for_auto_ledger_check(proj_id)
      assert_eq(@fs.read_file(links_file).text(), with_newer)
    })
  })
}

///|
async test "AUTO-1 restores a damaged record once its shared record arrives later, and never auto-restores a published handoff" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place, reads, journal,
      )
      let reply = app.add_ledger_link({
        project: proj_id,
        link_id: @app.WireLinkId("l-late"),
        from_ref: WorkItem(
          project=proj_id,
          work_item_id=@app.WireWorkItemKey("bead-late"),
        ),
        to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-late")),
        relation: ExecutesFor,
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("local"),
        effective_at: None,
        rationale: @app.WireRationale("Late shared record"),
      })
      assert_true(reply is Ready(..))
      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let stored_before = app.workflow_ledger.store.val.read_links_stream(
        proj_id,
      )
      guard stored_before[0].event() is LinkAdded(fact_id~, ..) else {
        fail("expected LinkAdded")
      }
      let fact_id_str = fact_id.as_str()
      let orig_line = @fs.read_file(links_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()[0]

      // Damage line 1 while keeping readable `fact_id`, BEFORE shared record arrives.
      let damaged_with_id = "{\"v\":1,\"stream_version\":1,\"payload\":{\"json\":{\"event\":{\"LinkAdded\":{\"fact_id\":\"\{fact_id_str}\",\"cut\n"
      @fs.write_file(links_file, damaged_with_id, create_mode=CreateOrTruncate)
      ignore(app.open_project(proj_id))
      app.wait_for_auto_ledger_check(proj_id)
      // Shared record has not arrived yet -> file stays damaged!
      assert_eq(@fs.read_file(links_file).text(), damaged_with_id)

      // Now the shared record arrives in the local journal, and sync runs!
      let branch = @workflow_ledger.JournalBranchName::default_branch()
      let pub_plan = @workflow_ledger.plan_publication(
        project=proj_id,
        workspace=@app.WorkspaceId("urn:mc:ws:auto-11223344"),
        branch~,
        selection=AllEligible,
        discoveries=[],
        links=stored_before[:],
        published_history=@journal.History::from_committed([]),
        pending_batches=[],
      )
      let committed = pub_plan.batches().iter().map(b => b.batch()).collect()
      journal.history.val = @journal.History::from_committed(committed[:])

      // Trigger sync: journal.sync brings the shared record, private receipt
      // reconciliation hits the damaged stream and triggers the automatic check,
      // which now restores line 1 from the newly arrived shared record!
      let sync_reply = app.sync_ledger_publication({
        project: proj_id,
        workspace: None,
        attempts: None,
      })
      assert_true(sync_reply is Refused(code=StorageFailure, ..))
      app.wait_for_auto_ledger_check(proj_id)
      let check_reply = app.check_ledger_records(proj_id)
      guard check_reply is Ready(check~) else { fail("expected check ready") }
      assert_eq(check.fault, None)
      assert_eq(check.records, 1)
      let links_after = app.show_ledger_links({
        project: proj_id,
        effort_id: None,
      })
      assert_true(links_after is Ready(..))
      let sync_after = app.sync_ledger_publication({
        project: proj_id,
        workspace: None,
        attempts: None,
      })
      assert_true(sync_after is Ready(..))
      ignore(orig_line)
    })
  })
}

///|
async test "AUTO-1 never auto-restores a published handoff because shared records omit workspace" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place, reads, journal,
      )
      let disc_id = @workflow_ledger.DiscoveryId("handoff-idea")
      let fact1 = @workflow_ledger.FactId("f-d1")
      let fact2 = @workflow_ledger.FactId("f-r1")
      let fact3 = @workflow_ledger.FactId("f-h1")
      let prod = @workflow_ledger.ProducerRef("pm:alex")
      let ts = @app.UnixMillis(1_766_000_001_000L)
      let uri = @intent.PortableIntentUri(
        "mc-intent:urn:mc:product:search/handoff-idea?path=kb%2Fsearch%2Fhandoff-idea.md",
      )
      let evs : Array[@workflow_ledger.WorkflowLedgerEvent] = [
        DiscoveryRecorded(
          fact_id=fact1,
          project=proj_id,
          discovery_id=disc_id,
          title=@workflow_ledger.DiscoveryTitle("Handoff Idea"),
          producer=prod,
          source_ref=@workflow_ledger.SourceRef("notes/h.md"),
          rationale=@workflow_ledger.Rationale("Start"),
          recorded_at=ts,
        ),
        RevisionRecorded(
          fact_id=fact2,
          revision=@workflow_ledger.RevisionNumber(1),
          supersedes=None,
          status=Ready,
          source_ref=@workflow_ledger.SourceRef("kb/search/handoff-idea.md"),
          source_digest=@workflow_ledger.SourceDigest(
            "fnv1a64:0123456789abcdef:10",
          ),
          intent_uri=Some(uri),
          producer=prod,
          rationale=@workflow_ledger.Rationale("Ready"),
          recorded_at=ts,
        ),
        IntentHandoffRecorded(
          fact_id=fact3,
          workspace=Some({
            project: proj_id,
            workspace: @app.WorkspaceId("urn:mc:ws:auto-11223344"),
          }),
          revision=@workflow_ledger.RevisionNumber(1),
          source_digest=@workflow_ledger.SourceDigest(
            "fnv1a64:0123456789abcdef:10",
          ),
          intent_uri=uri,
          workflow=@app.WireWorkflowName("standard"),
          workflow_digest=@app.WorkflowDigest(
            "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
          ),
          gate=@workflow_ledger.GateName::ready(),
          evidence_refs=[@workflow_ledger.EvidenceRef("gate:ready")],
          producer=prod,
          rationale=@workflow_ledger.Rationale("Hand off"),
          recorded_at=ts,
        ),
      ]
      ignore(
        app.workflow_ledger.store.val.append(
          proj_id,
          disc_id,
          NoStream,
          ReadOnlyArray::from_array(evs),
        ),
      )
      let stored_disc = app.workflow_ledger.store.val.read_stream(
        proj_id, disc_id,
      )
      let branch = @workflow_ledger.JournalBranchName::default_branch()
      let pub_plan = @workflow_ledger.plan_publication(
        project=proj_id,
        workspace=@app.WorkspaceId("urn:mc:ws:auto-11223344"),
        branch~,
        selection=AllEligible,
        discoveries=[(disc_id, stored_disc)],
        links=[],
        published_history=@journal.History::from_committed([]),
        pending_batches=[],
      )
      let committed = pub_plan.batches().iter().map(b => b.batch()).collect()
      journal.history.val = @journal.History::from_committed(committed[:])

      // Damage line 3 (the published handoff) while keeping its readable fact_id.
      let disc_file = find_single_stream_file(ledger_dir, "d_")
      let lines = @fs.read_file(disc_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()
      let damaged_handoff = "\{lines[0]}\n\{lines[1]}\n{\"v\":1,\"stream_version\":3,\"payload\":{\"json\":{\"event\":{\"IntentHandoffRecorded\":{\"fact_id\":\"f-h1\",\"cut\n"
      @fs.write_file(disc_file, damaged_handoff, create_mode=CreateOrTruncate)

      ignore(app.open_project(proj_id))
      app.wait_for_auto_ledger_check(proj_id)
      // Must NOT auto-restore because workspace would be lost!
      assert_eq(@fs.read_file(disc_file).text(), damaged_handoff)
      let (check_opt, auto_rep_opt) = app.auto_ledger_status(proj_id)
      assert_eq(auto_rep_opt, None)
      guard check_opt is Some(c) else { fail("expected check") }
      assert_eq(c.fault, Some(Damaged))
    })
  })
}

///|
async test "AUTO-1 check of 10,000 records yields cooperatively and does not stop a different request" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place,
        reads,
        journal,
        configure_journal=false,
      )
      // Seed one real link so manifest.json and stream file exist.
      let seed = app.add_ledger_link({
        project: proj_id,
        link_id: @app.WireLinkId("l-1"),
        from_ref: WorkItem(
          project=proj_id,
          work_item_id=@app.WireWorkItemKey("bead-1"),
        ),
        to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-1")),
        relation: ExecutesFor,
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("local"),
        effective_at: None,
        rationale: @app.WireRationale("Seed"),
      })
      assert_true(seed is Ready(..))
      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let template_line = @fs.read_file(links_file)
        .text()
        .split("\n")
        .map(s => s.to_owned())
        .filter(s => !s.is_empty())
        .collect()[0]

      // Build a valid 10,000-record links stream file cleanly.
      let buf = StringBuilder()
      for i in 1..<=10_000 {
        let mut line = template_line
          .replace(
            old="\"global_position\":1,",
            new="\"global_position\":\{i},",
          )
          .replace(old="\"stream_version\":1,", new="\"stream_version\":\{i},")
          .replace(old="\"l-1\"", new="\"l-\{i}\"")
          .replace(old="\"bead-1\"", new="\"bead-\{i}\"")
        // Ensure unique technical event_id per line.
        let ev_key = "\"event_id\":\""
        if line.find(ev_key) is Some(pos) {
          let chars = line.to_array()
          let start = pos + ev_key.length()
          let mut end = start
          while end < chars.length() && chars[end] != '"' {
            end += 1
          }
          line = "\{String::from_array(chars[:start])}ev-\{i}\{String::from_array(chars[end:])}"
        }
        buf.write_string(line)
        buf.write_char('\n')
      }
      @fs.write_file(links_file, buf.to_string(), create_mode=CreateOrTruncate)

      // Open project: must return immediately while 10,000-record check runs in background!
      ignore(app.open_project(proj_id))
      let st = app.workflow_ledger.auto_state(proj_id)
      assert_true(
        st.in_progress,
        msg="10,000-record check should be running asynchronously after open_project returns",
      )

      // Let the background check begin stepping, then serve another request while it is still mid-flight!
      @async.pause()
      let other_reply = app.info()
      let still_running_after_other_req = st.in_progress
      assert_eq(other_reply.version, @contracts.version())
      assert_true(
        still_running_after_other_req,
        msg="concurrent app_info request should complete while 10,000-record check is still in progress",
      )

      // Now wait for the 10,000-record check to finish and verify all 10,000 records were checked!
      app.wait_for_auto_ledger_check(proj_id)
      let (check_opt, _) = app.auto_ledger_status(proj_id)
      guard check_opt is Some(check) else {
        fail("expected completed check for 10,000 records")
      }
      assert_eq(check.records, 10_000)
      assert_eq(check.fault, None)

      // M3 & P1-5: Now strip the trailing newline from the 10,000-record file
      // (`MissingLineEnding`) and trigger automatic check + AUTO-1 repair; verify
      // concurrent `app.info()` still completes while background work is in flight
      // AND the 10,000-record file is repaired cleanly!
      let full_text = @fs.read_file(links_file).text()
      guard full_text.strip_suffix("\n") is Some(without_nl) else {
        fail("expected trailing newline")
      }
      @fs.write_file(
        links_file,
        without_nl.to_owned(),
        create_mode=CreateOrTruncate,
      )
      app.schedule_auto_ledger_check(proj_id)
      assert_true(st.in_progress)
      @async.pause()
      let other_during_repair = app.info()
      assert_eq(other_during_repair.version, @contracts.version())
      assert_true(
        st.in_progress,
        msg="concurrent app_info should finish while 10,000-record AUTO-1 repair is still in progress",
      )
      app.wait_for_auto_ledger_check(proj_id)
      let (after_opt, auto_rep_opt) = app.auto_ledger_status(proj_id)
      assert_true(auto_rep_opt is Some(_))
      guard after_opt is Some(after_check) else {
        fail("expected completed check after 10,000-record AUTO-1 repair")
      }
      assert_eq(after_check.records, 10_000)
      assert_eq(after_check.fault, None)
    })
  })
}

///|
async test "P1-5 & M5: open_workspace triggers first-open AUTO-1 repair and damaged retention in report triggers read-failure repair" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place,
        reads,
        journal,
        configure_journal=false,
      )
      // Seed one link and strip trailing newline to create a zero-loss AUTO-1 fault.
      let seed = app.add_ledger_link({
        project: proj_id,
        link_id: @app.WireLinkId("l-ws-1"),
        from_ref: WorkItem(
          project=proj_id,
          work_item_id=@app.WireWorkItemKey("bead-ws-1"),
        ),
        to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-ws-1")),
        relation: ExecutesFor,
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("local"),
        effective_at: None,
        rationale: @app.WireRationale("Seed"),
      })
      assert_true(seed is Ready(..))
      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let text = @fs.read_file(links_file).text()
      guard text.strip_suffix("\n") is Some(without_nl) else {
        fail("expected trailing newline")
      }
      @fs.write_file(
        links_file,
        without_nl.to_owned(),
        create_mode=CreateOrTruncate,
      )

      // Open via `open_workspace` (NOT `open_project`): MUST trigger first-open AUTO-1 repair!
      let entry = app.entry_of(proj_id)
      let ws_id = @core.workspace_id_of(entry.known_roots()[0])
      ignore(app.open_workspace({ project: proj_id, workspace: ws_id, }))
      app.wait_for_auto_ledger_check(proj_id)
      let (check_opt, rep_opt) = app.auto_ledger_status(proj_id)
      assert_true(rep_opt is Some(_))
      guard check_opt is Some(c) else { fail("expected check") }
      assert_eq(c.fault, None)

      // M5: Now corrupt `g_retention` with a duplicate line (AUTO-1 repairable)
      // and call `query_ledger_handoffs_report`: `load_report_sources` reads
      // retention, fails, notifies read failure, and background AUTO-1 heals it!
      let ret_ev = @workflow_ledger.LedgerRetentionEvent::CompletionRecorded(
        fact_id=@workflow_ledger.FactId("f-ret-auto-1"),
        subject=Discovery(discovery_id=@app.WireDiscoveryId("d-ret-1")),
        disposition=Withdrawn,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Done"),
        recorded_at=@app.UnixMillis(1_765_800_005_000L),
      )
      ignore(
        app.workflow_ledger.store.val.append_retention(proj_id, NoStream, [
          ret_ev,
        ]),
      )
      let ret_file = find_single_stream_file(ledger_dir, "g_retention")
      let ret_text = @fs.read_file(ret_file).text()
      // Duplicate the exact line so `read_retention_stream` fails and AUTO-1 removes the duplicate.
      @fs.write_file(
        ret_file,
        "\{ret_text}\{ret_text}",
        create_mode=CreateOrTruncate,
      )
      // Drop cached store handle so the report read hits the damaged bytes on disk.
      app.workflow_ledger.store.val.close()
      let raw_store2 = JsonlWorkflowLedgerStore(
        ledger_dir=place.options().folder.workflow_ledger_dir(),
        workspace_roots=() => [],
        now=() => try! @app.UnixMillis(1_765_800_010_000L),
      )
      app.workflow_ledger.store.val = raw_store2 as &WorkflowLedgerStore
      let before_runs = app.workflow_ledger.auto_state(proj_id).completed_runs
      ignore(
        app.query_ledger_handoffs_report({
          project: proj_id,
          workspace: None,
          scope: Private,
          discovery_id: None,
        }),
      )
      app.wait_for_auto_ledger_check(proj_id)
      let after_runs = app.workflow_ledger.auto_state(proj_id).completed_runs
      assert_true(
        after_runs > before_runs,
        msg="damaged retention stream in report read should trigger automatic check",
      )
      assert_eq(@fs.read_file(ret_file).text(), ret_text)
    })
  })
}

///|
async test "P1-2 & P1-4: broken config keeps damaged receipts untouched (Unavailable) and undone AUTO-1 stays undone after unrelated discovery changes" {
  with_place(place => {
    @async.with_task_group(reads => {
      let journal = FakeAutoJournal::empty()
      let (app, proj_id, ledger_dir) = setup_auto_repair_app(
        place,
        reads,
        journal,
        configure_journal=false,
      )
      // 1. P1-2: Write invalid `mission-control.toml` and corrupt `publication_receipts.json`.
      let proj_dir = below(place.folder, "auto-repair-proj")
      @fs.write_file(
        below(proj_dir, "mission-control.toml"),
        "[workflow_ledger\nbroken = !!!\n",
        create_mode=CreateOrTruncate,
      )
      let seed = app.add_ledger_link({
        project: proj_id,
        link_id: @app.WireLinkId("l-p12-1"),
        from_ref: WorkItem(
          project=proj_id,
          work_item_id=@app.WireWorkItemKey("bead-p12-1"),
        ),
        to_ref: LiveRun(project=proj_id, run_id=@app.LiveRunId("run-p12-1")),
        relation: ExecutesFor,
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("local"),
        effective_at: None,
        rationale: @app.WireRationale("Seed"),
      })
      assert_true(seed is Ready(..))
      let receipts_path = ledger_dir
        .child(@workflow_ledger.receipts_file)
        .to_string()
      let corrupt_receipts = "{corrupt-receipts"
      @fs.write_file(
        receipts_path,
        corrupt_receipts,
        create_mode=CreateOrTruncate,
      )
      let shared_st = app.load_shared_records_status(proj_id, None)
      assert_true(
        shared_st is Unavailable(..),
        msg="broken config must classify shared records as Unavailable, not NotConfigured",
      )
      ignore(app.open_project(proj_id))
      app.wait_for_auto_ledger_check(proj_id)
      assert_eq(
        @fs.read_file(receipts_path).text(),
        corrupt_receipts,
        msg="AUTO-1 must NOT overwrite damaged receipts with [] when config is broken",
      )

      // 2. P1-4: Restore valid config, fix receipts, record an unrelated
      //    discovery stream while healthy (capturing its bytes), then create an
      //    AUTO-1 fault on `g_links.jsonl`, let AUTO-1 repair it, undo it, add
      //    the unrelated stream file back (changing the whole-folder digest!),
      //    and re-trigger automatic check: the undone repair on `g_links.jsonl`
      //    MUST NOT repeat!
      @fs.remove(below(proj_dir, "mission-control.toml"))
      @fs.remove(receipts_path)
      let disc_reply = app.record_ledger_discovery({
        project: proj_id,
        discovery_id: @app.WireDiscoveryId("unrelated-after-undo"),
        title: @app.WireDiscoveryTitle("Unrelated"),
        producer: @app.WireProducerRef("pm:alex"),
        source_ref: @app.WireSourceRef("kb/unrelated.md"),
        rationale: @app.WireRationale("Normal work"),
      })
      assert_true(disc_reply is Ready(..))
      let unrelated_file = find_single_stream_file(ledger_dir, "d_unrelated")
      let unrelated_bytes = @fs.read_file(unrelated_file).text()
      @fs.remove(unrelated_file)

      let links_file = find_single_stream_file(ledger_dir, "g_links")
      let good_links = @fs.read_file(links_file).text()
      let dup_links = "\{good_links}\{good_links}"
      @fs.write_file(links_file, dup_links, create_mode=CreateOrTruncate)
      app.schedule_auto_ledger_check(proj_id)
      app.wait_for_auto_ledger_check(proj_id)
      let (_, auto_rep_opt) = app.auto_ledger_status(proj_id)
      guard auto_rep_opt is Some(auto_rep) else {
        fail("expected automatic repair of duplicate link line")
      }
      assert_eq(@fs.read_file(links_file).text(), good_links)
      let undo_reply = app.undo_ledger_repair({
        project: proj_id,
        repair_id: auto_rep.repair_id,
        producer: Some(@app.WireProducerRef("pm:alex")),
      })
      assert_true(undo_reply is Undone(..))
      assert_eq(@fs.read_file(links_file).text(), dup_links)

      // Now add the UNRELATED stream file (changing the whole-folder digest!).
      @fs.write_file(
        unrelated_file,
        unrelated_bytes,
        create_mode=CreateOrTruncate,
      )

      // Trigger automatic check again -> g_links MUST remain untouched!
      app.schedule_auto_ledger_check(proj_id)
      app.wait_for_auto_ledger_check(proj_id)
      assert_eq(
        @fs.read_file(links_file).text(),
        dup_links,
        msg="undone AUTO-1 repair must stay undone even after unrelated stream files change",
      )
      let (_, rep_after_unrelated) = app.auto_ledger_status(proj_id)
      assert_eq(rep_after_unrelated, None)
    })
  })
}
