// White-box tests for `LiveRunStore`, `JsonlLiveRunStore`,
// `InMemoryLiveRunStore`, and `LiveRunService` (design LRUN-1..5):
// - Pre-open real-path Git containment (direct repo + symlink escape, zero bytes written)
// - Torn-tail recovery
// - Unknown future `schema_version: 2` refusal preserving raw file untouched on disk
// - Shared `LiveRunStore` contract suite across both `JsonlLiveRunStore` and `InMemoryLiveRunStore`
//   (including hyphen-ambiguous projects, case-variant run IDs, temp-file skipping, and
//   concurrent appends observed via `stream_version` + `read_stream_from`)
// - Deterministic concurrent barrier test forcing parent completion vs child creation race
// - Many-run incremental-cache performance test.

///|
async fn live_run_temp_folder(prefix : String) -> @core.FolderPath {
  @core.FolderPath(@fs.realpath(@fs.tmpdir(prefix~)), test_platform())
}

///|
fn wb_sample_start_event(
  project : @app.ProjectId,
  run_id : @app.LiveRunId,
  now : @app.UnixMillis,
) -> @runs.LiveRunEvent raise {
  RunStarted(
    project~,
    run_id~,
    binding=@app.LiveRunBinding(
      level=Campaign,
      work_item=@app.WorkItemRef("issue#117"),
    ),
    workflow=@app.WireWorkflowName("openspec-sdlc-v1"),
    workflow_digest=@app.WorkflowDigest("sha256:" + "a".repeat(64)),
    initial_triggers=[],
    stage=@app.WireStageId("explore"),
    step=None,
    policy=None,
    started_at=now,
  )
}

///|
fn wb_fixed_clock(ms : Int64) -> () -> @app.UnixMillis {
  let ts = @app.UnixMillis(ms) catch { _ => abort("valid unix millis") }
  () => ts
}

///|
async fn run_shared_store_contract(store : &LiveRunStore) -> Unit {
  let now = @app.UnixMillis(1_700_000_000_000L)
  let p_a = @app.ProjectId("urn:mc:proj:a")
  let p_ab = @app.ProjectId("urn:mc:proj:a-b")
  let r_bc = @app.LiveRunId("b-c")
  let r_c = @app.LiveRunId("c")
  let r_upper = @app.LiveRunId("RunA")
  let r_lower = @app.LiveRunId("runa")

  // Empty stream has version None and empty read.
  assert_eq(store.stream_version(p_a, r_bc), None)
  assert_eq(store.read_stream_from(p_a, r_bc, 1L).length(), 0)
  assert_eq(store.list_project_runs(p_a).length(), 0)

  // Append hyphen-ambiguous and case-variant streams.
  let v1 = store.append(p_a, r_bc, @eventing.ExpectedVersion::NoStream, [
    wb_sample_start_event(p_a, r_bc, now),
  ])
  assert_eq(v1, 1L)
  let v2 = store.append(p_ab, r_c, @eventing.ExpectedVersion::NoStream, [
    wb_sample_start_event(p_ab, r_c, now),
  ])
  assert_eq(v2, 1L)
  ignore(
    store.append(p_a, r_upper, @eventing.ExpectedVersion::NoStream, [
      wb_sample_start_event(p_a, r_upper, now),
    ]),
  )
  ignore(
    store.append(p_a, r_lower, @eventing.ExpectedVersion::NoStream, [
      wb_sample_start_event(p_a, r_lower, now),
    ]),
  )

  // Project isolation & deterministic sorted listing.
  assert_eq(store.list_project_runs(p_a), [r_upper, r_bc, r_lower])
  assert_eq(store.list_project_runs(p_ab), [r_c])

  // Optimistic concurrency rejects stale expected version.
  let conflict = try {
    ignore(
      store.append(p_a, r_bc, @eventing.ExpectedVersion::NoStream, [
        RunCompleted(completed_at=now),
      ]),
    )
    false
  } catch {
    VersionConflict(..) => true
    _ => false
  }
  assert_true(conflict)

  // Incremental reads under concurrent appends observe committed frames cleanly.
  let adv1 : @runs.LiveRunEvent = StageAdvanced(
    from_stage=@app.WireStageId("explore"),
    to_stage=@app.WireStageId("propose"),
    step=None,
    gate_satisfied=None,
    advanced_at=now,
  )
  let adv2 : @runs.LiveRunEvent = StageAdvanced(
    from_stage=@app.WireStageId("propose"),
    to_stage=@app.WireStageId("implement"),
    step=None,
    gate_satisfied=None,
    advanced_at=now,
  )
  let ver3 = store.append(
    p_a,
    r_bc,
    @eventing.ExpectedVersion::Exact(@eventing.StreamVersion(1L)),
    [adv1, adv2],
  )
  assert_eq(ver3, 3L)
  assert_eq(store.stream_version(p_a, r_bc), Some(3L))
  let tail = store.read_stream_from(p_a, r_bc, 2L)
  assert_eq(tail.length(), 2)
  assert_eq(tail[0].sequence, 2L)
  assert_eq(tail[1].sequence, 3L)

  // Concurrent appends serialized through with_project_lock.
  @async.with_task_group(group => {
    let t1 = group.spawn(() => {
      store.with_project_lock(p_a, () => {
        let cur = store.stream_version(p_a, r_upper).unwrap()
        let sv = @eventing.StreamVersion(cur) catch {
          _ => raise IoError(operation="sv", reason="invalid version")
        }
        ignore(
          store.append(p_a, r_upper, @eventing.ExpectedVersion::Exact(sv), [
            adv1,
          ]),
        )
      })
    })
    let t2 = group.spawn(() => {
      store.with_project_lock(p_a, () => {
        let cur = store.stream_version(p_a, r_upper).unwrap()
        let sv = @eventing.StreamVersion(cur) catch {
          _ => raise IoError(operation="sv", reason="invalid version")
        }
        ignore(
          store.append(p_a, r_upper, @eventing.ExpectedVersion::Exact(sv), [
            adv2,
          ]),
        )
      })
    })
    t1.wait()
    t2.wait()
  })
  assert_eq(store.stream_version(p_a, r_upper), Some(3L))
  let read_after = store.read_stream_from(p_a, r_upper, 2L)
  assert_eq(read_after.length(), 2)
  assert_eq(read_after[0].sequence, 2L)
  assert_eq(read_after[1].sequence, 3L)
}

///|
async test "shared LiveRunStore contract passes for both InMemoryLiveRunStore and JsonlLiveRunStore" {
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let mem : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  run_shared_store_contract(mem)
  mem.close()

  let root = live_run_temp_folder("mc-lr-contract-")
  defer remove_tree(root)
  let store_dir = root.child("runs")
  let jsonl = JsonlLiveRunStore(runs_dir=store_dir, now=clock)
  let jsonl_iface : &LiveRunStore = jsonl
  run_shared_store_contract(jsonl_iface)

  // Verify orphaned temp/recovery files and project.lock are ignored by list_project_runs.
  let p_a = @app.ProjectId("urn:mc:proj:a")
  let proj_dir = store_dir.child("projects").child("p_a")
  @fs.write_file(
    proj_dir.child("streams").child("orphan.jsonl.recover.1.tmp").to_string(),
    "partial",
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    proj_dir.child("project.lock").to_string(),
    "",
    create_mode=OpenOrCreate,
  )
  assert_eq(jsonl_iface.list_project_runs(p_a).length(), 3)
  jsonl_iface.close()
}

///|
async test "JsonlLiveRunStore refuses store inside Git repo or through symlink and writes zero bytes" {
  let root = live_run_temp_folder("mc-lr-git-contain-")
  defer remove_tree(root)
  let repo = root.child("repo")
  @fs.mkdir(repo.to_string(), recursive=true)
  init_repository(repo.to_string())

  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let rid = @app.LiveRunId("lr-1")

  // 1. Direct path inside Git repo.
  let direct_runs = repo.child("mc-home").child("runs")
  let direct_store : &LiveRunStore = JsonlLiveRunStore(
    runs_dir=direct_runs,
    workspace_roots=() => [repo],
    now=clock,
  )
  let direct_refused = try {
    ignore(
      direct_store.append(proj, rid, @eventing.ExpectedVersion::NoStream, [
        wb_sample_start_event(proj, rid, clock()),
      ]),
    )
    false
  } catch {
    StoreInsideGitRepository(..) => true
    _ => false
  }
  assert_true(direct_refused)
  assert_false(@fs.exists(repo.child("mc-home").to_string()))
  direct_store.close()

  // 2. Symlink outside repo pointing physically inside repo.
  let link_dir = root.child("home-link")
  let symlink_created = try {
    @fs.symlink(target=repo.to_string(), link_dir.to_string())
    true
  } catch {
    // Windows without Developer Mode / SeCreateSymbolicLinkPrivilege may refuse symlink creation.
    _ => false
  }
  if symlink_created {
    let via_link = link_dir.child("escaped-runs")
    let link_store : &LiveRunStore = JsonlLiveRunStore(
      runs_dir=via_link,
      workspace_roots=() => [repo],
      now=clock,
    )
    let link_refused = try {
      ignore(
        link_store.append(proj, rid, @eventing.ExpectedVersion::NoStream, [
          wb_sample_start_event(proj, rid, clock()),
        ]),
      )
      false
    } catch {
      StoreInsideGitRepository(..) => true
      _ => false
    }
    assert_true(link_refused)
    assert_false(@fs.exists(repo.child("escaped-runs").to_string()))
    link_store.close()
  }
}

///|
async test "JsonlLiveRunStore repairs torn tail and preserves unknown schema_version 2 untouched on disk" {
  let root = live_run_temp_folder("mc-lr-recovery-")
  defer remove_tree(root)
  let runs_dir = root.child("runs")
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")
  let rid = @app.LiveRunId("lr-crash")

  let store1 : &LiveRunStore = JsonlLiveRunStore(runs_dir~, now=clock)
  ignore(
    store1.append(proj, rid, @eventing.ExpectedVersion::NoStream, [
      wb_sample_start_event(proj, rid, clock()),
    ]),
  )
  store1.close()

  // Locate stream file under runs/projects/p_payments-11223344/streams/
  let streams_dir = runs_dir
    .child("projects")
    .child(@runs.project_store_dir_name(proj))
    .child("streams")
  let files = @fs.readdir(
    streams_dir.to_string(),
    include_hidden=false,
    include_special=false,
    sort=true,
  )
  assert_eq(files.length(), 1)
  let stream_path = streams_dir.child(files[0]).to_string()

  // 1. Append a truncated torn tail line and re-open -> recovers valid prefix.
  let orig = @fs.read_file(stream_path).binary()
  let torn = Bytes::from_array([..orig, ..@utf8.encode("{\"v\":1,\"partial")])
  @fs.write_file(stream_path, torn, create_mode=CreateOrTruncate)

  let store2 : &LiveRunStore = JsonlLiveRunStore(runs_dir~, now=clock)
  let recovered = store2.read_stream_from(proj, rid, 1L)
  assert_eq(recovered.length(), 1)
  assert_eq(recovered[0].sequence, 1L)
  store2.close()

  // 2. Append a complete valid JSONL frame carrying schema_version: 2 -> fails closed
  //    with UnsupportedEventSchemaVersion and leaves file bytes 100% untouched on disk!
  let intact_after_repair = @fs.read_file(stream_path).binary()
  let stream_name = @runs.run_stream_name(rid)
  let future_line = @utf8.encode(
    "{\"v\":1,\"global_position\":2,\"stream_id\":\"\{stream_name}\",\"stream_version\":2,\"event_id\":\"evt-future-2\",\"event_type\":\"RunCompleted\",\"schema_version\":2,\"recorded_at\":1700000000000,\"payload\":{\"json\":{\"schema_version\":2,\"sequence\":2,\"recorded_at\":\"2026-04-01T12:00:00.000Z\",\"event\":{\"RunCompleted\":{}}}}}\n",
  )
  let with_future = Bytes::from_array([..intact_after_repair, ..future_line])
  @fs.write_file(stream_path, with_future, create_mode=CreateOrTruncate)

  let store3 : &LiveRunStore = JsonlLiveRunStore(runs_dir~, now=clock)
  let saw_unsupported = try {
    ignore(store3.read_stream_from(proj, rid, 1L))
    false
  } catch {
    UnsupportedEventSchemaVersion(found=2, supported=1, ..) => true
    _ => false
  }
  assert_true(saw_unsupported)
  let bytes_after = @fs.read_file(stream_path).binary()
  assert_eq(bytes_after, with_future)
  store3.close()
}

///|
async test "deterministic barrier forces parent completion vs child creation race so at most one succeeds" {
  let root = live_run_temp_folder("mc-lr-race-")
  defer remove_tree(root)
  let ws_dir = root.child("workspace")
  @fs.mkdir(ws_dir.to_string(), recursive=true)
  let runs_dir = root.child("runs")
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")

  let store : &LiveRunStore = JsonlLiveRunStore(
    runs_dir~,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  let svc = LiveRunService(store~, now=clock, publish=(_, _) => ())

  let parent_id = @app.LiveRunId("lr-parent")
  let child_id = @app.LiveRunId("lr-child")
  ignore(
    svc.start_live_run(
      {
        project: proj,
        run_id: Some(parent_id),
        binding: @app.LiveRunBinding(
          level=Campaign,
          work_item=@app.WorkItemRef("issue#117"),
        ),
        workflow: @app.WireWorkflowName("openspec-sdlc-v1"),
        stage: @app.WireStageId("explore"),
        step: None,
        policy: None,
      },
      ws_dir,
    ),
  )

  // Deterministic two-party barrier forcing both tasks past initial setup right
  // before `with_project_lock`.
  let arrived : Ref[Int32] = Ref(0)
  let barrier = @cond_var.Cond()
  svc.before_lock_hook.val = Some(async fn(_tag) noraise {
    arrived.val += 1
    if arrived.val >= 2 {
      barrier.broadcast()
    } else {
      while arrived.val < 2 {
        barrier.wait()
      }
    }
  })

  let (complete_res, child_res) = @async.with_task_group(group => {
    let t_complete = group.spawn(() => {
      let r : Result[@app.LiveRunDetail, Refusal] = Ok(
        svc.advance_live_run(
          {
            project: proj,
            run_id: parent_id,
            action: CompleteRun,
            expected_version: None,
          },
          ws_dir,
        ),
      ) catch {
        err => Err(err)
      }
      r
    })
    let child_binding = @app.LiveRunBinding(level=Wave, parent_run_id=parent_id)
    let child_wf = @app.WireWorkflowName("openspec-sdlc-v1")
    let child_stage = @app.WireStageId("explore")
    let t_child = group.spawn(() => {
      let r : Result[@app.LiveRunDetail, Refusal] = Ok(
        svc.start_live_run(
          {
            project: proj,
            run_id: Some(child_id),
            binding: child_binding,
            workflow: child_wf,
            stage: child_stage,
            step: None,
            policy: None,
          },
          ws_dir,
        ),
      ) catch {
        err => Err(err)
      }
      r
    })
    (t_complete.wait(), t_child.wait())
  })
  svc.before_lock_hook.val = None

  // Exactly one must succeed and the other must fail with a typed rejection!
  let ok_count = (if complete_res is Ok(_) { 1 } else { 0 }) +
    (if child_res is Ok(_) { 1 } else { 0 })
  assert_eq(ok_count, 1)

  // Invariant: NEVER an active child under a completed parent.
  let parent_final = svc.show_live_run(
    { project: proj, run_id: parent_id, },
    ws_dir,
  )
  if parent_final.summary.status is Completed {
    assert_eq(parent_final.children.length(), 0)
  } else {
    assert_eq(parent_final.children.length(), 1)
    assert_eq(parent_final.children[0].summary.run_id, child_id)
  }
  svc.close()
}

///|
async test "many-run incremental projection cache only reads newly appended streams" {
  let root = live_run_temp_folder("mc-lr-cache-")
  defer remove_tree(root)
  let ws_dir = root.child("workspace")
  @fs.mkdir(ws_dir.to_string(), recursive=true)
  let runs_dir = root.child("runs")
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-11223344")

  let store : &LiveRunStore = JsonlLiveRunStore(
    runs_dir~,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  let svc = LiveRunService(store~, now=clock, publish=(_, _) => ())

  let run_count = 20
  for i in 0..<run_count {
    let rid = @app.LiveRunId("lr-run-\{i}")
    ignore(
      svc.start_live_run(
        {
          project: proj,
          run_id: Some(rid),
          binding: @app.LiveRunBinding(
            level=Campaign,
            work_item=@app.WorkItemRef("issue#\{i}"),
          ),
          workflow: @app.WireWorkflowName("openspec-sdlc-v1"),
          stage: @app.WireStageId("explore"),
          step: None,
          policy: None,
        },
        ws_dir,
      ),
    )
  }

  // Warm cache.
  guard svc.list_project_summaries(proj) is Known(all1) else {
    fail("expected Known")
  }
  assert_eq(all1.length(), run_count)
  let reads_after_warm = svc.read_stream_calls.val

  // Second list with zero mutations performs ZERO read_stream_from calls!
  guard svc.list_project_summaries(proj) is Known(all2) else {
    fail("expected Known")
  }
  assert_eq(all2.length(), run_count)
  assert_eq(svc.read_stream_calls.val, reads_after_warm)

  // Mutate exactly 1 run -> next list refreshes ONLY that 1 run (not all 20)!
  ignore(
    store.append(
      proj,
      @app.LiveRunId("lr-run-0"),
      @eventing.ExpectedVersion::Exact(@eventing.StreamVersion(1L)),
      [RunCompleted(completed_at=clock())],
    ),
  )
  guard svc.list_project_summaries(proj) is Known(all3) else {
    fail("expected Known")
  }
  assert_eq(all3.length(), run_count)
  assert_eq(svc.read_stream_calls.val, reads_after_warm + 1)
  svc.close()
}

///|
/// Creates a directory link (NTFS junction via `mklink /J` on Windows, symlink
/// on POSIX) without writing anything to test stdout.
async fn create_dir_link_for_test(
  link_path : String,
  target_path : String,
) -> Bool {
  if @async.platform is Windows {
    let (code, _, _) = @process.collect_output(
      "cmd",
      ["/c", "mklink", "/J", link_path, target_path],
      no_console_window=true,
    )
    code == 0
  } else {
    try {
      @fs.symlink(link_path, target=target_path)
      true
    } catch {
      _ => false
    }
  }
}

///|
async test "deterministic barrier forces parent cancellation vs child creation race in both lock orders" {
  for cancel_first in [true, false] {
    let root = live_run_temp_folder("mc-lr-cancel-race-")
    defer remove_tree(root)
    let runs_dir = root.child("runs")
    let ws_dir = root.child("ws")
    @fs.mkdir(ws_dir.to_string(), recursive=true, allow_exist=true)
    let clock = wb_fixed_clock(1_700_000_000_000L)
    let proj = @app.ProjectId("urn:mc:proj:payments-22334455")
    let parent_id = @app.LiveRunId("lr-camp-cancel")
    let child_id = @app.LiveRunId("lr-wave-cancel")

    let store : &LiveRunStore = JsonlLiveRunStore(
      runs_dir~,
      workspace_roots=() => [ws_dir],
      now=clock,
    )
    let svc = LiveRunService(store~, now=clock, publish=(_, _) => ())

    // Start parent Campaign run.
    ignore(
      svc.start_live_run(
        {
          project: proj,
          run_id: Some(parent_id),
          binding: @app.LiveRunBinding(
            level=Campaign,
            work_item=@app.WorkItemRef("issue#117"),
          ),
          workflow: @app.WireWorkflowName("openspec-sdlc-v1"),
          stage: @app.WireStageId("explore"),
          step: None,
          policy: None,
        },
        ws_dir,
      ),
    )

    // Deterministic barrier + explicit ordering gate so we deterministically test
    // BOTH lock orders (cancel-first AND child-first).
    let arrived : Ref[Int32] = Ref(0)
    let barrier = @cond_var.Cond()
    let first_done : Ref[Bool] = Ref(false)
    let order_cond = @cond_var.Cond()
    let first_tag = if cancel_first {
      "advance:\{parent_id.to_string()}"
    } else {
      "start:\{child_id.to_string()}"
    }
    svc.before_lock_hook.val = Some(async fn(tag : String) noraise {
      arrived.val += 1
      if arrived.val >= 2 {
        barrier.broadcast()
      } else {
        while arrived.val < 2 {
          barrier.wait()
        }
      }
      if tag != first_tag {
        while !first_done.val {
          order_cond.wait()
        }
      }
    })

    let child_binding = @app.LiveRunBinding(level=Wave, parent_run_id=parent_id)
    let child_wf = @app.WireWorkflowName("openspec-sdlc-v1")
    let child_stage = @app.WireStageId("explore")
    let (cancel_res, child_res) = @async.with_task_group(group => {
      let t_cancel = group.spawn(() => {
        let res : Result[@app.LiveRunDetail, Refusal] = Ok(
          svc.advance_live_run(
            {
              project: proj,
              run_id: parent_id,
              action: CancelRun(reason=Some("abort campaign")),
              expected_version: None,
            },
            ws_dir,
          ),
        ) catch {
          err => Err(err)
        }
        if cancel_first {
          first_done.val = true
          order_cond.broadcast()
        }
        res
      })
      let t_child = group.spawn(() => {
        let res : Result[@app.LiveRunDetail, Refusal] = Ok(
          svc.start_live_run(
            {
              project: proj,
              run_id: Some(child_id),
              binding: child_binding,
              workflow: child_wf,
              stage: child_stage,
              step: None,
              policy: None,
            },
            ws_dir,
          ),
        ) catch {
          err => Err(err)
        }
        if !cancel_first {
          first_done.val = true
          order_cond.broadcast()
        }
        res
      })
      (t_cancel.wait(), t_child.wait())
    })
    svc.before_lock_hook.val = None

    if cancel_first {
      assert_true(cancel_res is Ok(_))
      assert_true(child_res is Err(Refusal(msg)) && msg.contains("Cancelled"))
    } else {
      assert_true(child_res is Ok(_))
      assert_true(
        cancel_res is Err(Refusal(msg)) && msg.contains("OpenChildrenRemain"),
      )
    }
    svc.close()
  }
}

///|
async test "blocked action item IDs remain unique across LiveRunService restarts and resolving one leaves the other open" {
  let root = live_run_temp_folder("mc-lr-restart-blk-")
  defer remove_tree(root)
  let runs_dir = root.child("runs")
  let ws_dir = root.child("ws")
  let wf_dir = ws_dir.child(".mission-control").child("workflows")
  @fs.mkdir(wf_dir.to_string(), recursive=true, allow_exist=true)
  let wf_yaml =
    #|workflow: restart-flow
    #|title: Restart flow
    #|initial: review
    #|stages:
    #|  - id: review
    #|    label: Review
    #|    steps:
    #|      - id: check
    #|        label: Check
  @fs.write_file(
    wf_dir.child("restart-flow.yaml").to_string(),
    wf_yaml,
    create_mode=CreateOrTruncate,
  )

  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-33445566")
  let rid = @app.LiveRunId("lr-restart-blk")
  let def_policy : @app.WirePolicyLayer = {
    default_model: Some(
      @app.WireExactModelSelector(provider="codex", id="gpt-5.4"),
    ),
    allow: [],
    exclude: [],
    different_family_from: [],
    different_model_from: [],
    rego_source: None,
  }

  // Instance 1: start run and trigger first block (available_models = [] -> DefaultUnavailable).
  let store1 : &LiveRunStore = JsonlLiveRunStore(
    runs_dir~,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  let svc1 = LiveRunService(store=store1, now=clock, publish=(_, _) => ())
  let _ = svc1.start_live_run(
    {
      project: proj,
      run_id: Some(rid),
      binding: @app.LiveRunBinding(
        level=Change,
        branch=@app.LineName("feat/restart"),
      ),
      workflow: @app.WireWorkflowName("restart-flow"),
      stage: @app.WireStageId("review"),
      step: None,
      policy: Some(def_policy),
    },
    ws_dir,
  ) catch {
    Refusal(msg) => fail("start_live_run failed: \{msg}")
    err => fail("start_live_run error: \{err}")
  }
  let after_b1 = svc1.record_run_step(
    {
      project: proj,
      run_id: rid,
      stage: @app.WireStageId("review"),
      step: @app.WireStepId("check"),
      actor: None,
      available_models: Some([]),
      outcome: Succeeded,
      detail: None,
      expected_version: None,
    },
    ws_dir,
  ) catch {
    Refusal(msg) => fail("record_run_step #1 failed: \{msg}")
    err => fail("record_run_step #1 error: \{err}")
  }
  assert_eq(after_b1.summary.status, Blocked)
  assert_eq(after_b1.open_blocked_items.length(), 1)
  let id1 = after_b1.open_blocked_items[0].action_item_id
  svc1.close()

  // Simulate full server restart: brand-new JsonlLiveRunStore and LiveRunService on same runs_dir!
  let store2 : &LiveRunStore = JsonlLiveRunStore(
    runs_dir~,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  let svc2 = LiveRunService(store=store2, now=clock, publish=(_, _) => ())
  let after_b2 = svc2.record_run_step(
    {
      project: proj,
      run_id: rid,
      stage: @app.WireStageId("review"),
      step: @app.WireStepId("check"),
      actor: None,
      available_models: Some([]),
      outcome: Succeeded,
      detail: None,
      expected_version: None,
    },
    ws_dir,
  ) catch {
    Refusal(msg) => fail("record_run_step #2 failed: \{msg}")
    err => fail("record_run_step #2 error: \{err}")
  }
  assert_eq(after_b2.summary.status, Blocked)
  assert_eq(after_b2.open_blocked_items.length(), 2)
  let id2 = after_b2.open_blocked_items[1].action_item_id
  assert_true(id1 != id2)

  // Resolving ONLY id1 must leave id2 open and the run Blocked!
  let after_res1 = svc2.advance_live_run(
    {
      project: proj,
      run_id: rid,
      action: ResolveBlockedAction(
        action_item_id=id1,
        resolution="Resolved first block only",
      ),
      expected_version: None,
    },
    ws_dir,
  )
  assert_eq(after_res1.summary.status, Blocked)
  assert_eq(after_res1.open_blocked_items.length(), 1)
  assert_eq(after_res1.open_blocked_items[0].action_item_id, id2)

  // Resolving id2 returns the run to Active.
  let after_res2 = svc2.advance_live_run(
    {
      project: proj,
      run_id: rid,
      action: ResolveBlockedAction(
        action_item_id=id2,
        resolution="Resolved second block",
      ),
      expected_version: None,
    },
    ws_dir,
  )
  assert_eq(after_res2.summary.status, Active)
  assert_eq(after_res2.open_blocked_items.length(), 0)
  svc2.close()
}

///|
async test "JsonlLiveRunStore refuses symlink or junction redirection at runs/projects and p_<id> levels" {
  let root = live_run_temp_folder("mc-lr-subpath-")
  defer remove_tree(root)
  let git_repo = root.child("repo")
  @fs.mkdir(
    git_repo.child(".git").to_string(),
    recursive=true,
    allow_exist=true,
  )
  let repo_trap_projects = git_repo.child("trap-projects")
  let repo_trap_proj = git_repo.child("trap-proj")
  let outside_escape = root.child("outside-escape")
  @fs.mkdir(repo_trap_projects.to_string(), recursive=true, allow_exist=true)
  @fs.mkdir(repo_trap_proj.to_string(), recursive=true, allow_exist=true)
  @fs.mkdir(outside_escape.to_string(), recursive=true, allow_exist=true)

  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-44556677")
  let rid = @app.LiveRunId("lr-trap")

  // Case A: runs/projects redirects into a Git repository.
  let runs_a = root.child("runs-a")
  @fs.mkdir(runs_a.to_string(), recursive=true, allow_exist=true)
  let link_a = runs_a.child("projects").to_string()
  assert_true(create_dir_link_for_test(link_a, repo_trap_projects.to_string()))
  let store_a : &LiveRunStore = JsonlLiveRunStore(
    runs_dir=runs_a,
    workspace_roots=() => [git_repo],
    now=clock,
  )
  let refused_a = try {
    store_a.with_project_lock(proj, () => ())
    false
  } catch {
    StoreInsideGitRepository(..) => true
    _ => false
  }
  assert_true(refused_a)
  let trap_a_entries = @fs.readdir(
    repo_trap_projects.to_string(),
    include_hidden=true,
    include_special=false,
  )
  assert_eq(trap_a_entries.length(), 0)
  store_a.close()

  // Case B: runs/projects/p_<id> redirects into a Git repository.
  let runs_b = root.child("runs-b")
  let projects_b = runs_b.child("projects")
  @fs.mkdir(projects_b.to_string(), recursive=true, allow_exist=true)
  let link_b = projects_b.child(@runs.project_store_dir_name(proj)).to_string()
  assert_true(create_dir_link_for_test(link_b, repo_trap_proj.to_string()))
  let store_b : &LiveRunStore = JsonlLiveRunStore(
    runs_dir=runs_b,
    workspace_roots=() => [git_repo],
    now=clock,
  )
  let refused_b = try {
    ignore(
      store_b.append(proj, rid, @eventing.ExpectedVersion::NoStream, [
        wb_sample_start_event(proj, rid, clock()),
      ]),
    )
    false
  } catch {
    StoreInsideGitRepository(..) => true
    _ => false
  }
  assert_true(refused_b)
  let trap_b_entries = @fs.readdir(
    repo_trap_proj.to_string(),
    include_hidden=true,
    include_special=false,
  )
  assert_eq(trap_b_entries.length(), 0)
  store_b.close()

  // Case C: runs/projects/p_<id> escapes runs_dir to an outside non-Git folder.
  let runs_c = root.child("runs-c")
  let projects_c = runs_c.child("projects")
  @fs.mkdir(projects_c.to_string(), recursive=true, allow_exist=true)
  let link_c = projects_c.child(@runs.project_store_dir_name(proj)).to_string()
  assert_true(create_dir_link_for_test(link_c, outside_escape.to_string()))
  let store_c : &LiveRunStore = JsonlLiveRunStore(
    runs_dir=runs_c,
    workspace_roots=() => [git_repo],
    now=clock,
  )
  let refused_c = try {
    store_c.with_project_lock(proj, () => ())
    false
  } catch {
    StorePathEscapesRoot(..) => true
    _ => false
  }
  assert_true(refused_c)
  let esc_entries = @fs.readdir(
    outside_escape.to_string(),
    include_hidden=true,
    include_special=false,
  )
  assert_eq(esc_entries.length(), 0)
  store_c.close()
}

///|
async test "JsonlLiveRunStore fails closed with zero filesystem writes when .git probe or realpath fails" {
  let root = live_run_temp_folder("mc-lr-probe-fail-")
  defer remove_tree(root)
  let ws_dir = root.child("ws")
  @fs.mkdir(ws_dir.to_string(), recursive=true, allow_exist=true)
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-55667788")
  let rid = @app.LiveRunId("lr-probe-fail")
  let real_probe = os_containment_probe()

  // Case A: `.git` probe returns a permission error -> fails closed with IoError,
  // zero directories created.
  let runs_a = root.child("runs-git-probe-err")
  let fail_git_probe : ContainmentProbe = {
    path_exists: async fn(raw : String) -> Bool raise LiveRunStoreError {
      if raw.has_suffix(".git") {
        raise IoError(operation="stat(\{raw})", reason="Permission denied")
      }
      (real_probe.path_exists)(raw)
    },
    realpath: real_probe.realpath,
  }
  let store_a_concrete = JsonlLiveRunStore(
    runs_dir=runs_a,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  store_a_concrete.probe.val = fail_git_probe
  let store_a : &LiveRunStore = store_a_concrete
  let saw_git_io_err = try {
    store_a.with_project_lock(proj, () => ())
    false
  } catch {
    IoError(reason~, ..) => reason.contains("Permission denied")
    _ => false
  }
  assert_true(saw_git_io_err)
  assert_false(@fs.exists(runs_a.to_string()))
  store_a.close()

  // Case B: workspace `realpath` returns a permission error -> fails closed with
  // IoError (no lexical fallback!), zero directories created.
  let runs_b = root.child("runs-ws-realpath-err")
  let ws_raw = ws_dir.to_string()
  let fail_ws_probe : ContainmentProbe = {
    path_exists: real_probe.path_exists,
    realpath: async fn(raw : String) -> String raise LiveRunStoreError {
      if raw == ws_raw {
        raise IoError(operation="realpath(\{raw})", reason="Access denied")
      }
      (real_probe.realpath)(raw)
    },
  }
  let store_b_concrete = JsonlLiveRunStore(
    runs_dir=runs_b,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  store_b_concrete.probe.val = fail_ws_probe
  let store_b : &LiveRunStore = store_b_concrete
  let saw_ws_io_err = try {
    ignore(
      store_b.append(proj, rid, @eventing.ExpectedVersion::NoStream, [
        wb_sample_start_event(proj, rid, clock()),
      ]),
    )
    false
  } catch {
    IoError(reason~, ..) => reason.contains("Access denied")
    _ => false
  }
  assert_true(saw_ws_io_err)
  assert_false(@fs.exists(runs_b.to_string()))
  store_b.close()
}

///|
async test "LiveRunService restores a verified definition on restart and refuses drift for missing legacy copies" {
  let root = live_run_temp_folder("mc-lr-drift-")
  defer remove_tree(root)
  let runs_dir = root.child("runs")
  let ws_dir = root.child("ws")
  let wf_dir = ws_dir.child(".mission-control").child("workflows")
  @fs.mkdir(wf_dir.to_string(), recursive=true, allow_exist=true)
  let wf_path = wf_dir.child("drift-flow.yaml").to_string()
  let yaml_v1 =
    #|workflow: drift-flow
    #|title: Drift flow v1
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: implement
    #|    label: Implement
    #|    steps:
    #|      - id: build
    #|        label: Build
    #|transitions:
    #|  - from: propose
    #|    to: implement
  @fs.write_file(wf_path, yaml_v1, create_mode=CreateOrTruncate)

  let clock = wb_fixed_clock(1_700_000_000_000L)
  let proj = @app.ProjectId("urn:mc:proj:payments-66778899")
  let rid = @app.LiveRunId("lr-drift-1")
  let store : &LiveRunStore = JsonlLiveRunStore(
    runs_dir~,
    workspace_roots=() => [ws_dir],
    now=clock,
  )
  let svc = LiveRunService(store~, now=clock, publish=(_, _) => ())

  let started = svc.start_live_run(
    {
      project: proj,
      run_id: Some(rid),
      binding: @app.LiveRunBinding(
        level=Change,
        branch=@app.LineName("feat/drift"),
      ),
      workflow: @app.WireWorkflowName("drift-flow"),
      stage: @app.WireStageId("propose"),
      step: None,
      policy: Some({
        default_model: Some(
          @app.WireExactModelSelector(provider="claude", id="claude-sonnet-4.6"),
        ),
        allow: [],
        exclude: [],
        different_family_from: [],
        different_model_from: [],
        rego_source: None,
      }),
    },
    ws_dir,
  )
  assert_false(started.workflow_drifted)

  // Edit workflow YAML on disk between start and advance / record-step
  // (changing transitions/stages so the canonical workflow digest changes).
  let yaml_v2 =
    #|workflow: drift-flow
    #|title: Drift flow v2 (edited after start)
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: implement
    #|    label: Implement
    #|    steps:
    #|      - id: build
    #|        label: Build
    #|  - id: verify
    #|    label: Verify
    #|    steps:
    #|      - id: check
    #|        label: Check
    #|transitions:
    #|  - from: propose
    #|    to: implement
    #|  - from: implement
    #|    to: verify
  @fs.write_file(wf_path, yaml_v2, create_mode=CreateOrTruncate)

  // show_live_run flags workflow_drifted = true.
  let shown = svc.show_live_run({ project: proj, run_id: rid, }, ws_dir)
  assert_true(shown.workflow_drifted)

  // Simulate an upgrade by replaying only the historical run stream.
  let legacy : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  let history = store.read_stream_from(proj, rid, 1L)
  ignore(legacy.append(proj, rid, NoStream, history.map(e => e.event)))
  svc.close()
  let reopened = LiveRunService(
    store=JsonlLiveRunStore(
      runs_dir~,
      workspace_roots=() => [ws_dir],
      now=clock,
    ),
    now=clock,
    publish=(_, _) => (),
  )
  defer @async.protect_from_cancel(() => reopened.close())
  let preserved = reopened.advance_live_run(
    {
      project: proj,
      run_id: rid,
      action: AdvanceStage(
        stage=@app.WireStageId("implement"),
        step=None,
        gate_satisfied=None,
      ),
      expected_version: None,
    },
    ws_dir,
  )
  assert_true(preserved.workflow_drifted)
  assert_eq(preserved.summary.stage.to_string(), "implement")
  let svc = LiveRunService(store=legacy, now=clock, publish=(_, _) => ())
  // advance_live_run (AdvanceStage) fails closed with WorkflowDigestMismatch.
  let adv_refused = try {
    ignore(
      svc.advance_live_run(
        {
          project: proj,
          run_id: rid,
          action: AdvanceStage(
            stage=@app.WireStageId("implement"),
            step=None,
            gate_satisfied=None,
          ),
          expected_version: None,
        },
        ws_dir,
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("WorkflowDigestMismatch")
    _ => false
  }
  assert_true(adv_refused)

  // advance_live_run (NarrowPolicy) fails closed with WorkflowDigestMismatch.
  let narrow_refused = try {
    ignore(
      svc.advance_live_run(
        {
          project: proj,
          run_id: rid,
          action: NarrowPolicy(policy={
            default_model: None,
            allow: [],
            exclude: [@app.WireModelMatcher(id="*-preview*")],
            different_family_from: [],
            different_model_from: [],
            rego_source: None,
          }),
          expected_version: None,
        },
        ws_dir,
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("WorkflowDigestMismatch")
    _ => false
  }
  assert_true(narrow_refused)

  // record_run_step fails closed with WorkflowDigestMismatch.
  let step_refused = try {
    ignore(
      svc.record_run_step(
        {
          project: proj,
          run_id: rid,
          stage: @app.WireStageId("propose"),
          step: @app.WireStepId("design"),
          actor: None,
          available_models: None,
          outcome: Succeeded,
          detail: None,
          expected_version: None,
        },
        ws_dir,
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("WorkflowDigestMismatch")
    _ => false
  }
  assert_true(step_refused)

  // Restoring the exact pinned workflow allows advance + record_run_step to succeed.
  @fs.write_file(wf_path, yaml_v1, create_mode=CreateOrTruncate)
  let advanced = svc.advance_live_run(
    {
      project: proj,
      run_id: rid,
      action: AdvanceStage(
        stage=@app.WireStageId("implement"),
        step=None,
        gate_satisfied=None,
      ),
      expected_version: None,
    },
    ws_dir,
  )
  assert_eq(advanced.summary.stage.to_string(), "implement")
  assert_false(advanced.workflow_drifted)
  svc.close()
}
