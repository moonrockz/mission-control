///|
priv struct QuestionProvider {
  scope : Bool
}

///|
impl @server.TriggerProviders for QuestionProvider with fn check(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for QuestionProvider with fn sessions(self, _, _) {
  Some(self)
}

///|
impl @server.TriggerProviders for QuestionProvider with fn repository(_, _, _) {
  None
}

///|
impl @server.TriggerProviders for QuestionProvider with fn reconcile(_, _, _) {
  Unknown
}

///|
impl @server.TriggerSessions for QuestionProvider with fn model(_, _, _) {
  let catalog = @runs.default_model_catalog()
  let available = @model_policy.all_catalog_available(catalog)
  let policy = @model_policy.ResolutionRequest(
    catalog~,
    available=available[:],
    stack=@model_policy.PolicyStack(
      workspace=try! @runs.make_policy_layer(
        "test",
        @model_policy.LevelPolicy(default_model=available[0]),
      ),
    ),
  )
  { policy, turn: New, remaining: 1, }
}

///|
impl @server.TriggerSessions for QuestionProvider with fn enlist(
  self,
  _,
  request,
  _,
  _,
  _,
) {
  {
    session: request.id,
    response: if self.scope {
      { "verdict": "cut_scope", "reason": "Budget exceeded" }
    } else {
      {
        "verdict": "ask_owner",
        "reason": "Budget exceeded",
        "question": "Split the work?",
      }
    },
    writes: [],
  }
}

///|
priv struct SavedRule {
  rule : @workflows.Trigger
  mut layers : @app.RevisionId
}

///|
impl @server.TriggerProposals for SavedRule with fn saved(self, _, _, _) {
  Some((self.rule, self.layers))
}

///|
priv struct CurrentFile {
  observer : Observer
  batch : @sources.Handoff
}

///|
impl @server.TriggerCurrent for CurrentFile with fn observer(self) {
  self.observer
}

///|
impl @server.TriggerCurrent for CurrentFile with fn latest(self, _) {
  Some(self.batch)
}

///|
async test "a lost command reply survives restart and requires current read permission" {
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-controls-")),
    @server.machine_platform(),
  )
  defer @server.remove_tree(folder)
  let project = @app.ProjectId("urn:mc:proj:controls")
  let tenant = @auth.Tenant::parse("work")
  let run = @app.LiveRunId("pinned")
  let issuer = @auth.Issuer::parse("host")
  let audience = @auth.Audience::parse("controls")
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
  let now = @app.UnixMillis(10000L)
  let check = @execution.Reference("lint")
  let version = @app.WorkflowDigest("sha256:" + "a".repeat(64))
  let rule = @execution.Rule(
    id=@execution.Reference("quality"),
    revision=@execution.Reference(version.to_string()),
    source=check,
    action=RunCheck(check),
    policy=Approval,
    cooldown_ms=0L,
  )
  let second = @app.LiveRunId("second")
  let root = @policy.resource(tenant, project, Project)
  let resources = [(root, None)]
  for
    target in [
      @policy.Target::Check(check),
      Trigger(rule.id),
      Run(run),
      Run(second),
    ] {
    resources.push((@policy.resource(tenant, project, target), Some(root)))
  }
  let actor = fn(
    who : @auth.Principal,
    rights : ArrayView[@policy.Operation],
  ) raise {
    let access = fn(person : @auth.Principal) raise {
      @auth.Verification::Verified(
        profile.from_verified(actor=person, audience~, start=1L, expiry=100L),
      )
    }
    let grants = []
    let keys = []
    for op in rights {
      let key = @auth.Entitlement::parse(op.name())
      keys.push(key)
      grants.push(
        @auth.Grant::new(
          @auth.GrantId::parse(op.name()),
          actor=owner,
          entitlement=key,
          resource=root,
          extent=Subtree,
        ),
      )
      if who.kind == Person && who != owner && op is (Inspect | Respond) {
        grants.push(
          @auth.Grant::new(
            @auth.GrantId::parse("reviewer-" + op.name()),
            actor=who,
            entitlement=key,
            resource=root,
            extent=Subtree,
          ),
        )
      }
      if op is (RunCheck | EnlistAgent | CreateActionItem) {
        grants.push(
          @auth.Grant::new(
            @auth.GrantId::parse("worker-" + op.name()),
            actor=worker,
            entitlement=key,
            resource=root,
            extent=Subtree,
          ),
        )
      }
    }
    let policy = @auth.Policy::new(
      profile,
      @auth.Revision::parse("r-" + rights.length().to_string()),
      entitlements=keys,
      resources~,
      grants~,
    )
    @policy.Context(
      project~,
      tenant~,
      owner~,
      caller=access(who),
      owner_access=access(owner),
      now~,
      authority=Current(policy),
    )
  }
  let rights : Array[@policy.Operation] = [
    RunCheck,
    Delegate,
    Adopt,
    Edit,
    Inspect,
    Approve,
    ReadAudit,
    Pause,
    Resume,
    Respond,
    CreateActionItem,
    EnlistAgent,
    Evaluate,
    Observe,
  ]
  let digest = @app.RevisionId("1".repeat(64))
  let host : Host = {
    root: folder,
    project,
    run,
    owner: actor(owner, rights),
    audit: true,
    available: true,
    now,
    calls: 0,
    dispatch: {
      context: actor(worker, rights),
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
  let store : &@server.LiveRunStore = @server.InMemoryLiveRunStore(now=() => now)
  let live = @server.LiveRunService(store~, now=() => now, publish=(_, _) => ())
  defer @async.protect_from_cancel(() => live.close())
  let stage = @app.WireStageId("review")
  let declaration =
    #|id: scan
    #|on: {event: filesystem.changed, root: worktree, patterns: ["**/*.md"], exclude: ["generated/**"], changes: [added]}
    #|action: {kind: run_check, check: lint}
    #|policy: automatic
  let file_rule = @workflows.Trigger::parse(declaration)
  let start : @runs.LiveRunEvent = RunStarted(
    project~,
    run_id=run,
    binding=@app.LiveRunBinding(level=Change, branch=@app.LineName("feat/file")),
    workflow=@app.WireWorkflowName("build"),
    workflow_digest=version,
    initial_triggers=[file_rule],
    stage~,
    step=None,
    policy=None,
    started_at=@app.UnixMillis(1000L),
  )
  ignore(store.append(project, run, NoStream, [start]))
  let dir = folder.child("preview")
  let bound = @server.TriggerExecution(
    dir~,
    workspace_roots=() => [],
    live_runs=live,
    now=() => now,
  ).sync_live_run(project, run)
  let pinned = bound.snapshot.rules[0]
  let selection : @app.TriggerSelection = {
    project,
    run,
    rule: @app.TriggerKey(pinned.id.text),
    revision: @app.WorkflowDigest(pinned.revision.text),
  }
  let sub = bound.plan().subscriptions[0]
  guard sub.source is Files(filter) else { fail("no file filter") }
  let baseline = @sources.Checkpoint(sub).advance(
    sub,
    Complete(@sources.Snapshot(filter, {})),
    @app.UnixMillis(2000L),
  )
  let changed = baseline.advance(
    sub,
    Complete(@sources.Snapshot(filter, { "report.md": "a".repeat(64) })),
    @app.UnixMillis(4000L),
  )
  guard changed.pending() is Some(batch) else { fail("no change") }
  resources.push(
    (@policy.resource(tenant, project, Trigger(pinned.id)), Some(root)),
  )
  resources.push(
    (
      @policy.resource(
        tenant,
        project,
        Folder(@execution.Reference("worktree")),
      ),
      Some(root),
    ),
  )
  let file_host = {
    ..host,
    root: dir,
    owner: actor(owner, rights),
    dispatch: { ..host.dispatch, context: actor(worker, rights), },
  }
  let current : CurrentFile = {
    batch,
    observer: {
      external: None,
      watch: { project, run, worktree: folder.child("worktree"), },
      context: file_host.owner,
      fresh: false,
      permits: 0,
      stage,
    },
  }
  let replacement = @workflows.Trigger::parse(declaration + "\ncooldown: 2m")
  let proposal : SavedRule = { rule: replacement, layers: digest, }
  let service = @server.TriggerExecution(
    proposals=proposal,
    dir~,
    workspace_roots=() => [],
    now=() => now,
    live_runs=live,
    access=file_host,
    decision=file_host,
    providers=file_host,
  )
  let sample : @app.TriggerSample = {
    stage,
    step: None,
    health: None,
    event: Added(@app.TriggerKey("worktree"), "report.md"),
  }
  let log = dir
    .child("projects")
    .child(@runs.project_store_dir_name(project))
    .child("events.jsonl")
    .to_string()
  let approval_host = {
    ..file_host,
    dispatch: {
      ..file_host.dispatch,
      limits: { ..file_host.dispatch.limits, floor: Approval, },
    },
  }
  let approval_service = @server.TriggerExecution(
    dir~,
    workspace_roots=() => [],
    now=() => now,
    live_runs=live,
    access=approval_host,
  )
  let preauthorize : @app.TriggerMutation = {
    project,
    run,
    rule: selection.rule,
    revision: selection.revision,
    mutation: @app.RevisionId("a".repeat(64)),
    control: Grant(@app.UnixMillis(30000L)),
  }
  let original = @fs.read_file(log).binary()
  let floor_rows = approval_service.read_triggers({
    project,
    run: Some(run),
    query: List,
  })
  guard floor_rows[0].detail is Definition({ overview: Some(floor), .. }) else {
    fail("no policy")
  }
  @expect.expect(floor.policy).to_equal("automatic")
  @expect.expect(floor.effective).to_equal(Some("approval_required"))
  @expect.expect(approval_service.simulate_sample(selection, sample).policy).to_equal(
    "approval_required",
  )
  @expect.expect(@fs.read_file(log).binary()).to_equal(original)
  let authorized = approval_service.control_trigger(preauthorize)
  let granted = @fs.read_file(log).binary()
  @expect.expect(approval_service.simulate_sample(selection, sample).policy).to_equal(
    "preauthorized",
  )
  @expect.expect(@fs.read_file(log).binary()).to_equal(granted)
  ignore(
    approval_service.control_trigger({
      ..preauthorize,
      mutation: @app.RevisionId("b".repeat(64)),
      control: Revoke(authorized.reference),
    }),
  )
  let saved = @fs.read_file(log).binary()
  @expect.expect(approval_service.simulate_sample(selection, sample).policy).to_equal(
    "approval_required",
  )
  let preview = service.simulate_sample(selection, sample)
  @expect.expect(preview.matches).to_equal(true)
  @expect.expect(
    service.simulate_sample(selection, {
      ..sample,
      event: Added(@app.TriggerKey("worktree"), "generated/old.md"),
    }).matches,
  ).to_equal(false)
  @expect.expect(service.evaluate_current(selection, current, dry_run=true)).to_equal(
    preview,
  )
  @expect.expect(@fs.read_file(log).binary()).to_equal(saved)
  @expect.expect(service.reserve_next(project)).to_equal(None)
  let change = {
    ..selection,
    revision: @app.WorkflowDigest(replacement.revision().to_string()),
  }
  let empty_review = service.preview_adoption(change)
  @expect.expect(empty_review.obsolete.length()).to_equal(0)
  let real = service.evaluate_current(selection, current, dry_run=false)
  @expect.expect(real.request is Some(_)).to_equal(true)
  @expect.expect({ ..real, request: None, }).to_equal(preview)
  @expect.expect(service.evaluate_current(selection, current, dry_run=false)).to_equal(
    real,
  )
  let queued = service.preview_adoption(change)
  @expect.expect(queued.obsolete.length()).to_equal(1)
  @expect.expect(Some(queued.obsolete[0])).to_equal(real.request)
  let stale : @app.TriggerMutation = {
    project,
    run,
    rule: change.rule,
    revision: change.revision,
    mutation: digest,
    control: Adopt(empty_review.review, empty_review.issued),
  }
  try service.control_trigger(stale) catch {
    @server.TriggerMutationError::StaleReview => ()
    e => raise e
  } noraise {
    _ => fail("unreviewed handoff was replaced")
  }
  @expect.expect(service.reserve_next(project) is Some(_)).to_equal(true)
  @expect.expect(service.reserve_next(project)).to_equal(None)
  @expect.expect(file_host.calls).to_equal(0)
  let untouched = @fs.read_file(log).binary()
  let impact = service.preview_adoption(change)
  @expect.expect(impact.permitted).to_equal(true)
  @expect.expect(impact.previous).to_equal(selection.revision.to_string())
  @expect.expect(impact.obsolete.length()).to_equal(1)
  @expect.expect(impact.in_flight.length()).to_equal(0)
  @expect.expect(@fs.read_file(log).binary()).to_equal(untouched)
  let adopt : @app.TriggerMutation = {
    project,
    run,
    rule: change.rule,
    revision: change.revision,
    mutation: digest,
    control: Adopt(impact.review, impact.issued),
  }
  proposal.layers = @app.RevisionId("f".repeat(64))
  try service.control_trigger(adopt) catch {
    @server.TriggerMutationError::StaleReview => ()
    e => raise e
  } noraise {
    _ => fail("changed layers were adopted")
  }
  @expect.expect(@fs.read_file(log).binary()).to_equal(untouched)
  proposal.layers = digest
  let receipt = service.control_trigger(adopt)
  let restarted = @server.TriggerExecution(
    dir~,
    workspace_roots=() => [],
    now=() => now,
    live_runs=live,
    access=file_host,
  )
  @expect.expect(restarted.control_trigger(adopt)).to_equal(receipt)
  guard restarted.current(project, run) is Some(updated) else {
    fail("missing run")
  }
  @expect.expect(updated.rules[0].revision.text).to_equal(
    change.revision.to_string(),
  )
  @expect.expect(restarted.history(project)[0].status).to_equal(
    Closed(Obsolete),
  )
  let workspace = folder.child("editor")
  let settings = workspace.child(".mission-control")
  let packs = settings.child("workflows")
  @fs.mkdir(packs.to_string(), recursive=true)
  let toml = settings.child("workflow.toml").to_string()
  let config = "[workflow]\npreset = \"build\"\n"
  @fs.write_file(toml, config)
  let name = packs.child("build.yaml").to_string()
  let base = "workflow: build\r\ninitial: review\r\nstages: [{id: review}]\r\n# retain this\r\n"
  @fs.write_file(name, base)
  let draft : @app.TriggerDraft = {
    workspace: { project, workspace: @core.workspace_id_of(workspace), },
    workflow: @app.WireWorkflowName("build"),
    file: ".mission-control/workflows/build.yaml",
    policy_root: false,
    create: true,
    definition: declaration,
  }
  let locks = folder.child("locks")
  let editor = @server.TriggerEditor(service, workspace, locks)
  let review = service.preview_trigger_edit(workspace, draft)
  @expect.expect(review.permitted).to_equal(true)
  @expect.expect(review.rule).to_equal(selection.rule)
  @expect.expect(review.revision).to_equal(selection.revision)
  @expect.expect(@fs.read_file(name).text()).to_equal(base)
  for
    invalid in [
      { ..draft, policy_root: true, },
      { ..draft, file: "../build.yaml", },
      { ..draft, file: ".git/config.yaml", },
    ] {
    try service.preview_trigger_edit(workspace, invalid) catch {
      _ => ()
    } noraise {
      _ => fail("accepted wrong file or layer")
    }
  }
  let save : @app.TriggerSave = {
    draft,
    issued: review.issued,
    review: review.review,
    mutation: @app.RevisionId("8".repeat(64)),
  }
  @fs.write_file(
    name,
    base + "# someone else\r\n",
    create_mode=CreateOrTruncate,
  )
  try editor.save(save) catch {
    _ => ()
  } noraise {
    _ => fail("saved over a comment")
  }
  @expect.expect(@fs.read_file(name).text()).to_equal(
    base + "# someone else\r\n",
  )
  @fs.write_file(name, base, create_mode=CreateOrTruncate)
  @fs.write_file(toml, config + "# changed\n", create_mode=CreateOrTruncate)
  try editor.save(save) catch {
    _ => ()
  } noraise {
    _ => fail("ignored layer drift")
  }
  @expect.expect(@fs.read_file(name).text()).to_equal(base)
  @fs.write_file(toml, config, create_mode=CreateOrTruncate)
  let extension = packs.child("team.yaml").to_string()
  @fs.write_file(extension, "workflow: team\nextends: build\ntitle: Team\n")
  @fs.write_file(
    toml,
    "[workflow]\npreset = \"team\"\n",
    create_mode=CreateOrTruncate,
  )
  try service.preview_trigger_edit(workspace, draft) catch {
    @server.TriggerExecutionError::ControlRefused => ()
    e => raise e
  } noraise {
    _ => fail("a base pack key cannot identify the effective rule in team")
  }
  @fs.remove(extension)
  @fs.write_file(toml, config, create_mode=CreateOrTruncate)
  let read_host = { ..file_host, owner: actor(owner, [Inspect]), }
  let reader = @server.TriggerExecution(
    dir~,
    workspace_roots=() => [],
    now=() => now,
    access=read_host,
  )
  @expect.expect(reader.preview_trigger_edit(workspace, draft).permitted).to_equal(
    false,
  )
  try @server.TriggerEditor(reader, workspace, locks).save(save) catch {
    @server.TriggerExecutionError::ControlRefused => ()
    e => raise e
  } noraise {
    _ => fail("inspection authorized a save")
  }
  let competing = @server.TriggerEditor(service, workspace, locks, after_stage=async fn() {
    @fs.write_file(
      name,
      base + "# during staging\r\n",
      create_mode=CreateOrTruncate,
    )
  })
  try competing.save(save) catch {
    @server.TriggerMutationError::StaleReview => ()
    e => raise e
  } noraise {
    _ => fail("the staged write lost an edit")
  }
  @expect.expect(@fs.read_file(name).text()).to_equal(
    base + "# during staging\r\n",
  )
  @fs.write_file(name, base, create_mode=CreateOrTruncate)
  let written = editor.save(save)
  let applied = @fs.read_file(name).text()
  @expect.expect(applied.has_prefix(base)).to_equal(true)
  @expect.expect(applied.contains(file_rule.canonical())).to_equal(true)
  let journal = @fs.read_file(log).text()
  let lines = journal.trim_end().split("\n").map(s => s.to_owned()).collect()
  ignore(lines.pop())
  @fs.write_file(log, lines.join("\n") + "\n", create_mode=CreateOrTruncate)
  let recovery = @server.TriggerEditor(restarted, workspace, locks)
  @expect.expect(recovery.save(save)).to_equal(written)
  @expect.expect(@fs.read_file(name).text()).to_equal(applied)
  @fs.write_file(name, applied + "# later\r\n", create_mode=CreateOrTruncate)
  @expect.expect(recovery.save(save)).to_equal(written)
  @expect.expect(@fs.read_file(name).text()).to_equal(applied + "# later\r\n")
  @expect.expect(restarted.current(project, run)).to_equal(Some(updated))
  try recovery.save({ ..save, draft: { ..draft, create: false, }, }) catch {
    @server.TriggerMutationError::MutationConflict => ()
    e => raise e
  } noraise {
    _ => fail("reused a mutation for a different payload")
  }
  let workflow = @execution.Reference("build")
  host.open().bind(project, run, workflow, 1L, Confirmed([rule]))
  let command : @app.TriggerMutation = {
    project,
    run,
    rule: @app.TriggerKey(rule.id.text),
    revision: version,
    mutation: digest,
    control: Grant(@app.UnixMillis(50000L)),
  }
  let list : @app.TriggerRead = { project, run: Some(run), query: List, }
  let entries = host.open().read_triggers(list)
  @expect.expect(entries.length()).to_equal(1)
  @expect.expect(
    entries[0].detail is Definition({ paused: false, definition: None, .. }),
  ).to_equal(true)
  host
  .open()
  .bind(project, @app.LiveRunId("private"), workflow, 1L, Confirmed([rule]))
  @expect.expect(
    host
    .open()
    .read_triggers({ ..list, run: None, query: Show(command.rule), })
    .length(),
  ).to_equal(1)
  host.open().bind(project, second, workflow, 1L, Confirmed([rule]))
  let show = { ..list, query: Show(command.rule), }
  try host.open().read_triggers({ ..show, run: None, }) catch {
    @server.TriggerQueryError::AmbiguousRun => ()
    e => raise e
  } noraise {
    _ => fail("an ambiguous query selected one run")
  }
  @expect.expect(host.open().read_triggers(show).length()).to_equal(1)
  let issued = host.open().control_trigger(command)
  let revoke = {
    ..command,
    mutation: @app.RevisionId("2".repeat(64)),
    control: Revoke(issued.reference),
  }
  let revoked = host.open().control_trigger(revoke)
  @expect.expect(host.open().control_trigger(command)).to_equal(issued)
  @expect.expect(host.open().control_trigger(revoke)).to_equal(revoked)
  try host.open().control_trigger({ ..command, control: Pause, }) catch {
    @server.TriggerMutationError::MutationConflict => ()
    e => raise e
  } noraise {
    _ => fail("reused a grant request for a pause")
  }
  let restricted = { ..host, owner: actor(owner, [RunCheck, Delegate]), }
  try restricted.open().control_trigger(command) catch {
    @policy.Refusal::MissingRight(Inspect) => ()
    e => raise e
  } noraise {
    _ => fail("disclosed a revoked caller's receipt")
  }
  let pause = {
    ..command,
    mutation: @app.RevisionId("3".repeat(64)),
    control: Pause,
  }
  let limited = { ..host, owner: actor(owner, [Inspect, ReadAudit]), }
  try limited.open().control_trigger(pause) catch {
    @policy.Refusal::MissingRight(Pause) => ()
    e => raise e
  } noraise {
    _ => fail("inspection authorized a pause")
  }
  let paused = host.open().control_trigger(pause)
  let scope : @execution.Scope = { workflow, rule: rule.id, }
  @expect.expect(host.open().paused(project, scope)).to_equal(true)
  ignore(
    host
    .open()
    .control_trigger({
      ..command,
      mutation: @app.RevisionId("4".repeat(64)),
      control: Resume,
    }),
  )
  @expect.expect(host.open().control_trigger(pause)).to_equal(paused)
  @expect.expect(host.open().paused(project, scope)).to_equal(false)
  let ids = host
    .open()
    .handoff(
      project,
      {
        observed: now,
        occurrence: @execution.Reference("next"),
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
  ignore(host.open().reserve_next(project))
  host.available = false
  @expect.expect(host.open().dispatch(project, id)).to_equal(None)
  host.available = true
  @expect.expect(host.open().dispatch(project, id)).to_equal(None)
  let pending = host.open().approval_history(project, id)
  @expect.expect(pending.map(c => c.state)).to_equal([Requested])
  let approve = {
    ..command,
    mutation: @app.RevisionId("5".repeat(64)),
    control: Approve(@app.ActionItemId(id.text), pending[0].review.payload),
  }
  let queue = { ..list, query: Approvals, }
  let before = host.open().read_triggers(queue)
  @expect.expect(before.length()).to_equal(1)
  @expect.expect(before[0].detail is Approval(_)).to_equal(true)
  @expect.expect(restricted.open().read_triggers(queue).length()).to_equal(0)
  @expect.expect(host.open().approval_history(project, id)).to_equal(pending)
  let receipts = []
  @async.with_task_group(group => {
    for _ in 0..<2 {
      group.spawn_bg(() => receipts.push(host.open().control_trigger(approve)))
    }
  })
  @expect.expect(receipts.length()).to_equal(2)
  @expect.expect(receipts[0]).to_equal(receipts[1])
  ignore(host.open().dispatch(project, id))
  @expect.expect(host.open().control_trigger(approve)).to_equal(receipts[0])
  @expect.expect(host.open().approval_history(project, id).map(c => c.state)).to_equal([
      Requested,
      Approved,
      Consumed,
    ],
  )
  @expect.expect(host.calls).to_equal(1)
  @expect.expect(host.open().read_triggers(queue).length()).to_equal(0)
  let history = { ..list, query: History(Some(command.rule)), }
  let workspace = @app.WorkspaceId("urn:mc:ws:packet-00000001")
  let other_project = @app.ProjectId("urn:mc:proj:other-00000001")
  let path_digest = @app.TriggerDocument::digest_path(
    "openspec/changes/change-1/proposal.md",
  )
  let linked = @server.TriggerExecution(
    dir=host.root,
    workspace_roots=() => [],
    now=() => host.now,
    access=host,
    document=(caller, request, ref_) => {
      let scope = if ref_ == request.id {
        caller.project
      } else {
        other_project
      }
      Some({
        workspace: { project: scope, workspace, },
        item: "change-1",
        path_digest,
        role: Proposal,
        step: 1,
      })
    },
  )
  let finished = linked.read_triggers(history)
  @expect.expect(finished.length()).to_equal(1)
  @expect.expect(finished[0].detail is Activity({ status: "passed", .. })).to_equal(
    true,
  )
  guard finished[0].detail is Activity({ audit: Some(trace), .. }) else {
    fail("missing audit")
  }
  @expect.expect(trace.decisions.map(d => d.outcome)).to_equal([
    "indeterminate", "approval requested", "approved", "approval consumed",
  ])
  @expect.expect(trace.decisions[2].actor).to_equal(
    Some(pending[0].review.owner),
  )
  @expect.expect(trace.decisions[3].actor).to_equal(
    Some(pending[0].review.actor),
  )
  @expect.expect(trace.inputs.is_empty()).to_equal(false)
  @expect.expect(trace.outputs.is_empty()).to_equal(false)
  @expect.expect(trace.documents.length()).to_equal(1)
  @expect.expect(trace.documents[0].reference).to_equal(trace.outputs[0])
  let unlinked = host.open().read_triggers(history)
  guard unlinked[0].detail is Activity({ audit: Some(unresolved), .. }) else {
    fail("missing audit")
  }
  @expect.expect(unresolved.documents.is_empty()).to_equal(true)
  let full = host.open().read_triggers(list)
  guard full[0].detail is Definition({ overview: Some(info), .. }) else {
    fail("missing overview")
  }
  @expect.expect(info.latest).to_equal(Some("passed"))
  @expect.expect(
    info.permissions.history &&
    info.permissions.pause &&
    info.permissions.can_resume,
  ).to_equal(true)
  let blind = { ..host, owner: actor(owner, [Inspect]), }
  @expect.expect(blind.open().read_triggers(history).length()).to_equal(0)
  let restricted = blind.open().read_triggers(list)
  @expect.expect(restricted.length()).to_equal(1)
  guard restricted[0].detail is Definition({ overview: Some(minimal), .. }) else {
    fail("no restricted overview")
  }
  @expect.expect(minimal.latest).to_equal(None)
  @expect.expect(
    minimal.permissions.history ||
    minimal.permissions.pause ||
    minimal.permissions.adopt ||
    minimal.permissions.delegate ||
    minimal.permissions.edit ||
    minimal.permissions.evaluate ||
    minimal.permissions.can_resume,
  ).to_equal(false)
  for (label, race) in [("decline", false), ("compete", true)] {
    let batch = host
      .open()
      .handoff(
        project,
        {
          observed: now,
          occurrence: @execution.Reference(label),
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
    let req = batch[0]
    ignore(host.open().reserve_next(project))
    ignore(host.open().dispatch(project, req))
    let key = @app.ActionItemId(req.text)
    let review_id = host.open().approval_history(project, req)[0].review.payload
    let deny = {
      ..command,
      mutation: @app.RevisionId((if race { "a" } else { "b" }).repeat(64)),
      control: Reject(key, review_id),
    }
    if race {
      let permit = {
        ..approve,
        mutation: @app.RevisionId("c".repeat(64)),
        control: Approve(key, review_id),
      }
      let accepted = []
      @async.with_task_group(group => {
        for choice in [deny, permit] {
          group.spawn_bg(() => {
            let result = host.open().control_trigger(choice) catch {
                @server.TriggerExecutionError::ControlRefused => return
                e => raise e
              }
            accepted.push(result)
          })
        }
      })
      @expect.expect(accepted.length()).to_equal(1)
      @expect.expect(host.open().approval_history(project, req).length()).to_equal(
        2,
      )
    } else {
      ignore(host.open().control_trigger(deny))
      let entries = host.open().read_triggers(history)
      @expect.expect(
        entries
        .iter()
        .any(e => {
          e.detail is Activity(a) &&
          a.request == key &&
          a.reason == Some("approval_rejected") &&
          a.audit is Some(trail) &&
          trail.decisions.map(d => d.outcome) ==
          ["approval requested", "rejected"]
        }),
      ).to_equal(true)
    }
    @expect.expect(host.open().read_triggers(queue).length()).to_equal(0)
  }
  let follow = @execution.Rule(
    id=@execution.Reference("todo"),
    revision=rule.revision,
    source=check,
    action=CreateActionItem("Review limits"),
    policy=Automatic,
    cooldown_ms=0L,
  )
  let inbox = @app.LiveRunId("inbox")
  resources.push(
    (@policy.resource(tenant, project, Trigger(follow.id)), Some(root)),
  )
  resources.push((@policy.resource(tenant, project, Run(inbox)), Some(root)))
  let responder = {
    ..host,
    run: inbox,
    owner: actor(owner, rights),
    dispatch: { ..host.dispatch, context: actor(worker, rights), },
  }
  responder.open().bind(project, inbox, workflow, 1L, Confirmed([follow]))
  let items = responder
    .open()
    .handoff(
      project,
      {
        observed: now,
        occurrence: @execution.Reference("answer"),
        inputs: [check],
        event: Active,
        cause: Independent,
      },
      [
        {
          run: inbox,
          rule: follow.id,
          revision: follow.revision,
          source: check,
          conditions: Match,
        },
      ],
    )
  ignore(responder.open().reserve_next(project))
  ignore(responder.open().dispatch(project, items[0]))
  let actions = { ..list, run: Some(inbox), query: Actions, }
  @expect.expect(responder.open().read_triggers(actions).length()).to_equal(1)
  let text = @app.TriggerAnswer("Keep the current limit")
  let response = {
    ..command,
    run: inbox,
    rule: @app.TriggerKey(follow.id.text),
    mutation: @app.RevisionId("6".repeat(64)),
    control: Respond(@app.ActionItemId(items[0].text), text),
  }
  let accepted = responder.open().control_trigger(response)
  @expect.expect(responder.open().control_trigger(response)).to_equal(accepted)
  @expect.expect(responder.open().read_triggers(actions).length()).to_equal(0)
  let after = responder
    .open()
    .read_triggers({ ..actions, query: History(None), })
  guard after[0].detail is Activity(activity) else { fail("no response") }
  @expect.expect(activity.answer).to_equal(Some(text))
  try
    responder
    .open()
    .control_trigger({ ..response, mutation: @app.RevisionId("7".repeat(64)), })
  catch {
    @server.TriggerExecutionError::ControlRefused => ()
    e => raise e
  } noraise {
    _ => fail("answered twice")
  }
  let role = @execution.Reference("delivery-manager")
  let ask = @execution.Rule(
    id=@execution.Reference("budget"),
    revision=rule.revision,
    source=check,
    action=EnlistAgent(role),
    policy=Automatic,
    cooldown_ms=0L,
  )
  let budget = @app.LiveRunId("budget")
  for target in [@policy.Target::Agent(role), Trigger(ask.id), Run(budget)] {
    resources.push((@policy.resource(tenant, project, target), Some(root)))
  }
  let manager = {
    ..host,
    run: budget,
    owner: actor(owner, rights),
    dispatch: {
      ..host.dispatch,
      context: actor(worker, rights),
      limits: { ..host.dispatch.limits, capability: BudgetedVerdict, },
    },
  }
  let questions = @server.TriggerExecution(
    dir=folder,
    workspace_roots=() => [],
    now=() => now,
    access=manager,
    decision=manager,
    providers=QuestionProvider::{ scope: false, },
  )
  questions.bind(project, budget, workflow, 1L, Confirmed([ask]))
  let ticket = questions.handoff(
      project,
      {
        observed: now,
        occurrence: @execution.Reference("budget-crossing"),
        inputs: [check],
        event: Active,
        cause: Independent,
      },
      [
        {
          run: budget,
          rule: ask.id,
          revision: ask.revision,
          source: check,
          conditions: Match,
        },
      ],
    )[0]
  ignore(questions.reserve_next(project))
  ignore(questions.dispatch(project, ticket))
  let inbox_query = { ..actions, run: Some(budget), }
  let notices = manager.open().read_triggers(inbox_query)
  guard notices is [{ detail: Action(question), .. }] else {
    fail("missing owner question")
  }
  @expect.expect(question.question).to_equal(true)
  @expect.expect(question.text).to_equal("Split the work?")
  @expect.expect(question.request.to_string()).to_equal(ticket.text)
  let reply = {
    ..response,
    run: budget,
    rule: @app.TriggerKey(ask.id.text),
    mutation: @app.RevisionId("d".repeat(64)),
    control: Respond(question.request, text),
  }
  let answered = manager.open().control_trigger(reply)
  @expect.expect(manager.open().control_trigger(reply)).to_equal(answered)
  @expect.expect(manager.open().read_triggers(inbox_query).length()).to_equal(0)
  let archived = manager
    .open()
    .read_triggers({ ..inbox_query, query: History(None), })
  guard archived is [{ detail: Activity(entry), .. }] else {
    fail("missing owner reply")
  }
  @expect.expect(entry.answer).to_equal(Some(text))
  @expect.expect(entry.request).to_equal(question.request)
  let scope = @server.TriggerExecution(
    dir=folder,
    workspace_roots=() => [],
    now=() => now,
    access=manager,
    decision=manager,
    providers=QuestionProvider::{ scope: true, },
  )
  let scope_id = scope.handoff(
      project,
      {
        observed: now,
        occurrence: @execution.Reference("scope-crossing"),
        inputs: [check],
        event: Active,
        cause: Independent,
      },
      [
        {
          run: budget,
          rule: ask.id,
          revision: ask.revision,
          source: check,
          conditions: Match,
        },
      ],
    )[0]
  ignore(scope.reserve_next(project))
  ignore(scope.dispatch(project, scope_id))
  guard manager.open().read_triggers(inbox_query)
    is [{ detail: Action(item), .. }] &&
    item.request.to_string() == scope_id.text else {
    fail("scope decision missing")
  }
  let reviewer = { ..owner, subject: @auth.Subject::parse("reviewer"), }
  let other = { ..manager, owner: actor(reviewer, rights), }
  let resolve = {
    ..reply,
    mutation: @app.RevisionId("e".repeat(64)),
    control: Respond(item.request, text),
  }
  @expect.expect(other.open().read_triggers(inbox_query).is_empty()).to_equal(
    true,
  )
  try other.open().control_trigger(resolve) catch {
    @server.TriggerExecutionError::ControlRefused => ()
    e => raise e
  } noraise {
    _ => fail("non-owner resolved scope")
  }
  ignore(manager.open().control_trigger(resolve))
  @expect.expect(manager.open().read_triggers(inbox_query).is_empty()).to_equal(
    true,
  )
}
