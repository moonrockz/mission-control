///|
async test "JsonlWorkflowLedgerStore refuses storage inside a Git repository" {
  let platform = machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-contain-")),
    platform,
  )
  defer remove_tree(temp_root)
  let repo = temp_root.child("repo")
  @fs.mkdir(repo.child(".git").to_string(), recursive=true, allow_exist=true)
  let fixed_now = @app.UnixMillis(1_765_700_000_000L)
  let store : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
    ledger_dir=repo.child("workflow-ledger"),
    workspace_roots=() => [repo],
    now=() => fixed_now,
  )
  defer @async.protect_from_cancel(() => store.close())
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("f1"),
    project~,
    discovery_id=disc_id,
    title=@workflow_ledger.DiscoveryTitle("Offline Search"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/offline-search.md"),
    rationale=@workflow_ledger.Rationale("Need offline search"),
    recorded_at=fixed_now,
  )
  let result : Result[Int64, WorkflowLedgerStoreError] = Ok(
    store.append(project, disc_id, NoStream, [ev]),
  ) catch {
    err => Err(err)
  }
  let ledger_exists_in_repo = @fs.exists(
    repo.child("workflow-ledger").to_string(),
  )
  @expect.expect_all(s => {
    s.expect(result is Err(LedgerStoreInsideGitRepository(..))).to_be_true()
    s.expect(ledger_exists_in_repo).to_equal(false)
  })
}

///|
async test "JsonlWorkflowLedgerStore isolates mixed-case discovery ids on case-insensitive filesystems" {
  let platform = machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-case-")),
    platform,
  )
  defer remove_tree(temp_root)
  let fixed_now = @app.UnixMillis(1_765_700_000_000L)
  let store : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
    ledger_dir=temp_root.child("workflow-ledger"),
    workspace_roots=() => [],
    now=() => fixed_now,
  )
  defer @async.protect_from_cancel(() => store.close())
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let id_upper = @workflow_ledger.DiscoveryId("OfflineSearch")
  let id_lower = @workflow_ledger.DiscoveryId("offlineSearch")
  let ev_upper = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("f-upper"),
    project~,
    discovery_id=id_upper,
    title=@workflow_ledger.DiscoveryTitle("Upper Title"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/upper.md"),
    rationale=@workflow_ledger.Rationale("Upper rationale"),
    recorded_at=fixed_now,
  )
  let ev_lower = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("f-lower"),
    project~,
    discovery_id=id_lower,
    title=@workflow_ledger.DiscoveryTitle("Lower Title"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/lower.md"),
    rationale=@workflow_ledger.Rationale("Lower rationale"),
    recorded_at=fixed_now,
  )
  let _ = store.append(project, id_upper, NoStream, [ev_upper])
  let _ = store.append(project, id_lower, NoStream, [ev_lower])
  let stream_upper = store.read_stream(project, id_upper)
  let stream_lower = store.read_stream(project, id_lower)
  let listed = store.list_project_discoveries(project)
  let state_upper = @workflow_ledger.WorkflowLedgerState::fold(stream_upper[:])
  let state_lower = @workflow_ledger.WorkflowLedgerState::fold(stream_lower[:])
  @expect.expect_all(s => {
    s.expect(stream_upper.length()).to_equal(1)
    s.expect(stream_lower.length()).to_equal(1)
    s
    .expect(state_upper.title().map(t => t.as_str()))
    .to_equal(Some("Upper Title"))
    s
    .expect(state_lower.title().map(t => t.as_str()))
    .to_equal(Some("Lower Title"))
    s.expect(listed.length()).to_equal(2)
    s.expect(listed.contains(id_upper)).to_be_true()
    s.expect(listed.contains(id_lower)).to_be_true()
  })
}

///|
async test "record_ledger_handoff fails closed when workflow config has validation problems even with evidence" {
  with_server(async fn(place, running) {
    let proj_dir = below(place.folder, "broken-wf-proj")
    @fs.mkdir(
      below(proj_dir, ".mission-control"),
      recursive=true,
      allow_exist=true,
    )
    @fs.mkdir(below(proj_dir, "kb/search"), recursive=true, allow_exist=true)
    @fs.write_file(
      below(proj_dir, ".mission-control/workflow.toml"),
      "[workflow\npreset = \"product-lifecycle-v1\"\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      below(proj_dir, "kb/search/offline-search.md"),
      "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nSearch cached records offline.\n",
      create_mode=CreateOrTruncate,
    )
    let added = running.call(@app.add_project, {
      path: proj_dir,
      title: None,
      caption: None,
    })
    let project_id = added.project.id
    let disc_id = @app.WireDiscoveryId("offline-search")
    let _ = running.call(@app.record_ledger_discovery, {
      project: project_id,
      discovery_id: disc_id,
      title: @app.WireDiscoveryTitle("Offline Search"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("notes/offline-search.md"),
      rationale: @app.WireRationale("Initial discovery"),
    })
    let _ = running.call(@app.record_ledger_revision, {
      project: project_id,
      workspace: None,
      discovery_id: disc_id,
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      source_digest: None,
      intent_uri: None,
      status: None,
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Ready revision"),
    })
    let handoff_reply = running.call(@app.record_ledger_handoff, {
      project: project_id,
      workspace: None,
      discovery_id: disc_id,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: None,
      evidence_refs: [@app.WireEvidenceRef("manual:override-attempt")],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Attempt handoff with broken workflow.toml"),
    })
    let show_reply = running.call(@app.show_ledger_discovery, {
      project: project_id,
      discovery_id: disc_id,
    })
    let handoff_count = match show_reply {
      Ready(detail~) => detail.handoffs.length()
      _ => -1
    }
    @expect.expect_all(s => {
      s.expect(handoff_reply is Refused(code=GateNotSatisfied, ..)).to_be_true()
      s.expect(handoff_count).to_equal(0)
    })
  })
}

///|
async test "JsonlWorkflowLedgerStore refuses symlinks at SafeFileStem stream file, store.lock, and streams entries" {
  let platform = machine_platform()
  guard !(platform is Windows) else { return }
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-wl-symlink-")),
    platform,
  )
  defer remove_tree(temp_root)
  let repo = temp_root.child("repo")
  @fs.mkdir(repo.child(".git").to_string(), recursive=true, allow_exist=true)
  let leaked = repo.child("leaked.jsonl").to_string()
  @fs.write_file(leaked, b"", create_mode=CreateOrTruncate)
  let fixed_now = @app.UnixMillis(1_765_700_000_000L)
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc_id = @workflow_ledger.DiscoveryId("offline-search")
  let sid = ledger_stream_id(disc_id)
  let stem = @jsonl_core.SafeFileStem::for_stream(sid).as_string()
  let ev = @workflow_ledger.WorkflowLedgerEvent::DiscoveryRecorded(
    fact_id=@workflow_ledger.FactId("f-sym"),
    project~,
    discovery_id=disc_id,
    title=@workflow_ledger.DiscoveryTitle("Symlink Guard"),
    producer=@workflow_ledger.ProducerRef("researcher:maya"),
    source_ref=@workflow_ledger.SourceRef("notes/sym.md"),
    rationale=@workflow_ledger.Rationale("Check symlink containment"),
    recorded_at=fixed_now,
  )

  // Case 1: symlink at exact SafeFileStem stream filename pointing into Git repo
  let ledger1 = temp_root.child("ledger-stream-sym")
  let streams1 = ledger1
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(project))
    .child("streams")
  @fs.mkdir(streams1.to_string(), recursive=true, allow_exist=true)
  let stream_sym = streams1.child("\{stem}.jsonl").to_string()
  let ln1 = @process.run("ln", ["-s", leaked, stream_sym])
  @expect.expect(ln1).to_equal(0)
  let store1 : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
    ledger_dir=ledger1,
    workspace_roots=() => [repo],
    now=() => fixed_now,
  )
  defer @async.protect_from_cancel(() => store1.close())
  let append_sym : Result[Int64, WorkflowLedgerStoreError] = Ok(
    store1.append(project, disc_id, NoStream, [ev]),
  ) catch {
    err => Err(err)
  }
  let list_sym : Result[
    ReadOnlyArray[@workflow_ledger.DiscoveryId],
    WorkflowLedgerStoreError,
  ] = Ok(store1.list_project_discoveries(project)) catch { err => Err(err) }
  let leaked_bytes = @fs.read_file(leaked).binary()

  // Case 2: symlink at store.lock pointing into Git repo
  let ledger2 = temp_root.child("ledger-lock-sym")
  let proj2 = ledger2
    .child("projects")
    .child(@workflow_ledger.project_store_dir_name(project))
  @fs.mkdir(proj2.to_string(), recursive=true, allow_exist=true)
  let lock_sym = proj2.child("store.lock").to_string()
  let ln2 = @process.run("ln", ["-s", leaked, lock_sym])
  @expect.expect(ln2).to_equal(0)
  let store2 : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
    ledger_dir=ledger2,
    workspace_roots=() => [repo],
    now=() => fixed_now,
  )
  defer @async.protect_from_cancel(() => store2.close())
  let append_lock : Result[Int64, WorkflowLedgerStoreError] = Ok(
    store2.append(project, disc_id, NoStream, [ev]),
  ) catch {
    err => Err(err)
  }
  @expect.expect_all(s => {
    s
    .expect(
      append_sym is Err(LedgerStoreInsideGitRepository(..)) ||
      append_sym is Err(LedgerStorePathEscapesRoot(..)),
    )
    .to_be_true()
    s
    .expect(
      list_sym is Err(LedgerStoreInsideGitRepository(..)) ||
      list_sym is Err(LedgerStorePathEscapesRoot(..)),
    )
    .to_be_true()
    s.expect(leaked_bytes.length()).to_equal(0)
    s
    .expect(
      append_lock is Err(LedgerStoreInsideGitRepository(..)) ||
      append_lock is Err(LedgerStorePathEscapesRoot(..)),
    )
    .to_be_true()
  })
}

///|
async test "record_ledger_handoff fails closed on nonexistent preset, wrong-typed workflow.toml, and invalid UTF-8" {
  let cases : Array[(String, Bytes)] = [
    (
      "unknown-preset",
      @utf8.encode("[workflow]\npreset = \"product-lifecycle-v2\"\n"),
    ),
    ("wrong-type-preset", @utf8.encode("[workflow]\npreset = 123\n")),
    ("invalid-utf8", b"\xff\xfe\x00"),
  ]
  for entry in cases {
    let (label, wf_bytes) = entry
    with_server(async fn(place, running) {
      let proj_dir = below(place.folder, "proj-\{label}")
      @fs.mkdir(
        below(proj_dir, ".mission-control"),
        recursive=true,
        allow_exist=true,
      )
      @fs.mkdir(below(proj_dir, "kb/search"), recursive=true, allow_exist=true)
      @fs.write_file(
        below(proj_dir, ".mission-control/workflow.toml"),
        wf_bytes,
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        below(proj_dir, "kb/search/offline-search.md"),
        "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nSearch cached records offline.\n",
        create_mode=CreateOrTruncate,
      )
      let added = running.call(@app.add_project, {
        path: proj_dir,
        title: None,
        caption: None,
      })
      let project_id = added.project.id
      let disc_id = @app.WireDiscoveryId("offline-search")
      let _ = running.call(@app.record_ledger_discovery, {
        project: project_id,
        discovery_id: disc_id,
        title: @app.WireDiscoveryTitle("Offline Search"),
        producer: @app.WireProducerRef("researcher:maya"),
        source_ref: @app.WireSourceRef("notes/offline-search.md"),
        rationale: @app.WireRationale("Initial discovery"),
      })
      let _ = running.call(@app.record_ledger_revision, {
        project: project_id,
        workspace: None,
        discovery_id: disc_id,
        source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
        source_digest: None,
        intent_uri: None,
        status: None,
        producer: @app.WireProducerRef("pm:alex"),
        rationale: @app.WireRationale("Ready revision"),
      })
      let handoff_reply = running.call(@app.record_ledger_handoff, {
        project: project_id,
        workspace: None,
        discovery_id: disc_id,
        revision: @app.WireRevisionNumber(1),
        expected_source_digest: None,
        evidence_refs: [@app.WireEvidenceRef("manual:override-attempt")],
        producer: @app.WireProducerRef("pm:alex"),
        rationale: @app.WireRationale("Attempt handoff for \{label}"),
      })
      let show_reply = running.call(@app.show_ledger_discovery, {
        project: project_id,
        discovery_id: disc_id,
      })
      let handoff_count = match show_reply {
        Ready(detail~) => detail.handoffs.length()
        _ => -1
      }
      @expect.expect_all(s => {
        s
        .expect(handoff_reply is Refused(code=GateNotSatisfied, ..), label~)
        .to_be_true()
        s.expect(handoff_count, label~).to_equal(0)
      })
    })
  }
}

///|
async test "record_ledger_handoff verifies sha256 source digests and refuses conflicting recorded intent URI" {
  with_server(async fn(place, running) {
    let proj_dir = below(place.folder, "sha-uri-proj")
    @fs.mkdir(below(proj_dir, "kb/search"), recursive=true, allow_exist=true)
    let intent_text = "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nSearch cached records offline.\n"
    let intent_bytes = @utf8.encode(intent_text)
    let actual_sha = "sha256:\{@runs.sha256_hex(intent_bytes)}"
    let wrong_sha = "sha256:" + "0".repeat(64)
    @fs.write_file(
      below(proj_dir, "kb/search/offline-search.md"),
      intent_bytes,
      create_mode=CreateOrTruncate,
    )
    let added = running.call(@app.add_project, {
      path: proj_dir,
      title: None,
      caption: None,
    })
    let project_id = added.project.id

    // Case 1: revision recorded with explicit matching sha256 digest succeeds on handoff
    let disc_sha = @app.WireDiscoveryId("sha-handoff")
    let _ = running.call(@app.record_ledger_discovery, {
      project: project_id,
      discovery_id: disc_sha,
      title: @app.WireDiscoveryTitle("SHA Handoff"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("notes/sha.md"),
      rationale: @app.WireRationale("Verify SHA-256 source digest path"),
    })
    let _ = running.call(@app.record_ledger_revision, {
      project: project_id,
      workspace: None,
      discovery_id: disc_sha,
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      source_digest: Some(@app.WireSourceDigest(actual_sha)),
      intent_uri: None,
      status: Some(Ready),
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Recorded with explicit SHA-256"),
    })
    let wrong_expected = running.call(@app.record_ledger_handoff, {
      project: project_id,
      workspace: None,
      discovery_id: disc_sha,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: Some(@app.WireSourceDigest(wrong_sha)),
      evidence_refs: [@app.WireEvidenceRef("gate:ready:verified")],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Mismatched expected SHA-256"),
    })
    let ok_sha = running.call(@app.record_ledger_handoff, {
      project: project_id,
      workspace: None,
      discovery_id: disc_sha,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: Some(@app.WireSourceDigest(actual_sha)),
      evidence_refs: [@app.WireEvidenceRef("gate:ready:verified")],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Matching SHA-256 handoff"),
    })
    let recorded_sha = match ok_sha {
      Ready(detail~) =>
        if detail.handoffs.length() == 1 {
          Some(detail.handoffs[0].source_digest.to_string())
        } else {
          None
        }
      _ => None
    }

    // Case 2: revision recorded with conflicting --intent-uri is refused on handoff
    let disc_uri = @app.WireDiscoveryId("uri-conflict")
    let _ = running.call(@app.record_ledger_discovery, {
      project: project_id,
      discovery_id: disc_uri,
      title: @app.WireDiscoveryTitle("URI Conflict"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("notes/uri.md"),
      rationale: @app.WireRationale("Verify recorded intent URI check"),
    })
    let _ = running.call(@app.record_ledger_revision, {
      project: project_id,
      workspace: None,
      discovery_id: disc_uri,
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      source_digest: Some(@app.WireSourceDigest(actual_sha)),
      intent_uri: Some(
        @app.WirePortableIntentUri(
          "mc-intent:urn:mc:product:other/different-intent?path=kb%2Fsearch%2Foffline-search.md",
        ),
      ),
      status: Some(Ready),
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Conflicting intent URI override"),
    })
    let conflict_handoff = running.call(@app.record_ledger_handoff, {
      project: project_id,
      workspace: None,
      discovery_id: disc_uri,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: None,
      evidence_refs: [@app.WireEvidenceRef("gate:ready:verified")],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Should fail on intent URI mismatch"),
    })
    let show_conflict = running.call(@app.show_ledger_discovery, {
      project: project_id,
      discovery_id: disc_uri,
    })
    let conflict_handoff_count = match show_conflict {
      Ready(detail~) => detail.handoffs.length()
      _ => -1
    }
    @expect.expect_all(s => {
      s
      .expect(wrong_expected is Refused(code=StaleSourceDigest, ..))
      .to_be_true()
      s.expect(ok_sha is Ready(..)).to_be_true()
      s.expect(recorded_sha).to_equal(Some(actual_sha))
      s.expect(conflict_handoff is Refused(code=InvalidInput, ..)).to_be_true()
      s.expect(conflict_handoff_count).to_equal(0)
    })
  })
}

///|
async test "record_ledger_handoff coordinates via shared canonical workspace lock with concurrent writer" {
  with_server(async fn(place, running) {
    let proj_dir = below(place.folder, "concurrent-writer-proj")
    @fs.mkdir(below(proj_dir, "kb/search"), recursive=true, allow_exist=true)
    let doc_file = below(proj_dir, "kb/search/offline-search.md")
    @fs.write_file(
      doc_file,
      "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nOriginal ready text.\n",
      create_mode=CreateOrTruncate,
    )
    let added = running.call(@app.add_project, {
      path: proj_dir,
      title: None,
      caption: None,
    })
    let project_id = added.project.id
    let disc_id = @app.WireDiscoveryId("concurrent-handoff")
    let _ = running.call(@app.record_ledger_discovery, {
      project: project_id,
      discovery_id: disc_id,
      title: @app.WireDiscoveryTitle("Concurrent Handoff"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("notes/concurrent.md"),
      rationale: @app.WireRationale("Verify canonical workspace lock"),
    })
    let _ = running.call(@app.record_ledger_revision, {
      project: project_id,
      workspace: None,
      discovery_id: disc_id,
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      source_digest: None,
      intent_uri: None,
      status: None,
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Initial ready revision"),
    })

    // Acquire the exact same canonical workspace OS lock file that agent
    // authoring and intent sync hold during workspace writes.
    let ws_folder = @core.FolderPath(proj_dir, test_platform())
    let locks_folder = place.options().folder.base().locks()
    @fs.mkdir(
      locks_folder.to_string(),
      recursive=true,
      allow_exist=true,
      permission=private_folder_mode,
    )
    let lock_key = "ws-" + canonical_lock_key_of(ws_folder)
    let lock_fp = @core.FolderPath::resolve(
      canonical_lock_filename(lock_key),
      locks_folder,
    )
    let writer_lock = @fs.open(
      lock_fp.to_string(),
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=private_file_mode,
    )
    writer_lock.lock(Exclusive)
    let reply_ref : Ref[@app.LedgerDiscoveryReply?] = Ref(None)
    @async.with_task_group(group => {
      let handoff_task = group.spawn(() => {
        reply_ref.val = Some(
          running.call(@app.record_ledger_handoff, {
            project: project_id,
            workspace: None,
            discovery_id: disc_id,
            revision: @app.WireRevisionNumber(1),
            expected_source_digest: None,
            evidence_refs: [@app.WireEvidenceRef("gate:ready:verified")],
            producer: @app.WireProducerRef("pm:alex"),
            rationale: @app.WireRationale("Concurrent handoff attempt"),
          }),
        )
      })
      // Let the RPC enter and block on the canonical workspace lock, then
      // mutate the document while holding the writer lock before releasing.
      @async.sleep(150)
      let completed_while_locked = reply_ref.val is Some(_)
      @fs.write_file(
        doc_file,
        "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nMutated by concurrent writer.\n",
        create_mode=CreateOrTruncate,
      )
      writer_lock.unlock()
      writer_lock.close()
      handoff_task.wait()
      let show_reply = running.call(@app.show_ledger_discovery, {
        project: project_id,
        discovery_id: disc_id,
      })
      let handoff_count = match show_reply {
        Ready(detail~) => detail.handoffs.length()
        _ => -1
      }
      @expect.expect_all(s => {
        s.expect(completed_while_locked).to_equal(false)
        s
        .expect(reply_ref.val is Some(Refused(code=StaleSourceDigest, ..)))
        .to_be_true()
        s.expect(handoff_count).to_equal(0)
      })
    })
  })
}

///|
async test "group 2 ledger links RPCs enforce distinct counts, cross-project boundaries, unknown outcomes, and dispute gate refusal" {
  with_server(async fn(place, running) {
    let proj_a_dir = below(place.folder, "search-proj")
    let proj_b_dir = below(place.folder, "other-proj")
    @fs.mkdir(below(proj_a_dir, "kb/search"), recursive=true, allow_exist=true)
    @fs.mkdir(proj_b_dir, recursive=true, allow_exist=true)
    @fs.write_file(
      below(proj_a_dir, "kb/search/offline-search.md"),
      "---\nkind: intent\nid: offline-search\nproduct: urn:mc:product:search\nstatus: ready\n---\n\n# Offline Search\n\n## Summary\n\nReady for delivery.\n",
      create_mode=CreateOrTruncate,
    )
    let proj_a = running.call(@app.add_project, {
        path: proj_a_dir,
        title: None,
        caption: None,
      }).project.id
    let proj_b = running.call(@app.add_project, {
        path: proj_b_dir,
        title: None,
        caption: None,
      }).project.id

    // Register epic, sprint, feature push, and shared campaign.
    let eff_specs : Array[(String, @app.WireEffortKind, String)] = [
      ("epic-search", Epic, "Offline Search Epic"),
      ("sprint-14", Sprint, "Sprint 14"),
      ("push-q3", Workstream, "Q3 Feature Push"),
      ("camp-offline", Campaign, "Offline Search Campaign"),
    ]
    for spec in eff_specs {
      let (eid, ek, title) = spec
      let rep = running.call(@app.register_ledger_effort, {
        project: proj_a,
        effort_id: @app.WireEffortId(eid),
        effort_kind: ek,
        title: @app.WireDiscoveryTitle(title),
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("rev-1"),
        effective_at: None,
        rationale: @app.WireRationale("Register planning group"),
      })
      @expect.expect(rep is Ready(..)).to_be_true()
    }

    let camp_ref = @app.WireLedgerEntityRef::Effort(
      project=proj_a,
      effort_id=@app.WireEffortId("camp-offline"),
      effort_kind=Campaign,
    )
    let epic_ref = @app.WireLedgerEntityRef::Effort(
      project=proj_a,
      effort_id=@app.WireEffortId("epic-search"),
      effort_kind=Epic,
    )
    let sprint_ref = @app.WireLedgerEntityRef::Effort(
      project=proj_a,
      effort_id=@app.WireEffortId("sprint-14"),
      effort_kind=Sprint,
    )
    let push_ref = @app.WireLedgerEntityRef::Effort(
      project=proj_a,
      effort_id=@app.WireEffortId("push-q3"),
      effort_kind=Workstream,
    )
    let run1_ref = @app.WireLedgerEntityRef::LiveRun(
      project=proj_a,
      run_id=@app.LiveRunId("run-1"),
    )
    let run2_ref = @app.WireLedgerEntityRef::LiveRun(
      project=proj_a,
      run_id=@app.LiveRunId("run-2"),
    )
    let pr_lib = @app.WireLedgerEntityRef::PullRequest(
      project=proj_a,
      forge=@app.WireForgeHost("github.com"),
      repository=@app.WireRepositorySlug("acme/search-lib"),
      number=@app.WirePullRequestNumber(12),
    )
    let pr_cli = @app.WireLedgerEntityRef::PullRequest(
      project=proj_a,
      forge=@app.WireForgeHost("github.com"),
      repository=@app.WireRepositorySlug("acme/search-cli"),
      number=@app.WirePullRequestNumber(12),
    )

    // Cross-project link is refused.
    let cross_rep = running.call(@app.add_ledger_link, {
      project: proj_a,
      link_id: @app.WireLinkId("l-cross"),
      from_ref: camp_ref,
      to_ref: WorkItem(
        project=proj_b,
        work_item_id=@app.WireWorkItemKey("foreign-1"),
      ),
      relation: ContributesTo,
      producer: @app.WireProducerRef("pm:alex"),
      source: @app.WireSourceAuthorityId("mission-control"),
      source_revision: @app.WireSourceRevision("rev-1"),
      effective_at: None,
      rationale: @app.WireRationale("Should fail cross project"),
    })
    @expect.expect(cross_rep is Refused(code=CrossProjectBoundary, ..)).to_be_true()

    // Connect overlapping diamond paths + 2 runs + 2 PR #12s in 2 repos.
    let links_to_add : Array[
      (
        String,
        @app.WireLedgerEntityRef,
        @app.WireLedgerEntityRef,
        @app.WireLinkRelation,
      ),
    ] = [
      ("l-c-e", camp_ref, epic_ref, ContributesTo),
      ("l-c-s", camp_ref, sprint_ref, ContributesTo),
      ("l-e-p", epic_ref, push_ref, ContributesTo),
      ("l-s-p", sprint_ref, push_ref, ContributesTo),
      ("l-r1-c", run1_ref, camp_ref, ExecutesFor),
      ("l-r2-c", run2_ref, camp_ref, ExecutesFor),
      ("l-r1-lib", run1_ref, pr_lib, ProducesArtifact),
      ("l-r2-cli", run2_ref, pr_cli, ProducesArtifact),
    ]
    for item in links_to_add {
      let (lid, from_ref, to_ref, relation) = item
      let rep = running.call(@app.add_ledger_link, {
        project: proj_a,
        link_id: @app.WireLinkId(lid),
        from_ref,
        to_ref,
        relation,
        producer: @app.WireProducerRef("pm:alex"),
        source: @app.WireSourceAuthorityId("mission-control"),
        source_revision: @app.WireSourceRevision("rev-1"),
        effective_at: None,
        rationale: @app.WireRationale("Connect work and delivery"),
      })
      @expect.expect(rep is Ready(..)).to_be_true()
    }

    // Forge authoritatively observes PR #12 in search-lib is Open, while an agent
    // claims Merged -> discrepancy raised.
    let pr_lib_ref : @app.WirePullRequestRef = {
      project: proj_a,
      forge: @app.WireForgeHost("github.com"),
      repository: @app.WireRepositorySlug("acme/search-lib"),
      number: @app.WirePullRequestNumber(12),
    }
    let forge_obs = running.call(@app.record_ledger_observation, {
      project: proj_a,
      observation: PullRequestStateObserved(
        pr=pr_lib_ref,
        state=Open,
        authoritative=true,
      ),
      producer: @app.WireProducerRef("forge:github"),
      source: @app.WireSourceAuthorityId("github.com"),
      source_revision: @app.WireSourceRevision("pr12-head-1"),
      effective_at: None,
      rationale: @app.WireRationale("Authoritative forge state"),
    })
    let claim_obs = running.call(@app.record_ledger_observation, {
      project: proj_a,
      observation: PullRequestStateObserved(
        pr=pr_lib_ref,
        state=Merged,
        authoritative=false,
      ),
      producer: @app.WireProducerRef("agent:worker-1"),
      source: @app.WireSourceAuthorityId("agent-note"),
      source_revision: @app.WireSourceRevision("claim-1"),
      effective_at: None,
      rationale: @app.WireRationale("Premature merge claim"),
    })
    // Cross-project RunOutcomeObserved MUST also be refused!
    let cross_run_obs = running.call(@app.record_ledger_observation, {
      project: proj_a,
      observation: RunOutcomeObserved(
        run={ project: proj_b, run_id: @app.LiveRunId("run-foreign"), },
        outcome=Succeeded,
      ),
      producer: @app.WireProducerRef("ci:runner"),
      source: @app.WireSourceAuthorityId("mission-control"),
      source_revision: @app.WireSourceRevision("rev-1"),
      effective_at: None,
      rationale: @app.WireRationale("Should fail cross-project"),
    })
    let disputed_fact_id = match claim_obs {
      Ready(view~) => {
        @expect.expect(view.discrepancies.length()).to_equal(1)
        @expect.expect(view.discrepancies[0].can_authorize_gate).to_be_false()
        view.discrepancies[0].claim_fact_id.to_string()
      }
      _ => fail("expected Ready view with discrepancy")
    }

    // Attempt Ready handoff citing the disputed fact OR the disputed PR entity -> MUST BE REFUSED!
    let disc_id = @app.WireDiscoveryId("offline-search")
    let _ = running.call(@app.record_ledger_discovery, {
      project: proj_a,
      discovery_id: disc_id,
      title: @app.WireDiscoveryTitle("Offline Search"),
      producer: @app.WireProducerRef("researcher:maya"),
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      rationale: @app.WireRationale("Initial idea"),
    })
    let _ = running.call(@app.record_ledger_revision, {
      project: proj_a,
      workspace: None,
      discovery_id: disc_id,
      source_ref: @app.WireSourceRef("kb/search/offline-search.md"),
      source_digest: None,
      intent_uri: None,
      status: None,
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Ready spec"),
    })
    let disputed_handoff = running.call(@app.record_ledger_handoff, {
      project: proj_a,
      workspace: None,
      discovery_id: disc_id,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: None,
      evidence_refs: [@app.WireEvidenceRef(disputed_fact_id)],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Try using disputed fact for gate"),
    })
    let disputed_entity_handoff = running.call(@app.record_ledger_handoff, {
      project: proj_a,
      workspace: None,
      discovery_id: disc_id,
      revision: @app.WireRevisionNumber(1),
      expected_source_digest: None,
      evidence_refs: [@app.WireEvidenceRef("pr:github.com/acme/search-lib#12")],
      producer: @app.WireProducerRef("pm:alex"),
      rationale: @app.WireRationale("Try using disputed PR ref for gate"),
    })
    // Query push-q3 distinct counts via show_ledger_links.
    let push_view = running.call(@app.show_ledger_links, {
      project: proj_a,
      effort_id: Some(@app.WireEffortId("push-q3")),
    })
    @expect.expect_all(s => {
      s.expect(forge_obs is Ready(..)).to_be_true()
      s
      .expect(cross_run_obs is Refused(code=CrossProjectBoundary, ..))
      .to_be_true()
      s
      .expect(disputed_handoff is Refused(code=GateNotSatisfied, ..))
      .to_be_true()
      s
      .expect(disputed_entity_handoff is Refused(code=GateNotSatisfied, ..))
      .to_be_true()
      s
      .expect(
        match push_view {
          Ready(view~) =>
            view.efforts.length() == 1 &&
            view.efforts[0].distinct_run_count == 2 &&
            view.efforts[0].distinct_pull_request_count == 2 &&
            view.efforts[0].distinct_merged_pr_count == 0
          _ => false
        },
      )
      .to_be_true()
    })
  })
}

///|
async test "g_links store operations refuse sibling escaping symlink inside streams directory" {
  with_server(async fn(place, _running) {
    let root = below(place.folder, "ledger-links-symlink")
    let ledger_dir = @core.FolderPath(
      below(root, "private-ledger"),
      test_platform(),
    )
    let outside_dir = below(root, "outside-workspace")
    @fs.mkdir(outside_dir, recursive=true, allow_exist=true)
    let escape_target = below(outside_dir, "escape.jsonl")
    @fs.write_file(escape_target, "", create_mode=CreateOrTruncate)
    let project = @app.ProjectId("urn:mc:proj:symlink-11223344")
    let streams_dir = ledger_dir
      .child("projects")
      .child(@workflow_ledger.project_store_dir_name(project))
      .child("streams")
    @fs.mkdir(streams_dir.to_string(), recursive=true, allow_exist=true)
    let evil_link = streams_dir.child("evil.jsonl").to_string()
    let link_created = try {
      let status = @process.run("ln", ["-s", escape_target, evil_link])
      status == 0
    } catch {
      _ => false
    }
    if link_created {
      let ws_root = @core.FolderPath(outside_dir, test_platform())
      let ts = @app.UnixMillis(1_765_700_000_000L)
      let store : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
        ledger_dir~,
        workspace_roots=() => [ws_root],
        now=() => ts,
      )
      let read_res : Result[
        ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
        WorkflowLedgerStoreError,
      ] = Ok(store.read_links_stream(project)) catch { err => Err(err) }
      let append_res : Result[Int64, WorkflowLedgerStoreError] = Ok(
        store.append_links(project, NoStream, []),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s
        .expect(
          read_res is Err(LedgerStoreInsideGitRepository(..)) ||
          read_res is Err(LedgerStorePathEscapesRoot(..)),
        )
        .to_be_true()
        s
        .expect(
          append_res is Err(LedgerStoreInsideGitRepository(..)) ||
          append_res is Err(LedgerStorePathEscapesRoot(..)),
        )
        .to_be_true()
      })
      store.close()
    }
  })
}

///|
/// A version after this one can record a kind that this version does not know.
/// One such record does not hide the other records of the project, and a damaged
/// record is a corrupt record.
async test "the private ledger reads the kinds of a later version and refuses a damaged kind" {
  with_server(async fn(place, _running) {
    let root = below(place.folder, "ledger-later-kinds")
    @fs.mkdir(root, recursive=true, allow_exist=true)
    let ledger_dir = @core.FolderPath(
      below(root, "private-ledger"),
      test_platform(),
    )
    let project = @app.ProjectId("urn:mc:proj:later-11223344")
    let ts = @app.UnixMillis(1_765_700_000_000L)
    let clock = () => ts
    let open_store : () -> &WorkflowLedgerStore = () => {
      JsonlWorkflowLedgerStore(ledger_dir~, workspace_roots=() => [], now=clock)
    }
    let planned : @app.WireEffortKind = @json.from_json(
      @json.parse("{\"Planned\":{\"quarter\":4}}"),
    )
    let kinds : ReadOnlyArray[(String, @app.WireEffortKind)] = [
      ("E1", Epic),
      ("E2", @app.WireEffortKind::of_text("Roadmap")),
      ("E3", planned),
    ]
    let events : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] = kinds.map(entry => {
      EffortRegistered(
        fact_id=@workflow_ledger.FactId("f-\{entry.0}"),
        project~,
        effort_id=@workflow_ledger.EffortId(entry.0),
        kind=@workflow_ledger.EffortKind::of_wire(entry.1),
        title=@workflow_ledger.DiscoveryTitle("Title \{entry.0}"),
        provenance=@workflow_ledger.ObservationProvenance(
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          source=@workflow_ledger.SourceAuthorityId("mission-control"),
          source_revision=@workflow_ledger.SourceRevision("rev-1"),
          observed_at=ts,
          effective_at=None,
          rationale=@workflow_ledger.Rationale("A later version"),
        ),
      )
    })
    let store = open_store()
    let _ = store.append_links(project, NoStream, events)
    store.close()
    let again = open_store()
    let stored = again.read_links_stream(project)
    again.close()
    assert_eq(stored.map(item => item.event()), events)

    let streams_dir = ledger_dir
      .child("projects")
      .child(@workflow_ledger.project_store_dir_name(project))
      .child("streams")
    let mut damaged = false
    for name in @fs.readdir(streams_dir.to_string()) {
      let file = streams_dir.child(name).to_string()
      let text = @fs.read_file(file).text()
      if text.contains("\"Roadmap\"") {
        @fs.write_file(
          file,
          text.replace(
            old="\"Roadmap\"",
            new="{\"Declared\":{\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
          ),
          create_mode=CreateOrTruncate,
        )
        damaged = true
      }
    }
    assert_true(damaged)
    let corrupt = open_store()
    let read : Result[
      ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
      WorkflowLedgerStoreError,
    ] = Ok(corrupt.read_links_stream(project)) catch { err => Err(err) }
    corrupt.close()
    guard read is Err(LedgerCorruptEvent(reason~, ..)) else {
      fail("the damaged record was read")
    }
    assert_true(reason.contains("iri"))
  })
}

///|
/// The server keeps the store open. A file that becomes damaged under it has a
/// precise error, and a good file is readable again without a restart.
async test "an open ledger names a record that became damaged, and reads the file after a repair" {
  with_server(async fn(place, _running) {
    let root = below(place.folder, "ledger-changed-file")
    @fs.mkdir(root, recursive=true, allow_exist=true)
    let ledger_dir = @core.FolderPath(
      below(root, "private-ledger"),
      test_platform(),
    )
    let project = @app.ProjectId("urn:mc:proj:changed-11223344")
    let ts = @app.UnixMillis(1_765_700_000_000L)
    let store : &WorkflowLedgerStore = JsonlWorkflowLedgerStore(
      ledger_dir~,
      workspace_roots=() => [],
      now=() => ts,
    )
    let names : ReadOnlyArray[String] = ["E1", "E2", "E3"]
    let events : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] = names.map(name => {
      EffortRegistered(
        fact_id=@workflow_ledger.FactId("f-\{name}"),
        project~,
        effort_id=@workflow_ledger.EffortId(name),
        kind=@workflow_ledger.EffortKind::of_wire(Epic),
        title=@workflow_ledger.DiscoveryTitle("Title \{name}"),
        provenance=@workflow_ledger.ObservationProvenance(
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          source=@workflow_ledger.SourceAuthorityId("mission-control"),
          source_revision=@workflow_ledger.SourceRevision("rev-1"),
          observed_at=ts,
          effective_at=None,
          rationale=@workflow_ledger.Rationale("A record of the test"),
        ),
      )
    })
    let _ = store.append_links(project, NoStream, events)
    let streams_dir = ledger_dir
      .child("projects")
      .child(@workflow_ledger.project_store_dir_name(project))
      .child("streams")
    guard @fs.readdir(streams_dir.to_string()) is [name] else {
      fail("not one file")
    }
    let file = streams_dir.child(name).to_string()
    let good = @fs.read_file(file).text()
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    let cut = lines.mapi((index, line) => {
      if index == 1 {
        line.split(",").take(2).collect().join(",")
      } else {
        line
      }
    })
    @fs.write_file(file, cut.join("\n"), create_mode=CreateOrTruncate)
    let read : Result[
      ReadOnlyArray[@workflow_ledger.StoredLinkEvent],
      WorkflowLedgerStoreError,
    ] = Ok(store.read_links_stream(project)) catch { err => Err(err) }
    guard read is Err(LedgerCorruptFile(reason~, ..) as err) else {
      fail("the damaged file was read")
    }
    assert_true(reason.contains("line 2"))
    assert_true(err.for_person().0 is Damaged)

    @fs.write_file(file, good, create_mode=CreateOrTruncate)
    assert_eq(
      store.read_links_stream(project).map(item => item.event()),
      events,
    )
    store.close()
  })
}
