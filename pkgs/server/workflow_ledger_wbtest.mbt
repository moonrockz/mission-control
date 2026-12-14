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
