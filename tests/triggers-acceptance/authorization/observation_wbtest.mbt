///|
priv struct Observer {
  watch : @server.TriggerWatch
  mut context : @policy.Context
  mut fresh : Bool
  external : @core.FolderPath?
  mut permits : Int32
  stage : @app.WireStageId
}

///|
impl @server.TriggerAccess for Observer with fn caller(self, project, now) {
  if self.watch.project == project && self.context.now == now {
    Some(self.context)
  } else {
    None
  }
}

///|
impl @server.TriggerAccess for Observer with fn for_grant(_, _, _, _, _) {
  None
}

///|
impl @server.TriggerAccess for Observer with fn worker(_, _, _, _) {
  None
}

///|
impl @server.TriggerObservationHost for Observer with fn watches(self) {
  [self.watch]
}

///|
impl @server.TriggerObservationHost for Observer with fn observer(self, _, _, _) {
  Some(self.context)
}

///|
impl @server.TriggerObservationHost for Observer with fn fresh(self, _) {
  self.fresh
}

///|
impl @server.TriggerObservationHost for Observer with fn permit(
  self,
  binding,
  root,
) {
  self.permits += 1
  match root {
    Worktree => Some(binding.worktree)
    External("reports") => self.external
    External(_) => None
  }
}

///|
impl @server.TriggerObservationHost for Observer with fn facts(self, _, _) {
  @plan.Facts::{
    stage: self.stage,
    step: None,
    checks: None,
    health: None,
    artifacts: [],
  }
}

///|
impl @server.TriggerObservationHost for Observer with fn continuity(_, _, _) {
  @sources.Evidence::Unknown
}

///|
impl @server.TriggerObservationHost for Observer with fn report(_, _, _) {
  ()
}

///|
priv struct FileWorld {
  programs : Array[(@sources.Root, Array[async (FileCase) -> Unit])]
  steps : Array[async (FileCase) -> Unit]
}

///|
priv struct FileCase {
  change : async (String, Int64, Int32) -> Unit
  check : async (Int32) -> Unit
  scanned : () -> Int32
  reserved : async () -> Bool
  calls : () -> Int32
}

///|
impl @moonspec.World for FileWorld with fn configure(self, setup) {
  setup.given0("a pinned file rule and a permitted worktree", () => {
    self.programs.push((Worktree, self.steps))
  })
  setup.given0("a pinned file rule and a permitted external report folder", () => {
    self.programs.push((External("reports"), self.steps))
  })
  setup.when0("the folder permission is revoked before a file arrives", () => {
    self.steps.push(f => {
      let count = (f.scanned)()
      (f.change)("report.md", 12000L, 2)
      @expect.expect((f.scanned)()).to_equal(count)
    })
  })
  setup.then0("no check is reserved", () => {
    self.steps.push(f => @expect.expect((f.reserved)()).to_equal(false))
  })
  setup.when0("observation resumes without disclosure permission", () => {
    self.steps.push(f => {
      (f.change)("", 14000L, 3)
      (f.check)(6)
    })
  })
  setup.then0("the check is refused before the provider receives data", () => {
    self.steps.push(f => @expect.expect((f.calls)()).to_equal(0))
  })
  setup.when0("the worker may disclose the next file", () => {
    self.steps.push(f => {
      (f.change)("next.md", 16000L, 3)
      (f.check)(7)
    })
  })
  setup.then0("only the new check runs once", () => {
    self.steps.push(f => @expect.expect((f.calls)()).to_equal(1))
  })
}

///|
async test "folder observation and disclosure under current grants" {
  let programs = []
  @moonspec.run_or_fail(
    () => FileWorld::{ programs, steps: [], },
    @moonspec.RunOptions([
      File("triggers-acceptance/authorization/observation.feature"),
    ]),
  )
  @expect.expect(programs.length()).to_equal(2)
  @expect.expect(programs[0].0 != programs[1].0).to_equal(true)
  for (location, program) in programs {
    @expect.expect(program.length()).to_equal(6)
    exercise_files(program, location)
  }
}

///|
async fn exercise_files(
  steps : Array[async (FileCase) -> Unit],
  location : @sources.Root,
) -> Unit {
  let root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-watch-")),
    @server.machine_platform(),
  )
  defer @server.remove_tree(root)
  let ws = root.child("project")
  @fs.mkdir(ws.to_string())
  let (name, directory, resource) = match location {
    Worktree => ("worktree", ws, "worktree")
    External(name) => {
      let folder = root.child("outside")
      @fs.mkdir(folder.to_string())
      (name, folder, "external/" + name)
    }
  }
  let project = @app.ProjectId("urn:mc:proj:file-observer")
  let run = @app.LiveRunId("run")
  let stage = @app.WireStageId("review")
  let now = @app.UnixMillis(10000L)
  let clock = Ref(now)
  let store : &@server.LiveRunStore = @server.InMemoryLiveRunStore(now=() => {
    clock.val
  })
  let live = @server.LiveRunService(store~, now=() => clock.val, publish=(_, _) => {
    ()
  })
  defer @async.protect_from_cancel(() => live.close())
  let text =
    #|id: scan
    #|on: {event: filesystem.changed, root: worktree, patterns: ["**/*.md"], changes: [added]}
    #|action: {kind: run_check, check: lint}
    #|policy: automatic
  let rule = @workflows.Trigger::parse(
    text.replace(old="root: worktree", new="root: " + name),
  )
  let start : @runs.LiveRunEvent = RunStarted(
    project~,
    run_id=run,
    binding=@app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/observe"),
    ),
    workflow=@app.WireWorkflowName("build"),
    workflow_digest=@app.WorkflowDigest("sha256:" + "a".repeat(64)),
    initial_triggers=[rule],
    stage~,
    step=None,
    policy=None,
    started_at=now,
  )
  ignore(store.append(project, run, NoStream, [start]))
  let execution = @server.TriggerExecution(
    dir=root.child("journal"),
    workspace_roots=() => [ws],
    live_runs=live,
    now=() => clock.val,
  )
  let id = execution.sync_live_run(project, run).snapshot.rules[0].id
  let issuer = @auth.Issuer::parse("host")
  let audience = @auth.Audience::parse("observer")
  let profile : @auth.Profile = { issuer, audience, }
  let owner : @auth.Principal = {
    issuer,
    kind: Person,
    subject: @auth.Subject::parse("owner"),
  }
  let worker = {
    ..owner,
    kind: Service,
    subject: @auth.Subject::parse("observer"),
  }
  let access = profile.from_verified(
    actor=worker,
    audience~,
    start=1L,
    expiry=100L,
  )
  let tenant = @auth.Tenant::parse("demo")
  let folder = @execution.Reference(resource)
  let observe = @auth.Entitlement::parse(@policy.Operation::Observe.name())
  let disclose = @auth.Entitlement::parse(@policy.Operation::Disclose.name())
  let resources = []
  let grants = []
  for i, target in [@policy.Target::Run(run), Trigger(id), Folder(folder)] {
    let resource = @policy.resource(tenant, project, target)
    resources.push((resource, None))
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse(i.to_string()),
        actor=worker,
        resource~,
        entitlement=observe,
      ),
    )
  }
  let run_check = @auth.Entitlement::parse(@policy.Operation::RunCheck.name())
  let lint = @execution.Reference("lint")
  resources.push((@policy.resource(tenant, project, Check(lint)), None))
  for i, target in [@policy.Target::Run(run), Trigger(id), Check(lint)] {
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse("check-" + i.to_string()),
        actor=worker,
        resource=@policy.resource(tenant, project, target),
        entitlement=run_check,
      ),
    )
  }
  grants.push(
    @auth.Grant::new(
      @auth.GrantId::parse("disclosure"),
      actor=worker,
      resource=@policy.resource(tenant, project, Folder(folder)),
      entitlement=disclose,
    ),
  )
  let inspect = @auth.Entitlement::parse(@policy.Operation::Inspect.name())
  let readers = []
  for i, target in [@policy.Target::Run(run), Trigger(id)] {
    readers.push(
      @auth.Grant::new(
        @auth.GrantId::parse("inspect-" + i.to_string()),
        actor=worker,
        resource=@policy.resource(tenant, project, target),
        entitlement=inspect,
      ),
    )
  }
  let context = fn(count : Int32) raise {
    let policy = @auth.Policy::new(
      profile,
      @auth.Revision::parse(count.to_string()),
      entitlements=[observe, disclose, run_check, inspect],
      resources~,
      grants=[..grants[:count], ..readers],
    )
    @policy.Context(
      owner~,
      owner_access=Missing,
      caller=Verified(access),
      authority=Current(policy),
      project~,
      tenant~,
      now=clock.val,
    )
  }
  let host : Observer = {
    watch: { project, run, worktree: ws, },
    context: context(3),
    fresh: true,
    external: if location is External(_) {
      Some(directory)
    } else {
      None
    },
    permits: 0,
    stage,
  }
  let monitored = @server.TriggerExecution(
    dir=root.child("journal"),
    workspace_roots=() => [ws],
    live_runs=live,
    now=() => clock.val,
    access=host,
  )
  let observer = () => {
    @server.TriggerObserver(
      monitored.authorized_sources(host),
      store,
      root.child("instance"),
      @server.FakeMachine(),
      roots=() => [ws],
    )
  }
  observer().poll(clock.val)
  let prior = host.permits
  @expect.expect(prior > 0).to_equal(true)
  host.fresh = false
  // A matching worktree file must not satisfy an external subscription.
  if location is External(_) {
    @fs.write_file(ws.child("wrong.md").to_string(), "different root")
    @fs.write_file(directory.child("ignore.txt").to_string(), "not a report")
    clock.val = @app.UnixMillis(12000L)
    host.context = context(3)
    observer().poll(clock.val)
    @expect.expect(execution.reserve_next(project) is None).to_equal(true)
  }
  let digest = @app.RevisionId("1".repeat(64))
  let worker_host : Host = {
    root: root.child("journal"),
    now: clock.val,
    project,
    run,
    owner: host.context,
    available: true,
    audit: false,
    calls: 0,
    dispatch: {
      context: context(6),
      expires: @app.UnixMillis(50000L),
      inputs: digest,
      limits: {
        capability: ReadOnly,
        floor: Automatic,
        arguments: digest,
        disclosure: Some(folder),
      },
    },
  }
  let restart = () => {
    @server.TriggerExecution(
      dir=worker_host.root,
      workspace_roots=() => [ws],
      live_runs=live,
      now=() => clock.val,
      decision=worker_host,
      providers=worker_host,
      access=worker_host,
    )
  }
  let scenario : FileCase = {
    change: (name, at, count) => {
      if name != "" {
        @fs.write_file(directory.child(name).to_string(), "private report")
      }
      clock.val = @app.UnixMillis(at)
      host.context = context(count)
      observer().poll(clock.val)
      let list = monitored.read_triggers({
        project,
        run: Some(run),
        query: List,
      })
      guard list is [{ detail: Definition({ overview: Some(info), .. }), .. }] else {
        fail("missing observation status")
      }
      @expect.expect(info.observation).to_equal(
        if count == 2 {
          Interrupted
        } else {
          Watching
        },
      )
      @expect.expect(info.due).to_equal(None)
      @expect.expect(info.latest).to_equal(None)
    },
    scanned: () => host.permits,
    reserved: () => restart().reserve_next(project) is Some(_),
    calls: () => worker_host.calls,
    check: count => {
      guard restart().reserve_next(project) is Some(attempt) else {
        fail("no file reservation")
      }
      @expect.expect(attempt.request.observation.cause is Write(_, _)).to_equal(
        true,
      )
      worker_host.dispatch = {
        ..worker_host.dispatch,
        context: context(count),
      }
      let id = attempt.request.id
      ignore(restart().dispatch(project, id))
      if count == 6 {
        @expect.expect(restart().history(project)[0].status).to_equal(
          Closed(Forbidden),
        )
      }
      for item in restart().history(project) {
        ignore(restart().dispatch(project, item.request.id))
      }
    },
  }
  for step in steps {
    step(scenario)
  }
  clock.val = @app.UnixMillis(18000L)
  host.context = context(3)
  observer().poll(clock.val)
  let attempts = restart().history(project)
  @expect.expect(attempts.length()).to_equal(2)
  @expect.expect(restart().reserve_next(project) is None).to_equal(true)
  for item in attempts {
    for input in item.request.observation.inputs {
      @expect.expect(input.text.contains(directory.to_string())).to_equal(false)
      @expect.expect(input.text.contains("private report")).to_equal(false)
    }
  }
}
