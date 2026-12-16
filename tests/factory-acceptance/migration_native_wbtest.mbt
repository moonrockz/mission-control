///|
/// Native two-clone acceptance test in `tests/factory-acceptance/` verifying
/// that quarterly `factory/<YYYY>-q<1..4>` streams on `__mission-control__`
/// replicate across two clones via `moonrockz/eventing-git@0.6.1` without
/// creating a `factory-ledger` worktree and preserve exact `ResumeBrief`,
/// `PrSummary`, and `FactoryHealth` projections (Wave 5, Task `6.2`).

///|
fn clean_acc_git_env(empty_cfg : String) -> Map[String, String] {
  let env = @env.get_env_vars()
  for k in env.keys().collect() {
    if k.to_upper().has_prefix("GIT_") {
      env.remove(k)
    }
  }
  env["GIT_CONFIG_NOSYSTEM"] = "1"
  env["GIT_CONFIG_GLOBAL"] = empty_cfg
  env["GIT_ATTR_NOSYSTEM"] = "1"
  env["GIT_TERMINAL_PROMPT"] = "0"
  env["GIT_AUTHOR_NAME"] = "Test User"
  env["GIT_AUTHOR_EMAIL"] = "test@example.com"
  env["GIT_COMMITTER_NAME"] = "Test User"
  env["GIT_COMMITTER_EMAIL"] = "test@example.com"
  env
}

///|
async fn run_acc_git_ok(
  cwd : String,
  args : Array[String],
  env : Map[String, String],
) -> String {
  let (code, stdout, stderr) = @process.collect_output(
    "git",
    ["-C", cwd, ..args],
    inherit_env=false,
    extra_env=env,
  )
  if code != 0 {
    let joined = args.join(" ")
    fail("git \{joined} in \{cwd} failed (\{code}): \{stderr.text()}")
  }
  stdout.text().trim().to_owned()
}

///|
async test "two-clone __mission-control__ factory quarterly stream preserves ResumeBrief, PrSummary, and FactoryHealth" {
  let tmp = @async_fs.realpath(@async_fs.tmpdir(prefix="mc-fac-acc-"))
  defer (@async.protect_from_cancel(async fn() {
    @host.remove_tree(@extension.RepositoryPath(tmp)) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let empty_cfg = "\{tmp}/empty-gitconfig"
  @async_fs.write_file(empty_cfg, b"", create_mode=CreateOrTruncate)
  let git_env = clean_acc_git_env(empty_cfg)
  let bare = "\{tmp}/origin.git"
  let clone_a = "\{tmp}/clone-a"
  let clone_b = "\{tmp}/clone-b"
  @async_fs.mkdir(bare)
  ignore(
    run_acc_git_ok(bare, ["init", "--bare", "--initial-branch=main"], git_env),
  )
  let (c1, _, e1) = @process.collect_output(
    "git",
    ["clone", bare, clone_a],
    inherit_env=false,
    extra_env=git_env,
  )
  @expect.expect(c1, label=e1.text()).to_equal(0)
  @async_fs.write_file(
    "\{clone_a}/README.md",
    b"# Repo\n",
    create_mode=CreateOrTruncate,
  )
  ignore(run_acc_git_ok(clone_a, ["add", "README.md"], git_env))
  ignore(run_acc_git_ok(clone_a, ["commit", "-m", "init"], git_env))
  ignore(run_acc_git_ok(clone_a, ["branch", "-M", "main"], git_env))
  ignore(run_acc_git_ok(clone_a, ["push", "-u", "origin", "main"], git_env))
  let (c2, _, e2) = @process.collect_output(
    "git",
    ["clone", bare, clone_b],
    inherit_env=false,
    extra_env=git_env,
  )
  @expect.expect(c2, label=e2.text()).to_equal(0)

  // Encode two factory events into quarterly stream `factory/2026-q4` on `__mission-control__`.
  let cid = @factory.ChangeId("add-state-store")
  let ev1 : @factory.FactoryEvent = ChangeOpened(
    change_id=cid,
    base_branch=@factory.BranchName("main"),
    openspec_change=None,
    required_checks=@factory.RequiredCheckSet([@factory.CheckName("lint")]),
    loop_threshold=@factory.LoopThreshold::default(),
  )
  let ev2 : @factory.FactoryEvent = ChangeClosed(
    outcome=Abandoned(reason=@factory.NonEmptyText("completed")),
  )
  let codec = @factory.factory_event_codec()
  fn encode_env(ver : Int64, ev : @factory.FactoryEvent) -> Bytes raise {
    let enc = codec.encode(ev)
    guard enc.payload() is Json(p) else { fail("expected JSON payload") }
    let j : Json = {
      "schema_version": 1.0,
      "change_id": cid.as_string(),
      "version": ver.to_string(),
      "timestamp_ms": "1790812800000",
      "event_type": enc.event_type().as_string(),
      "event_schema_version": enc.schema_version().to_int().to_double(),
      "payload": p,
    }
    @utf8.encode(j.stringify())
  }

  let branch = @eventing_git.Branch("__mission-control__")
  let journal_a = @eventing_git.Journal(clone_a, branch)
  let sid = @eventing.StreamId("factory/2026-q4")
  let batch = @journal.Batch(
    @journal.BatchId("mig-acc-1"),
    sid,
    @journal.Prefix::empty(),
    [
      @journal.Event(@eventing.EventId("mig-v1-a"), encode_env(1L, ev1)),
      @journal.Event(@eventing.EventId("mig-v2-a"), encode_env(2L, ev2)),
    ],
  )
  ignore(journal_a.append(batch))
  let synced_a = journal_a.sync()
  @expect.expect(synced_a.outcome is Confirmed).to_equal(true)

  // Clean clone_b syncs `__mission-control__` and decodes identical projections!
  let journal_b = @eventing_git.Journal(clone_b, branch)
  let synced_b = journal_b.sync()
  @expect.expect(synced_b.outcome is Confirmed).to_equal(true)
  @expect.expect(@async_fs.exists("\{clone_b}/.git/factory-ledger")).to_equal(
    false,
  )
  let decoded : Array[@factory.IdentifiedEvent] = []
  for entry in synced_b.revision.history.read(sid) {
    for ev in entry.batch.events {
      let parsed = @json.parse(@utf8.decode(ev.payload))
      guard parsed is { "event_type": String(et), "payload": payload_json, .. } else {
        fail("unexpected envelope")
      }
      let dec = codec.decode(
        @eventing.EventType(et),
        @eventing.Payload::Json(payload_json),
      )
      decoded.push(@factory.IdentifiedEvent(event_id=ev.id, event=dec))
    }
  }
  let src_state = @factory.factory_decider().fold([ev1, ev2])
  let dst_state = match
    @factory.validate_change_stream(ReadOnlyArray::from_array(decoded)) {
    Ok(s) => s
    Err(_) => fail("migrated stream failed validation")
  }
  let inputs = @factory.CurrentInputs::empty()
  @expect.expect(
    @factory.project_resume_brief(dst_state, inputs, now_ms=1790812800000L),
  ).to_equal(
    @factory.project_resume_brief(src_state, inputs, now_ms=1790812800000L),
  )
  @expect.expect(
    @factory.project_pr_summary(dst_state, inputs, now_ms=1790812800000L),
  ).to_equal(
    @factory.project_pr_summary(src_state, inputs, now_ms=1790812800000L),
  )
  @expect.expect(
    @factory.fold_factory_health([
      ReadOnlyArray::from_array(decoded.map(e => e.event())),
    ]),
  ).to_equal(@factory.fold_factory_health([[ev1, ev2]]))
}
