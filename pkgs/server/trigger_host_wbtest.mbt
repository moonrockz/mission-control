///|
priv struct TestEvidence {
  mut value : @host_auth.Verification[@host_auth.Access]
}

///|
impl @host_auth.AccessProvider for TestEvidence with fn verify(self, _, _) {
  self.value
}

///|
priv struct ControlledChecks {
  calls : Array[@execution.Reference]
  mut stall_first : Bool
  reconciled : Array[@execution.Reference]
  peers : Array[TriggerPeer]
  mut packet : (@app.WorkspaceRef, @app.WireIntentItem, @app.WirePacketDocument)?
  mut policy : TriggerAuthority?
  mut worker : TestEvidence?
  mut owner : TestEvidence?
}

///|
impl TriggerProviders for ControlledChecks with fn check(self, _, name) {
  if name.text == "lint" {
    Some(self)
  } else {
    None
  }
}

///|
impl TriggerProviders for ControlledChecks with fn sessions(_, _, _) {
  None
}

///|
impl TriggerProviders for ControlledChecks with fn repository(_, _, _) {
  None
}

///|
impl TriggerProviders for ControlledChecks with fn reconcile(self, _, attempt) {
  self.reconciled.push(attempt.request.id)
  if self.stall_first {
    @async.sleep(60_000)
  }
  Unknown
}

///|
impl TriggerCheck for ControlledChecks with fn run(self, _, request) {
  self.calls.push(request.id)
  if self.stall_first && self.calls.length() == 1 {
    @async.sleep(60_000)
  }
  { passed: true, result: request.id, writes: [], }
}

///|
fn ControlledChecks::ControlledChecks() -> ControlledChecks {
  {
    calls: [],
    stall_first: false,
    reconciled: [],
    peers: [],
    packet: None,
    policy: None,
    worker: None,
    owner: None,
  }
}

///|
fn ControlledChecks::configure(
  self : ControlledChecks,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  sibling~ : Bool = false,
  audit_worker~ : Bool = false,
  improvements~ : Bool = false,
  workflow~ : String = "host-flow",
) -> Unit raise {
  let tenant = @host_auth.Tenant::parse("tenant")
  let issuer = @host_auth.Issuer::parse("test-host")
  let audience = @host_auth.Audience::parse("instance")
  let profile : @host_auth.Profile = { issuer, audience, }
  let owner : @host_auth.Principal = {
    issuer,
    kind: Person,
    subject: @host_auth.Subject::parse("owner"),
  }
  let worker = {
    ..owner,
    kind: Service,
    subject: @host_auth.Subject::parse("worker"),
  }
  let verify = fn(actor : @host_auth.Principal) raise {
    TestEvidence::{
      value: Verified(
        profile.from_verified(actor~, audience~, start=0L, expiry=3000000000L),
      ),
    }
  }
  let identity = fn(name : String) raise {
    @workflows.TriggerIdentity(
      @rdf.Iri(project.to_string()),
      @workflows.WorkflowName(workflow),
      @workflows.Trigger::parse(
        "{id: \{name}, on: {event: run.started}, action: {kind: run_check, check: lint}, policy: automatic}",
      ).id,
    )
  }
  let root = @trigger_auth.resource(tenant, project, Project)
  let resources = [(root, None)]
  let other = identity("sibling")
  resources.push(
    (
      @trigger_auth.resource(
        tenant,
        project,
        Trigger(@execution.Reference(other.to_string())),
      ),
      if sibling {
        Some(root)
      } else {
        None
      },
    ),
  )
  for
    target in [
      @trigger_auth.Target::Run(run),
      Trigger(@execution.Reference(identity("start").to_string())),
      Folder(@execution.Reference("worktree")),
      Folder(@execution.Reference("external/reports")),
      Check(@execution.Reference("lint")),
    ] {
    resources.push(
      (@trigger_auth.resource(tenant, project, target), Some(root)),
    )
  }
  let keys = []
  let grants = []
  if improvements {
    for
      target in [
        @evidence.Subject::Run(run),
        Product(@app.RunProductRef("editor")),
      ] {
      resources.push(
        (improvement_resource(tenant, project, Plan(target)), Some(root)),
      )
    }
    for
      source in [
        @evidence.Source::RunLog,
        Delivery(@evidence.Reference("health")),
        Delivery(@evidence.Reference("budget")),
        Ci(@evidence.Reference("pull-request")),
        Automation(@evidence.Reference(identity("start").to_string())),
      ] {
      resources.push(
        (
          improvement_resource(tenant, project, Source(source, Run(run))),
          Some(root),
        ),
      )
    }
    for op in [ImprovementOperation::Read, Collect, Draft, Propose, Review] {
      let entitlement = @host_auth.Entitlement::parse(op.name())
      keys.push(entitlement)
      if op is Read {
        grants.push(
          @host_auth.Grant::new(
            @host_auth.GrantId::parse("worker-read"),
            actor=worker,
            entitlement~,
            resource=root,
            extent=Subtree,
          ),
        )
      }
      grants.push(
        @host_auth.Grant::new(
          @host_auth.GrantId::parse(op.name()),
          actor=if op is (Read | Propose | Review) { owner } else { worker },
          entitlement~,
          resource=root,
          extent=Subtree,
        ),
      )
    }
  }
  for
    operation in [
      @trigger_auth.Operation::Inspect,
      ReadAudit,
      Approve,
      Delegate,
      Observe,
      RunCheck,
      DraftImprovement,
      Pause,
      Resume,
      Evaluate,
    ] {
    let entitlement = @host_auth.Entitlement::parse(operation.name())
    keys.push(entitlement)
    let agent = operation is (Observe | RunCheck | DraftImprovement)
    if operation is DraftImprovement {
      grants.push(
        @host_auth.Grant::new(
          @host_auth.GrantId::parse("owner-draft"),
          actor=owner,
          entitlement~,
          resource=root,
          extent=Subtree,
        ),
      )
    }
    if audit_worker && operation is ReadAudit {
      grants.push(
        @host_auth.Grant::new(
          @host_auth.GrantId::parse("worker-audit"),
          actor=worker,
          entitlement~,
          resource=root,
          extent=Subtree,
        ),
      )
    }
    grants.push(
      @host_auth.Grant::new(
        @host_auth.GrantId::parse(operation.name()),
        actor=if agent { worker } else { owner },
        entitlement~,
        resource=root,
        extent=Subtree,
      ),
    )
  }
  let policy = @host_auth.Policy::new(
    profile,
    @host_auth.Revision::parse("test-1"),
    entitlements=keys,
    resources~,
    grants~,
  )
  let service = verify(worker)
  let person = verify(owner)
  self.worker = Some(service)
  self.owner = Some(person)
  self.policy = Some({
    project,
    profile,
    tenant,
    owner,
    owner_access: person,
    worker: service,
    authority: Current(policy),
  })
}

///|
fn ControlledChecks::host(
  self : ControlledChecks,
  ws : @core.FolderPath,
) -> TriggerHost raise {
  let stage = @app.WireStageId("propose")
  let digest = @app.RevisionId("1".repeat(64))
  let expires = @app.UnixMillis(2999999999000L)
  let seen = Set([])
  TriggerHost(
    authority=_ => self.policy,
    caller=peer => {
      self.peers.push(peer)
      match (peer, self.owner) {
        (Control(_), Some(person)) | (View("trusted"), Some(person)) =>
          Some(person as &@host_auth.AccessProvider)
        _ => None
      }
    },
    providers=self,
    packet=(_, request, id) => if request.id == id { self.packet } else { None },
    permit=(binding, root) => {
      if root == Worktree {
        Some(binding.worktree)
      } else {
        None
      }
    },
    binding=(_, _, _, _, _) => {
      Some({
        limits: {
          capability: ReadOnly,
          floor: Automatic,
          arguments: digest,
          disclosure: None,
        },
        inputs: digest,
        expires,
      })
    },
    first=sub => {
      if seen.contains(sub.key) {
        return false
      }
      seen.insert(sub.key)
      true
    },
    worktree=_ => Some(ws),
    facts=(_, _) => {
      Some({ stage, step: None, health: None, checks: None, artifacts: [], })
    },
  )
}

///|
async fn install_host_workflow(
  folder : String,
  event~ : String = "event: run.started",
  sibling~ : Bool = false,
) -> @core.FolderPath {
  let ws = @core.FolderPath(below(folder, "repo"), test_platform())
  let dir = ws.child(".mission-control").child("workflows")
  @fs.mkdir(dir.to_string(), recursive=true, allow_exist=true)
  let yaml =
    #|workflow: host-flow
    #|title: Host verification
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|  - id: deliver
    #|    label: Deliver
    #|transitions:
    #|  - from: propose
    #|    to: deliver
    #|triggers:
  let rule =
    #|  - id: start
    #|    on: {event: run.started}
    #|    conditions: [{stage: propose}]
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
  let first = rule.replace(old="event: run.started", new=event)
  let rules = if sibling {
    first + "\n" + first.replace(old="id: start", new="id: sibling")
  } else {
    first
  }
  @fs.write_file(
    dir.child("host-flow.yaml").to_string(),
    yaml + "\n" + rules,
    create_mode=CreateOrTruncate,
  )
  ws
}

///|
fn host_start(
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> @app.StartLiveRunRequest raise {
  {
    project,
    run_id: Some(run),
    binding: @app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/host"),
    ),
    workflow: @app.WireWorkflowName("host-flow"),
    stage: @app.WireStageId("propose"),
    step: None,
    policy: None,
  }
}

///|
async test "host routes committed starts through the real server and isolates control requests" {
  with_place(place => {
    let checks = ControlledChecks()
    let ws = install_host_workflow(place.folder)
    let options = place.options()
    let host = checks.host(ws)
    let started : @aqueue.Queue[RunningServer] = @aqueue.Queue(kind=Unbounded)
    @async.with_task_group(group => {
      let serving = group.spawn(() => {
        serve_with(options, place.machine, trigger_host=host, server => {
          ignore(started.try_put(server) catch { _ => false })
        })
      })
      let server = started.get()
      let added = server.call(@app.add_project, {
        path: ws.to_string(),
        title: None,
        caption: None,
      })
      let project = added.project.id
      let run = @app.LiveRunId("live")
      checks.configure(project, run)
      ignore(server.call(@app.start_live_run, host_start(project, run)))
      let query : @app.TriggerRead = {
        project,
        run: Some(run),
        query: History(None),
      }
      // Provider entry precedes the commit. Observe the journal while the
      // check is in flight so there is exactly one control read per caller.
      let journal = TriggerExecution(
        dir=@core.FolderPath(options.folder.path(), test_platform()).child(
          "trigger-execution",
        ),
        workspace_roots=() => [ws],
        now=place.machine.now,
      )
      let result = @async.with_timeout(15000, () => {
        while checks.calls.is_empty() {
          @async.sleep(50)
        }
        while journal.history(project) is [{ status: Started, .. }] {
          @async.sleep(50)
        }
        server.call(@app.read_triggers, query)
      })
      @expect.expect(result.entries.length()).to_equal(1)
      @expect.expect(
        result.entries[0].detail
        is Activity({ status: "passed", audit: Some(_), .. }),
      ).to_equal(true)
      checks.owner = None
      let denied = try {
        ignore(server.call(@app.read_triggers, query))
        false
      } catch {
        Refused(_) => true
        err => raise err
      }
      @expect.expect(denied).to_equal(true)
      guard checks.peers is [Control(first), Control(second)] else {
        fail("missing invocation scopes")
      }
      @expect.expect(first == second).to_equal(false)
      @expect.expect(checks.calls.length()).to_equal(1)
      serving.cancel()
    })
  })
}

///|
async test "bound dispatch checks worker evidence and the locked stage after restart" {
  for
    scenario in ["unavailable", "rejected", "missing", "advanced", "unchanged"] {
    with_case(c => {
      let ws = install_host_workflow(c.folder)
      let project = c.add(ws.to_string()).project.id
      let run = @app.LiveRunId("live")
      let checks = ControlledChecks()
      checks.configure(project, run)
      let host = checks.host(ws)
      let runtime = TriggerRuntime(c.app, host)
      let state = @core.FolderPath(c.app.folder.path(), test_platform())
      let observer = TriggerObserver(
        runtime.ports(),
        c.app.live_runs.store.val,
        state,
        c.app.machine,
        roots=() => [ws],
      )
      ignore(c.call(@app.start_live_run, host_start(project, run)))
      observer.poll((c.app.now)())
      guard runtime.service.reserve_next(project) is Some(attempt) else {
        fail("missing reservation")
      }
      let connected = Ref(true)
      let trusted = runtime.session(View("trusted"), active=() => connected.val)
      let stranger = runtime.session(View("other"))
      @expect.expect(TriggerSession::current(stranger, c.app.live_runs) is None).to_equal(
        true,
      )
      @expect.expect(
        TriggerSession::current(trusted, c.app.live_runs) is Some(_),
      ).to_equal(true)
      let right_now = (c.app.now)()
      @expect.expect(
        TriggerAccess::caller(trusted.access, project, right_now) is Some(_),
      ).to_equal(true)
      connected.val = false
      @expect.expect(
        TriggerAccess::caller(trusted.access, project, right_now) is None,
      ).to_equal(true)
      guard checks.worker is Some(worker) else { fail("missing worker") }
      let restored = worker.value
      match scenario {
        "unavailable" => worker.value = Unavailable
        "rejected" => worker.value = Rejected
        "missing" => worker.value = Missing
        "advanced" =>
          ignore(
            c.call(@app.advance_live_run, {
              project,
              run_id: run,
              action: AdvanceStage(
                stage=@app.WireStageId("deliver"),
                step=None,
                gate_satisfied=None,
              ),
              expected_version: None,
            }),
          )
        _ => ()
      }
      let resumed = TriggerRuntime(c.app, host)
      ignore(TriggerObservationHost::watches(resumed))
      resumed.pump()
      let before = resumed.service.history(project)
      @expect.expect(before.length()).to_equal(1)
      match scenario {
        "unavailable" =>
          @expect.expect(before[0].status is Reserved).to_equal(true)
        "missing" | "rejected" =>
          @expect.expect(before[0].status is Closed(Forbidden)).to_equal(true)
        "advanced" =>
          @expect.expect(before[0].status is Closed(Obsolete)).to_equal(true)
        _ =>
          @expect.expect(before[0].status is Closed(Check(true, _))).to_equal(
            true,
          )
      }
      if scenario == "unavailable" {
        resumed.pump()
        let tx = resumed.service.transact(project, _ => None)
        @expect.expect(tx.view.evidence().length()).to_equal(1)
      }
      worker.value = restored
      resumed.pump()
      resumed.pump()
      if scenario == "unavailable" || scenario == "unchanged" {
        @expect.expect(checks.calls).to_equal([attempt.request.id])
      } else {
        @expect.expect(checks.calls.is_empty()).to_equal(true)
      }
    })
  }
}

///|
async test "host observes a real file and a calendar slot, links only a currently authorized packet" {
  for
    event in [
      "event: filesystem.changed, root: worktree, patterns: ['**/*.md'], changes: [added], debounce: 1s",
      "event: time.schedule, time: '00:01', weekdays: [thursday], zone: UTC",
    ] {
    with_case(c => {
      let ws = install_host_workflow(c.folder, event~)
      let project = c.add(ws.to_string()).project.id
      let run = @app.LiveRunId("observed")
      let checks = ControlledChecks()
      checks.configure(project, run)
      let report : Array[TriggerCoverage] = []
      let host = {
        ..checks.host(ws),
        report: (_, status) => report.push(status),
      }
      let time = Ref(@app.UnixMillis(10000L))
      let app = { ..c.app, now: () => time.val, }
      let runtime = TriggerRuntime(app, host)
      let state = @core.FolderPath(app.folder.path(), test_platform())
      let observer = TriggerObserver(
        runtime.ports(),
        app.live_runs.store.val,
        state,
        app.machine,
        roots=() => [ws],
      )
      ignore(c.call(@app.start_live_run, host_start(project, run)))
      observer.poll(time.val)
      runtime.pump()
      @expect.expect(checks.calls.is_empty()).to_equal(true)
      if event.contains("filesystem") {
        @fs.write_file(
          ws.child("report.md").to_string(),
          "report",
          create_mode=CreateOrTruncate,
        )
        // The observer samples every two seconds. Allow a further pass for debounce.
        time.val = @app.UnixMillis(12000L)
        observer.poll(time.val)
        time.val = @app.UnixMillis(14000L)
      } else {
        time.val = @app.UnixMillis(60000L)
      }
      observer.poll(time.val)
      runtime.pump()
      observer.poll(time.val)
      runtime.pump()
      @expect.expect(report.iter().all(pass => pass is Current(_))).to_equal(
        true,
      )
      @expect.expect(checks.calls.length()).to_equal(1)
      let session = runtime.session(View("trusted"))
      guard TriggerSession::current(session, app.live_runs) is Some(service) else {
        fail("no session")
      }
      let query : @app.TriggerRead = {
        project,
        run: Some(run),
        query: History(None),
      }
      let doc : @app.WirePacketDocument = {
        step: 1,
        role: Proposal,
        title: "Report",
        path: "openspec/changes/c/proposal.md",
        summary: "",
        review: None,
        source_lines: ["private source"],
        requirements: [],
        tasks: [],
      }
      let item : @app.WireIntentItem = {
        id: "urn:mc:intent:c-11111111",
        slug: "c",
        title: "Change",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/c",
        task_progress: { completed: 0, total: 0, },
        packet: { documents: [doc], },
      }
      let space : @app.WorkspaceRef = {
        project,
        workspace: @core.workspace_id_of(ws),
      }
      checks.packet = Some((space, item, doc))
      let history = service.read_triggers(query)
      guard history[0].detail is Activity({ audit: Some(trace), .. }) else {
        fail("no audit")
      }
      @expect.expect(trace.documents.length()).to_equal(1)
      @expect.expect(trace.documents[0].document.path_digest).to_equal(
        @app.TriggerDocument::digest_path(doc.path),
      )
      @expect.expect(
        ToJson::to_json(history[0]).stringify().contains("private source"),
      ).to_equal(false)
      let elsewhere = {
        ..space,
        workspace: @core.workspace_id_of(ws.child("unknown")),
      }
      checks.packet = Some((elsewhere, item, doc))
      let outside = service.read_triggers(query)
      guard outside[0].detail is Activity({ audit: Some(other), .. }) else {
        fail("missing history")
      }
      @expect.expect(other.documents.is_empty()).to_equal(true)
      let duplicate = {
        ..item,
        packet: { documents: [doc, { ..doc, path: "another.md", }], },
      }
      checks.packet = Some((space, duplicate, doc))
      let ambiguous = service.read_triggers(query)
      guard ambiguous[0].detail is Activity({ audit: Some(conflict), .. }) else {
        fail("missing history")
      }
      @expect.expect(conflict.documents.is_empty()).to_equal(true)
      checks.packet = None
      let revoked = service.read_triggers(query)
      guard revoked[0].detail is Activity({ audit: Some(restricted), .. }) else {
        fail("missing history")
      }
      @expect.expect(restricted.documents.is_empty()).to_equal(true)
    })
  }
}

///|
async test "a saved file event waits for the same permitted folder after restart" {
  with_case(c => {
    let ws = install_host_workflow(
      c.folder,
      event="event: filesystem.changed, root: reports, patterns: ['**/*.md'], changes: [added], debounce: 1s",
    )
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("saved")
    let checks = ControlledChecks()
    checks.configure(project, run)
    let state = @core.FolderPath(c.app.folder.path(), test_platform())
    let folder = @core.FolderPath(below(c.folder, "reports"), test_platform())
    @fs.mkdir(folder.to_string())
    let approved = Ref(Some(folder))
    let available = Ref(false)
    let base = checks.host(ws)
    let host = {
      ..base,
      permit: (_, root) => {
        if root is External("reports") {
          approved.val
        } else {
          None
        }
      },
      facts: (p, r) => if available.val { (base.facts)(p, r) } else { None },
    }
    let clock = Ref(@app.UnixMillis(10000L))
    let app = { ..c.app, now: () => clock.val, }
    let runtime = TriggerRuntime(app, host)
    let observer = TriggerObserver(
      runtime.ports(),
      app.live_runs.store.val,
      state,
      app.machine,
      roots=() => [ws],
    )
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    observer.poll(clock.val)
    @fs.write_file(
      folder.child("report.md").to_string(),
      "report",
      create_mode=CreateOrTruncate,
    )
    clock.val = @app.UnixMillis(12000L)
    observer.poll(clock.val)
    clock.val = @app.UnixMillis(14000L)
    observer.poll(clock.val)
    let resumed = TriggerRuntime(app, host)
    let retry = TriggerObserver(
      resumed.ports(),
      app.live_runs.store.val,
      state,
      app.machine,
      roots=() => [ws],
    )
    available.val = true
    for permission in [None, Some(ws)] {
      approved.val = permission
      retry.poll(clock.val)
      resumed.pump()
      @expect.expect(resumed.service.history(project).is_empty()).to_equal(true)
    }
    approved.val = Some(folder)
    retry.poll(clock.val)
    resumed.pump()
    retry.poll(clock.val)
    resumed.pump()
    @expect.expect(checks.calls.length()).to_equal(1)
  })
}

///|
async test "the host consumes one reviewed approval after restart only for unchanged inputs" {
  for scenario in ["unchanged", "changed", "expired"] {
    with_case(c => {
      let ws = install_host_workflow(c.folder)
      let project = c.add(ws.to_string()).project.id
      let run = @app.LiveRunId("consent")
      let checks = ControlledChecks()
      checks.configure(project, run)
      let base = checks.host(ws)
      let inputs = Ref(@app.RevisionId("1".repeat(64)))
      let expired = Ref(false)
      let host = {
        ..base,
        binding: (p, r, rule, request, now) => {
          guard (base.binding)(p, r, rule, request, now) is Some(b) else {
            return None
          }
          Some({
            inputs: inputs.val,
            expires: if expired.val {
              now
            } else {
              b.expires
            },
            limits: { ..b.limits, floor: Approval, },
          })
        },
      }
      let runtime = TriggerRuntime(c.app, host)
      let state = @core.FolderPath(c.app.folder.path(), test_platform())
      let observer = TriggerObserver(
        runtime.ports(),
        c.app.live_runs.store.val,
        state,
        c.app.machine,
        roots=() => [ws],
      )
      ignore(c.call(@app.start_live_run, host_start(project, run)))
      observer.poll((c.app.now)())
      runtime.pump()
      let queued = runtime.service.history(project)
      guard queued is [a] && a.status == Pending else {
        fail("review was not requested")
      }
      let req = a.request
      guard TriggerSession::current(
          runtime.session(View("trusted")),
          c.app.live_runs,
        )
        is Some(reader) else {
        fail("missing caller")
      }
      let initial = reader.approval_history(project, req.id)
      @expect.expect(initial.map(record => record.state)).to_equal([Requested])
      let scoped = {
        ..c.app,
        trigger_session: Some(runtime.session(View("trusted"))),
      }
      let command : @app.TriggerMutation = {
        project,
        run,
        rule: @app.TriggerKey(req.rule.id.text),
        revision: @app.WorkflowDigest(req.rule.revision.text),
        mutation: @app.RevisionId("2".repeat(64)),
        control: Approve(
          @app.ActionItemId(req.id.text),
          initial[0].review.payload,
        ),
      }
      ignore(scoped.control_trigger(command))
      @expect.expect(checks.calls.is_empty()).to_equal(true)
      expired.val = scenario == "expired"
      if scenario == "changed" {
        inputs.val = @app.RevisionId("3".repeat(64))
      }
      let resumed = TriggerRuntime(c.app, host)
      ignore(TriggerObservationHost::watches(resumed))
      resumed.pump()
      resumed.pump()
      guard TriggerSession::current(
          resumed.session(View("trusted")),
          c.app.live_runs,
        )
        is Some(after) else {
        fail("missing caller after restart")
      }
      let records = after.approval_history(project, req.id)
      if scenario != "unchanged" {
        @expect.expect(checks.calls.is_empty()).to_equal(true)
        @expect.expect(records.map(record => record.state)).to_equal([
          Requested,
          Approved,
        ])
        @expect.expect(
          resumed.service.history(project)[0].status == Closed(Forbidden),
        ).to_equal(true)
      } else {
        @expect.expect(checks.calls).to_equal([req.id])
        @expect.expect(records.map(record => record.state)).to_equal([
          Requested,
          Approved,
          Consumed,
        ])
      }
    })
  }
}

///|
async test "shared file checkpoint survives removal and revocation of a queued sibling" {
  with_case(c => {
    let ws = install_host_workflow(
      c.folder,
      event="event: filesystem.changed, root: worktree, patterns: ['**/*.md'], changes: [added]",
      sibling=true,
    )
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("shared")
    let checks = ControlledChecks()
    checks.configure(project, run, sibling=true)
    let host = checks.host(ws)
    let clock = Ref(@app.UnixMillis(10000L))
    let app = { ..c.app, now: () => clock.val, }
    let state = @core.FolderPath(app.folder.path(), test_platform())
    let runtime = TriggerRuntime(app, host)
    let held = []
    let observer = TriggerObserver(
      {
        ..runtime.ports(),
        accept: batch => {
          held.push(batch)
          false
        },
      },
      app.live_runs.store.val,
      state,
      app.machine,
      roots=() => [ws],
    )
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    observer.poll(clock.val)
    @fs.write_file(
      ws.child("pending.md").to_string(),
      "pending",
      create_mode=CreateOrTruncate,
    )
    clock.val = @app.UnixMillis(12000L)
    observer.poll(clock.val)
    @expect.expect(held.map(b => b.recipients.length())).to_equal([2])
    let event = held[0]
    let live = runtime.service.sync_live_run(project, run)
    let before = live.snapshot
    guard live.targets.iter().find_first(t => t.rule.id.to_string() == "start")
      is Some(kept) else {
      fail("missing original rule")
    }
    let after = before.rules.filter(r => r.id.text == kept.recipient.rule)
    let approved = {
      ..runtime.service,
      decision: AdoptForTest::{
        run,
        evidence: @execution.Reference("approved"),
      },
    }
    @expect.expect(approved.adopt(project, [{ before, after, }], _ => after)).to_equal([
        Adopted,
      ],
    )
    checks.configure(project, run)
    let resumed = TriggerRuntime(app, host)
    let retry = TriggerObserver(
      resumed.ports(),
      app.live_runs.store.val,
      state,
      app.machine,
      roots=() => [ws],
    )
    retry.poll(clock.val)
    resumed.pump()
    let attempts = resumed.service.history(project)
    guard attempts is [attempt] else {
      fail("expected one surviving recipient")
    }
    @expect.expect(attempt.request.rule.id).to_equal(after[0].id)
    @expect.expect(attempt.request.observation.occurrence.text).to_equal(
      event.observation.occurrence,
    )
    @expect.expect(checks.calls).to_equal([attempt.request.id])
    @expect.expect(resumed.latest.length()).to_equal(1)
    @fs.write_file(
      ws.child("next.md").to_string(),
      "next",
      create_mode=CreateOrTruncate,
    )
    clock.val = @app.UnixMillis(14000L)
    retry.poll(clock.val)
    resumed.pump()
    @expect.expect(checks.calls.length()).to_equal(2)
    @expect.expect(resumed.latest.length()).to_equal(1)
  })
}

///|
async test "shared pump bounds dispatch and reconciliation without repeating a timed out effect" {
  with_case(c => {
    let ws = install_host_workflow(c.folder, sibling=true)
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("slow")
    let checks = ControlledChecks()
    checks.configure(project, run, sibling=true, audit_worker=true)
    checks.stall_first = true
    let base = TriggerRuntime(c.app, checks.host(ws))
    let runtime = {
      ..base,
      service: { ..base.service, provider_timeout_ms: 20, },
    }
    let observer = TriggerObserver(
      runtime.ports(),
      c.app.live_runs.store.val,
      @core.FolderPath(c.app.folder.path(), test_platform()),
      c.app.machine,
      roots=() => [ws],
    )
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    observer.poll((c.app.now)())
    @async.with_timeout(15000, () => {
      runtime.pump()
      @expect.expect(checks.calls.length()).to_equal(2)
      runtime.pump()
    })
    @expect.expect(checks.calls.length()).to_equal(2)
    @expect.expect(checks.reconciled).to_equal([checks.calls[0]])
    let history = runtime.service.history(project)
    @expect.expect(history.length()).to_equal(2)
    for a in history {
      if a.request.id == checks.calls[0] {
        @expect.expect(a.status).to_equal(Uncertain)
      } else {
        @expect.expect(a.status is Closed(Check(true, _))).to_equal(true)
      }
    }
  })
}

///|
async test "a blocked execution journal reports one redacted interruption and starts nothing" {
  with_case(c => {
    let ws = install_host_workflow(c.folder)
    let project = c.add(ws.to_string()).project.id
    let run = @app.LiveRunId("blocked")
    let checks = ControlledChecks()
    checks.configure(project, run)
    let runtime = TriggerRuntime(c.app, checks.host(ws))
    ignore(c.call(@app.start_live_run, host_start(project, run)))
    ignore(TriggerObservationHost::watches(runtime))
    let before = c.app.list_diagnostics().entries.length()
    @fs.write_file(
      runtime.service.locks.runs_dir.to_string(),
      "blocked",
      create_mode=CreateOrTruncate,
    )
    runtime.pump()
    runtime.pump()
    let after = c.app.list_diagnostics().entries
    @expect.expect(after.length()).to_equal(before + 1)
    let message = after[before].to_json().stringify()
    @expect.expect(message.contains("trigger_worker_interrupted")).to_equal(
      true,
    )
    @expect.expect(message.contains("trigger-execution")).to_equal(false)
    @expect.expect(checks.calls.is_empty()).to_equal(true)
  })
}
