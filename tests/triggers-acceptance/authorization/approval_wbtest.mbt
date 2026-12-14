///|
priv struct Host {
  root : @core.FolderPath
  now : @app.UnixMillis
  project : @app.ProjectId
  run : @app.LiveRunId
  owner : @policy.Context
  mut dispatch : @policy.Dispatch
  mut available : Bool
  mut audit : Bool
  mut calls : Int32
}

///|
impl @server.TriggerAccess for Host with fn for_grant(
  self,
  project,
  snapshot,
  _,
  _,
) {
  guard project == self.project && snapshot.run == self.run else { return None }
  Some(self.dispatch)
}

///|
impl @server.TriggerAccess for Host with fn worker(self, project, request, _) {
  guard self.available && project == self.project && request.run == self.run else {
    return None
  }
  Some(self.dispatch)
}

///|
impl @server.TriggerAccess for Host with fn caller(self, _, _) {
  if self.audit {
    Some(self.owner)
  } else {
    Some(self.dispatch.context)
  }
}

///|
impl @server.TriggerDecisionPort for Host with fn conditions(_, _, _) {
  Match
}

///|
impl @server.TriggerDecisionPort for Host with fn decide(_, _, _) {
  Unavailable
}

///|
impl @server.TriggerProviders for Host with fn check(self, _, key) {
  if key.text == "lint" {
    Some(self)
  } else {
    None
  }
}

///|
impl @server.TriggerProviders for Host with fn sessions(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for Host with fn repository(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for Host with fn reconcile(_, _, _) {
  Unknown
}

///|
impl @server.TriggerCheck for Host with fn run(self, _, request) {
  self.calls += 1
  { passed: true, result: request.id, writes: [], }
}

///|
fn Host::open(self : Host) -> @server.TriggerExecution {
  @server.TriggerExecution(
    dir=self.root,
    workspace_roots=() => [],
    now=() => self.now,
    access=self,
    decision=self,
    providers=self,
  )
}

///|
async test "two owner clients decide once and a restarted worker rechecks authority before consuming" {
  let project = @app.ProjectId("urn:mc:proj:approval-test")
  let run = @app.LiveRunId("pinned")
  let tenant = @auth.Tenant::parse("team")
  let issuer = @auth.Issuer::parse("host")
  let audience = @auth.Audience::parse("triggers")
  let profile : @auth.Profile = { issuer, audience, }
  let owner : @auth.Principal = {
    issuer,
    kind: Person,
    subject: @auth.Subject::parse("owner"),
  }
  let worker = {
    ..owner,
    kind: Service,
    subject: @auth.Subject::parse("worker"),
  }
  let owner_access = @auth.Verification::Verified(
    profile.from_verified(actor=owner, audience~, start=1L, expiry=100L),
  )
  let worker_access = @auth.Verification::Verified(
    profile.from_verified(actor=worker, audience~, start=1L, expiry=100L),
  )
  let now = @app.UnixMillis(10000L)
  let check = @execution.Reference("lint")
  let rule = @execution.Rule(
    id=@execution.Reference("quality"),
    revision=@execution.Reference("A"),
    source=check,
    action=RunCheck(check),
    policy=Approval,
    cooldown_ms=0L,
  )
  let root = @policy.resource(tenant, project, Project)
  let resources = [(root, None)]
  for target in [@policy.Target::Check(check), Run(run), Trigger(rule.id)] {
    resources.push((@policy.resource(tenant, project, target), Some(root)))
  }
  let grants = []
  let operations = []
  for
    (operation, person) in [
      (@policy.Operation::Approve, owner),
      (ReadAudit, owner),
      (Delegate, owner),
      (RunCheck, owner),
      (Inspect, owner),
      (RunCheck, worker),
    ] {
    let key = @auth.Entitlement::parse(operation.name())
    if !operations.contains(key) {
      operations.push(key)
    }
    grants.push(
      @auth.Grant::new(
        @auth.GrantId::parse(operation.name() + person.subject.text()),
        actor=person,
        entitlement=key,
        resource=root,
        extent=Subtree,
      ),
    )
  }
  let authority = fn(version : String, entries : ArrayView[@auth.Grant]) raise {
    @auth.Authority::Current(
      @auth.Policy::new(
        profile,
        @auth.Revision::parse(version),
        entitlements=operations,
        resources~,
        grants=entries,
      ),
    )
  }
  let active = authority("active", grants)
  let revoked = authority("revoked", grants[:5])
  let context = (authority, caller) => {
    @policy.Context(
      authority~,
      caller~,
      owner~,
      owner_access~,
      tenant~,
      project~,
      now~,
    )
  }
  let digest = @app.RevisionId("1".repeat(64))
  for
    (current, expected, preauthorize, notify) in [
      (active, 1, false, true),
      (active, 1, false, false),
      (revoked, 0, false, false),
      (@auth.Authority::Unavailable, 0, false, false),
      (active, 1, true, false),
      (revoked, 0, true, false),
    ] {
    let folder = @core.FolderPath(
      @fs.realpath(@fs.tmpdir(prefix="mc-approval-")),
      @server.machine_platform(),
    )
    defer @server.remove_tree(folder)
    let host : Host = {
      root: folder,
      now,
      project,
      run,
      owner: context(active, owner_access),
      calls: 0,
      available: true,
      audit: true,
      dispatch: {
        context: context(active, worker_access),
        expires: @app.UnixMillis(40000L),
        inputs: digest,
        limits: {
          capability: ReadOnly,
          floor: Automatic,
          arguments: digest,
          disclosure: None,
        },
      },
    }
    let rule = if notify {
      @execution.Rule(
        id=rule.id,
        revision=rule.revision,
        source=check,
        action=rule.action,
        policy=Notify,
        cooldown_ms=0L,
      )
    } else {
      rule
    }
    let original = host.open()
    original.bind(
      project,
      run,
      @execution.Reference("workflow"),
      1L,
      Confirmed([rule]),
    )
    let grant = if preauthorize {
      Some(
        original.grant_trigger(
          project,
          run,
          rule.id,
          rule.revision,
          digest,
          @app.UnixMillis(50000L),
        ),
      )
    } else {
      None
    }
    let ids = original.handoff(
      project,
      {
        observed: now,
        occurrence: @execution.Reference("changed"),
        inputs: [check],
        event: Active,
        cause: Independent,
      },
      [
        {
          run,
          rule: rule.id,
          revision: rule.revision,
          source: rule.source,
          conditions: Match,
        },
      ],
    )
    let id = ids[0]
    ignore(original.reserve_next(project))
    if notify {
      let path = folder
        .child("projects")
        .child(@runs.project_store_dir_name(project))
        .child("events.jsonl")
        .to_string()
      let before = @fs.read_file(path).binary()
      let unwritable = @server.TriggerExecution(
        dir=folder,
        workspace_roots=() => [folder],
        now=() => now,
        decision=host,
        providers=host,
        access=host,
      )
      try unwritable.dispatch(project, id) catch {
        @server.LiveRunStoreError::StoreInsideGitRepository(..) => ()
        e => raise e
      } noraise {
        _ => fail("started with unavailable audit storage")
      }
      @expect.expect(@fs.read_file(path).binary()).to_equal(before)
      let text = @fs.read_file(path).text()
      let future = text.replace_all(
        old="\"schema_version\":1",
        new="\"schema_version\":2",
      )
      @expect.expect(future != text).to_equal(true)
      @fs.write_file(path, future, create_mode=CreateOrTruncate)
      try host.open().dispatch(project, id) catch {
        @server.TriggerExecutionError::UnsupportedJournal(2) => ()
        e => raise e
      } noraise {
        _ => fail("started with unsupported journal version")
      }
      @expect.expect(@fs.read_file(path).text()).to_equal(future)
      @expect.expect(host.calls).to_equal(0)
      @fs.write_file(path, before, create_mode=CreateOrTruncate)
      ignore(host.open().dispatch(project, id))
      @expect.expect(host.calls).to_equal(1)
      @expect.expect(host.open().approval_history(project, id).length()).to_equal(
        0,
      )
      @expect.expect(host.open().trigger_notices(project).map(n => n.id)).to_equal([
          id,
        ],
      )
      host.audit = false
      @expect.expect(host.open().trigger_notices(project).length()).to_equal(0)
      continue
    }
    if grant is Some(grant_id) {
      if expected == 0 {
        host.open().revoke_trigger(project, grant_id)
      }
      ignore(host.open().dispatch(project, id))
      @expect.expect(host.calls).to_equal(expected)
      let records = host.open().approval_history(project, id)
      @expect.expect(records.length()).to_equal(1 - expected)
      let evidence = host.open().authorization_history(project, id)
      @expect.expect(evidence.length()).to_equal(expected)
      if expected == 1 {
        @expect.expect(evidence[0].outcome).to_equal(Preauthorized(grant_id))
        @expect.expect(evidence[0].grantor is Some(_)).to_equal(true)
        @expect.expect(evidence[0].grant).to_equal(Some(grant_id))
      }
      continue
    }
    @expect.expect(original.dispatch(project, id)).to_equal(None)
    let initial = original.approval_history(project, id)
    @expect.expect(initial.map(c => c.state)).to_equal([Requested])
    let answers = []
    @async.with_task_group(group => {
      for _ in 0..<2 {
        group.spawn_bg(() => {
          try
            host
            .open()
            .answer_trigger(project, id, initial[0].review.payload, Approve)
          catch {
            @policy.Refusal::AlreadyDecided => answers.push(false)
            e => raise e
          } noraise {
            _ => answers.push(true)
          }
        })
      }
    })
    @expect.expect(answers.filter(ok => ok).length()).to_equal(1)
    @expect.expect(answers.length()).to_equal(2)
    @expect.expect(host.open().history(project)[0].attention() is None).to_equal(
      true,
    )
    host.available = false
    @expect.expect(host.open().dispatch(project, id)).to_equal(None)
    @expect.expect(host.calls).to_equal(0)
    let interrupted = host.open().authorization_history(project, id)
    @expect.expect(interrupted[0].outcome).to_equal(Indeterminate)
    @expect.expect(interrupted[0].resource).to_equal(
      Some(initial[0].review.resource),
    )
    host.available = true
    host.dispatch = {
      ..host.dispatch,
      context: context(current, worker_access),
    }
    @async.with_task_group(group => {
      for _ in 0..<2 {
        group.spawn_bg(() => ignore(host.open().dispatch(project, id)))
      }
    })
    @expect.expect(host.calls).to_equal(expected)
    let records = host.open().approval_history(project, id)
    @expect.expect(records.filter(c => c.state == Consumed).length()).to_equal(
      expected,
    )
    let evidence = host.open().authorization_history(project, id)
    if expected == 0 {
      guard evidence.length() > 1 else {
        fail("missing denied or indeterminate audit")
      }
      if current is Unavailable {
        @expect.expect(evidence[1].outcome).to_equal(Indeterminate)
      } else {
        @expect.expect(evidence[1].outcome).to_equal(Denied)
      }
    }
    host.audit = false
    try host.open().approval_history(project, id) catch {
      @server.TriggerExecutionError::ControlRefused => ()
      e => raise e
    } noraise {
      _ => fail("a worker read owner audit records")
    }
  }
}
