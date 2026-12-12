///|
fn subscription(
  source : @sources.Source,
  id~ : String = "run",
) -> @sources.Subscription raise {
  @sources.Subscription(
    @app.ProjectId("urn:mc:proj:tools-01234567"),
    @app.LiveRunId(id),
    source,
    [@sources.Recipient("wf/b", "rev-2"), @sources.Recipient("wf/a", "rev-1")],
    @app.UnixMillis::zero(),
  )
}

///|
fn records(
  sub : @sources.Subscription,
  time : @app.UnixMillis,
) -> ReadOnlyArray[@runs.LiveRunEvent] raise {
  let stage = @app.WireStageId("review")
  let step = @app.WireStepId("verify")
  let model = @app.WireExactModelSelector(
    provider="claude",
    id="claude-sonnet-4.6",
  )
  let policy = @runs.level_policy_from_wire({
    default_model: Some(model),
    allow: [],
    exclude: [],
    different_family_from: [],
    different_model_from: [],
    rego_source: None,
  })
  let stack = @runs.compose_policy_stack(run_layers=[
    @runs.make_policy_layer("run", policy),
  ])
  let catalog = @runs.default_model_catalog()
  guard @runs.evaluate_model_policy(
      catalog~,
      available=[@runs.exact_selector_from_wire(model)],
      stack~,
    )
    is Selected(selected) else {
    fail("selection")
  }
  guard @runs.evaluate_model_policy(catalog~, available=[], stack~)
    is Blocked(blocked) else {
    fail("blocked")
  }
  [
    RunStarted(
      project=sub.project,
      run_id=sub.run,
      binding=@app.LiveRunBinding(level=Change, branch=@app.LineName("feat/a")),
      workflow=@app.WireWorkflowName("flow"),
      workflow_digest=@app.WorkflowDigest("sha256:" + @runs.sha256_hex(b"wf")),
      initial_triggers=[],
      stage=@app.WireStageId("start"),
      step=None,
      policy=None,
      started_at=time,
    ),
    StageAdvanced(
      from_stage=@app.WireStageId("start"),
      to_stage=stage,
      step=Some(step),
      gate_satisfied=None,
      advanced_at=time,
    ),
    StepExecutionRecorded(
      stage~,
      step~,
      actor=None,
      outcome=Succeeded,
      detail=None,
      audit=selected.audit(),
      recorded_at=time,
    ),
    StepBlocked(
      action_item_id=@app.ActionItemId("blk-1"),
      stage~,
      step~,
      actor=None,
      blocked_item=blocked,
      blocked_at=time,
    ),
    BlockedActionResolved(
      action_item_id=@app.ActionItemId("blk-1"),
      resolution="ok",
      resolved_at=time,
    ),
    RunCompleted(completed_at=time),
  ]
}

///|
priv struct SourceWorld {
  attempts : Array[@sources.Handoff]
  mut expected : Int32
}

///|
impl @moonspec.World for SourceWorld with fn configure(self, setup) {
  setup.given0("a run with a complete stream of supported records", () => {
    self.expected = records(subscription(Stream(1)), @app.UnixMillis(4000)).length()
  })
  setup.when0("the first delivery receives no acknowledgement", () => {
    guard self.attempts.length() == self.expected else {
      fail("missing handoff: \{self.attempts.length()}")
    }
    @expect.expect(self.attempts[0]).to_equal(self.attempts[1])
  })
  setup.then0(
    "restart presents the same first occurrence and all later occurrences in order",
    () => {
      let delivered = self.attempts[1:]
      @expect.expect_all(s => {
        s
        .expect(delivered.map(h => h.observation.event))
        .to_equal([
          Started,
          StageEntered("review"),
          StepRecorded("verify"),
          Blocked,
          Completed,
        ])
        s
        .expect(delivered.map(h => h.observation.occurrence))
        .to_equal(["stream/1", "stream/2", "stream/3", "stream/4", "stream/6"])
        s
        .expect(
          delivered
          .iter()
          .all(h => h.observation.at_ms == 4000 && h.recipients.length() == 2),
        )
        .to_equal(true)
      })
    },
  )
}

///|
async fn temp_folder() -> @core.FolderPath {
  @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-sources-")),
    @server.machine_platform(),
  )
}

///|
async test "restart delivers the whole pinned set with the original occurrence IDs" {
  let folder = temp_folder()
  defer @server.remove_tree(folder)
  let worktree = folder.child("work")
  @fs.mkdir(worktree.to_string())
  let at = @app.UnixMillis(4000)
  let store : &@server.LiveRunStore = @server.InMemoryLiveRunStore(now=() => at)
  let sub = subscription(Stream(1))
  ignore(store.append(sub.project, sub.run, NoStream, records(sub, at)))
  let attempts = []
  let start = fn(fresh : Bool) {
    let binding : @server.TriggerBinding = {
      subscription: sub,
      worktree,
      fresh,
    }
    let ports = @server.TriggerSourcePorts(bindings=() => [binding], accept=h => {
      attempts.push(h)
      !fresh
    })
    @server.TriggerObserver(
      ports,
      store,
      folder.child("state"),
      @server.FakeMachine(),
      roots=() => [worktree],
    )
  }
  start(true).poll(at)
  let restarted = start(false)
  restarted.poll(@app.UnixMillis(10000))
  restarted.poll(@app.UnixMillis(20000))
  @moonspec.run_or_fail(
    () => SourceWorld::{ attempts, expected: 0, },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::File(
        "triggers-acceptance/features/sources.feature",
      ),
    ]),
  )
}

///|
test "a gap or an incompatible checkpoint cannot reset a stream" {
  let sub = subscription(Stream(3))
  let now = @app.UnixMillis(1234)
  let old = @sources.Checkpoint(sub)
  let event : @runs.StoredLiveRunEvent = {
    sequence: 3,
    recorded_at: now,
    event: RunCancelled(cancelled_at=now, reason=None),
  }
  try old.advance(sub, Records([{ ..event, sequence: 4, }]), now) catch {
    BrokenStream(3) => ()
    err => raise err
  } noraise {
    _ => fail("gap")
  }
  let next = old.advance(sub, Records([event]), now)
  @expect.expect(next.pending().map(h => h.observation.event)).to_equal(
    Some(Cancelled),
  )
  try
    @sources.Checkpoint::restore(
      sub,
      next.encode().replace(old="\"version\":1", new="\"version\":2"),
    )
  catch {
    InvalidCheckpoint => ()
    err => raise err
  } noraise {
    _ => fail("future version")
  }
}
