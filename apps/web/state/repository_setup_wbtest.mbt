///|
fn sample_repository_report() -> @app.RepositorySetupReport {
  {
    path: "/code/calendar",
    keep: ["Git history", "Workflow"],
    add: ["kb/index.md"],
    conflicts: [],
    digest: "digest",
    detected: { product: false, knowledge: false, workflow: true, },
    demo: false,
    applied: false,
    open: None,
  }
}

///|
test "repository inspection preserves the selected workspace and cannot confirm stale choices" {
  let view = connected_view()
  let workspace = sample_workspace(2, "peer", "/work/docs")
  let target : @app.RepositoryTarget = Registered(id(2), Some(workspace.id))
  let (opened, effects) = step(
    view.model,
    RepositoryChanged(Begin(target, "source")),
  )
  let epoch = opened.repository_epoch
  let initial : @app.RepositorySetupRequest = {
    target,
    options: repository_defaults,
    confirm: None,
  }
  let report = sample_repository_report()
  let (inspected, _) = step(opened, RepositoryChanged(Reply(epoch, Ok(report))))
  let (waiting, _) = step(inspected, RepositoryChanged(Preview))
  let (edited, _) = step(waiting, RepositoryChanged(Product(false)))
  let (late, _) = step(
    edited,
    RepositoryChanged(Reply(waiting.repository_epoch, Ok(report))),
  )
  let (_, ignored) = step(late, RepositoryChanged(Apply))
  @expect.expect_all(s => {
    s
    .expect(effects.contains(Call(RepositorySetup(epoch, initial))))
    .to_equal(true)
    s
    .expect(inspected.repository.map(d => d.options.workflow))
    .to_equal(Some(true))
    s.expect(late.repository.map(d => d.phase)).to_equal(Some(Editing))
    s
    .expect(ignored.iter().any(e => e is Call(RepositorySetup(_, _))))
    .to_equal(false)
  })
  let (review, _) = step(late, RepositoryChanged(Preview))
  let (ready, _) = step(
    review,
    RepositoryChanged(Reply(review.repository_epoch, Ok(report))),
  )
  let (applying, effects) = step(ready, RepositoryChanged(Apply))
  let (_, repeat) = step(applying, RepositoryChanged(Apply))
  let expected : @app.RepositorySetupRequest = {
    target,
    options: { product: false, knowledge: true, workflow: true, },
    confirm: Some(report.digest),
  }
  @expect.expect_all(s => {
    s
    .expect(
      effects.contains(
        Call(RepositorySetup(applying.repository_epoch, expected)),
      ),
    )
    .to_equal(true)
    s
    .expect(repeat.iter().any(e => e is Call(RepositorySetup(_, _))))
    .to_equal(false)
  })
}

///|
test "repository cancel ignores a late inspection and conflicts never send a confirmation" {
  let model = connected_view().model
  let (first, _) = step(
    model,
    RepositoryChanged(Begin(Registered(id(1), None), "source")),
  )
  let (cancelled, fx) = step(first, RepositoryChanged(Cancel))
  let (second, _) = step(
    cancelled,
    RepositoryChanged(Begin(Starter("new"), "source")),
  )
  let report = sample_repository_report()
  let (late, _) = step(
    second,
    RepositoryChanged(Reply(first.repository_epoch, Ok(report))),
  )
  let (review, _) = step(late, RepositoryChanged(Preview))
  let conflict = { ..report, conflicts: ["Path exists"], }
  let (blocked, _) = step(
    review,
    RepositoryChanged(Reply(review.repository_epoch, Ok(conflict))),
  )
  let (_, refused) = step(blocked, RepositoryChanged(Apply))
  let (back, _) = step(blocked, RepositoryChanged(Back))
  @expect.expect_all(s => {
    s.expect(cancelled.repository).to_equal(None)
    s.expect(cancelled.strip).to_equal(model.strip)
    s.expect(fx.contains(FocusElementId("source"))).to_equal(true)
    s.expect(late.repository).to_equal(second.repository)
    s
    .expect(refused.iter().any(e => e is Call(RepositorySetup(_, _))))
    .to_equal(false)
    s.expect(back.repository.map(d => d.phase)).to_equal(Some(Editing))
  })
}

///|
test "a reopened demo scopes Home calls and agent sessions to its workspace" {
  let a = { ..registered_project(1, "/demos/one"), demo: true, }
  let b = { ..registered_project(2, "/demos/two"), demo: true, }
  let ordinary = registered_project(3, "/code/private")
  let ws = sample_workspace(1, "main", "/demos/one")
  let model = {
    ..connected_view().model,
    projects: Some([a, b, ordinary]),
    strip: Home,
    open_place: WorkspaceRoute(a.id, ws.id),
  }
  let set = @app.WorkspaceSet([ws], default_id=ws.id)
  let (home, effects) = step(model, WorkspacesListed(a.id, Populated(set)))
  let (still_home, _) = step(home, TodayProjectChosen(None))
  let (_, agent) = step(still_home, ActionChosen(SelectStripItem(Agents)))
  @expect.expect_all(s => {
    s.expect(still_home.today_project).to_equal(Some(a.id))
    s.expect(still_home.activity_projects().length()).to_equal(1)
    s.expect(actions(still_home).contains(EnlistAgent)).to_equal(false)
    s.expect(Action::EnlistAgent.enabled(still_home)).to_equal(false)
    s.expect(actions(still_home).contains(OpenAgentSessions)).to_equal(true)
    s.expect(effects.contains(Call(ReadRuns(a.id)))).to_equal(true)
    s.expect(effects.contains(Call(ReadRuns(b.id)))).to_equal(false)
    s.expect(effects.contains(Call(ReadRuns(ordinary.id)))).to_equal(false)
    s
    .expect(agent.iter().any(e => e is Call(ListAgentProviders(_, _))))
    .to_equal(false)
    s
    .expect(
      agent
      .iter()
      .any(e => {
        e is Call(ListAgentSessions(_, req)) &&
        req.workspace_id == Some(ws.id.to_string())
      }),
    )
    .to_equal(true)
  })
}

///|
test "changing repository mode uses the latest name or path" {
  let (start, _) = step(
    connected_view().model,
    RepositoryChanged(Begin(Demo("orbit-calendar"), "source")),
  )
  let (named, _) = step(start, RepositoryChanged(EditTarget("my-starter")))
  let (starter, _) = step(named, RepositoryChanged(DemoMode(false)))
  let (renamed, _) = step(starter, RepositoryChanged(EditTarget("my-work")))
  let (path, _) = step(
    renamed,
    RepositoryChanged(SelectProject(Existing("/docs"))),
  )
  let (copy, _) = step(path, RepositoryChanged(DemoMode(true)))
  let (edited, _) = step(copy, RepositoryChanged(EditTarget("/new")))
  @expect.expect_all(s => {
    s
    .expect(starter.repository.map(d => d.target))
    .to_equal(Some(Starter("my-starter")))
    s
    .expect(copy.repository.map(d => d.target))
    .to_equal(Some(CopyPath("/docs")))
    s
    .expect(renamed.repository.map(d => d.target))
    .to_equal(Some(Starter("my-work")))
    s
    .expect(edited.repository.map(d => d.target))
    .to_equal(Some(CopyPath("/new")))
  })
}

///|
test "setup waits for an explicit workspace and keeps the choice in guided and demo reviews" {
  let current = registered_project(1, "/current")
  let project = registered_project(2, "/other")
  let base = sample_workspace(2, "base", "/other")
  let peer = sample_workspace(3, "peer", "/other-peer")
  let set = @app.WorkspaceSet([base, peer], default_id=base.id)
  let initial = {
    ..connected_view().model,
    open_place: WorkspaceRoute(current.id, ws_id(1)),
    projects: Some([current, project]),
    workspaces: [(project.id, Ready(Populated(set)))],
  }
  let (waiting, effects) = step(
    initial,
    RepositoryChanged(Begin(Registered(project.id, None), "other")),
  )
  let (unselected, _) = step(waiting, RepositoryChanged(DemoMode(true)))
  let (_, no_preview) = step(unselected, RepositoryChanged(Preview))
  let target : @app.RepositoryTarget = Registered(project.id, Some(peer.id))
  let (selected, reads) = step(
    waiting,
    RepositoryChanged(SelectProject(target)),
  )
  let (inspected, _) = step(
    selected,
    RepositoryChanged(
      Reply(selected.repository_epoch, Ok(sample_repository_report())),
    ),
  )
  let (_, guided) = step(inspected, RepositoryChanged(Preview))
  let (copy, _) = step(inspected, RepositoryChanged(DemoMode(true)))
  let (_, preview) = step(copy, RepositoryChanged(Preview))
  let demo : @app.RepositoryTarget = DemoCopy(project.id, Some(peer.id))
  @expect.expect_all(s => {
    s.expect(effects.iter().any(e => e is Call(_))).to_equal(false)
    s.expect(no_preview.iter().any(e => e is Call(_))).to_equal(false)
    s
    .expect(
      reads
      .iter()
      .any(e => {
        e is Call(RepositorySetup(_, req)) &&
        req.target == target &&
        req.confirm is None
      }),
    )
    .to_equal(true)
    s
    .expect(
      guided
      .iter()
      .any(e => e is Call(RepositorySetup(_, req)) && req.target == target),
    )
    .to_equal(true)
    s
    .expect(
      preview
      .iter()
      .any(e => e is Call(RepositorySetup(_, req)) && req.target == demo),
    )
    .to_equal(true)
    s.expect(copy.open_place).to_equal(initial.open_place)
  })
}

///|
test "applying a no-op to the current workspace preserves product, configuration and agent drafts" {
  let project = registered_project(1, "/code/calendar")
  let ws = sample_workspace(1, "calendar", "/code/calendar")
  let set = @app.WorkspaceSet([ws], default_id=ws.id)
  let initial = connected_view().model
  let product = {
    ..ProductStudioDraft::new_create(kind=Product, report=None),
    title: "My draft",
  }
  let studio = { ..initial.products_authoring, draft: Some(product), }
  let composer = {
    ..initial.agents.composer,
    prompt: "Unsent text",
    workspace_id: Some(ws.id.to_string()),
  }
  let active = {
    ..initial,
    projects: Some([project]),
    open_place: WorkspaceRoute(project.id, ws.id),
    workspaces: [(project.id, Ready(Populated(set)))],
    products_authoring: studio,
    products_selection: CreateDraft,
    agents: { ..initial.agents, composer, },
    config_editor_drafts: [(Project, "Edit"), (LocalOverride, "Local edit")],
  }
  let target : @app.RepositoryTarget = Registered(project.id, Some(ws.id))
  let (start, _) = step(active, RepositoryChanged(Begin(target, "source")))
  let report = { ..sample_repository_report(), add: [], }
  let (inspected, _) = step(
    start,
    RepositoryChanged(Reply(start.repository_epoch, Ok(report))),
  )
  let (pending, _) = step(inspected, RepositoryChanged(Preview))
  let (review, _) = step(
    pending,
    RepositoryChanged(Reply(pending.repository_epoch, Ok(report))),
  )
  let (applying, _) = step(review, RepositoryChanged(Apply))
  let result = {
    ..report,
    applied: true,
    open: Some({ project: project.id, workspace: ws.id, }),
  }
  let (done, _) = step(
    applying,
    RepositoryChanged(Reply(applying.repository_epoch, Ok(result))),
  )
  @expect.expect_all(s => {
    s.expect(done.repository).to_equal(None)
    s.expect(done.products_authoring).to_equal(studio)
    s.expect(done.products_selection).to_equal(CreateDraft)
    s.expect(done.config_editor_drafts).to_equal(active.config_editor_drafts)
    s.expect(done.agents.composer).to_equal(composer)
  })
  for
    model in [
      {
        ..active,
        products_authoring: initial.products_authoring,
        config_editor_drafts: [],
      },
      {
        ..active,
        products_authoring: initial.products_authoring,
        agents: initial.agents,
      },
      { ..active, config_editor_drafts: [], agents: initial.agents, },
    ] {
    let (opened, _) = step(
      model,
      RepositoryChanged(Begin(Demo("example"), "source")),
    )
    let (pending, _) = step(opened, RepositoryChanged(Preview))
    let (review, _) = step(
      pending,
      RepositoryChanged(Reply(pending.repository_epoch, Ok(report))),
    )
    let (blocked, effects) = step(review, RepositoryChanged(Apply))
    @expect.expect_all(s => {
      s.expect(effects.iter().any(e => e is Call(_))).to_equal(false)
      s
      .expect(blocked.repository.map(d => d.phase))
      .to_equal(Some(Reviewed(report)))
      s
      .expect(
        blocked.repository.bind(d => d.switch_warning(blocked, report))
        is Some(_),
      )
      .to_equal(true)
      s.expect(blocked.open_place).to_equal(active.open_place)
    })
  }
}
