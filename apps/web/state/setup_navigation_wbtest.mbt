///|
test "first use selects Setup only until the person chooses a tab" {
  let start = TestView(strip=Home).model
  let (pending, _) = step(start, ConnectionChanged(Connected))
  let report = { ..home_view().model.setup.report.unwrap(), first_use: true, }
  let reply : Msg = SetupChanged(
    Loaded(pending.setup.epoch, Status, Ok(report)),
  )
  let (welcome, _) = step(pending, reply)
  let (reviews, _) = step(pending, HomeSubTabMoved(MyReviews))
  let (today, _) = step(reviews, HomeSubTabMoved(Today))
  let (delayed, fx) = step(today, reply)
  let action : @app.SetupAction = Skip({ project: None, step: "later", })
  let (saving, _) = step(welcome, SetupChanged(Save(action, None)))
  let (later, focus) = step(
    saving,
    SetupChanged(Loaded(saving.setup.epoch, action, Ok(report))),
  )
  @expect.expect_all(s => {
    s.expect(welcome.home_view).to_equal(Setup)
    s.expect(welcome.setup.screen).to_equal(Some(Profile))
    s.expect(delayed.home_view).to_equal(Today)
    s.expect(delayed.setup.screen).to_equal(None)
    s
    .expect(fx.contains(Focus(LiveItemTrigger("mc-setup-heading"))))
    .to_equal(false)
    s.expect(later.home_view).to_equal(Today)
    s.expect(focus.contains(Focus(HomeSubTab(Today)))).to_be_true()
  })
}

///|
test "setup drafts belong to a checkout and survive the checklist, tabs and project changes" {
  let start = home_view().model
  let base = start.setup.report.unwrap()
  let one = project(1, "/code/research")
  let two = project(2, "/work/docs")
  let main = sample_workspace(1, "main", one.path)
  let peer = sample_workspace(2, "docs", two.path)
  let first = {
    ..base,
    project: Some(one),
    workspace: Some(main),
    associations: { ..base.associations, writable: true, },
  }
  let second = { ..base, project: Some(two), workspace: Some(peer), }
  let (scoped, _) = step(start, TodayProjectChosen(Some(one.id)))
  let (loaded, _) = step(
    scoped,
    SetupChanged(Loaded(scoped.setup.epoch, Status, Ok(first))),
  )
  let (opening, _) = step(loaded, HomeSubTabMoved(Setup))
  assert_true(opening.setup.pending)
  let (tab, _) = step(
    opening,
    SetupChanged(Loaded(opening.setup.epoch, Status, Ok(first))),
  )
  let (catalog, _) = step(tab, SetupChanged(Go(Catalog)))
  let (products, _) = step(catalog, SetupChanged(Association(Filter(Product))))
  let (creating, _) = step(products, SetupChanged(Association(StartCreation)))
  let (draft, _) = step(creating, SetupChanged(Edit(Product("Moonbase"))))
  let (today, _) = step(draft, HomeSubTabMoved(Today))
  let (back, _) = step(today, HomeSubTabMoved(Setup))
  let (overview, _) = step(back, SetupChanged(Checklist))
  let (reading, _) = step(overview, SetupChanged(SelectProject(two.id)))
  let (stale, _) = step(
    reading,
    SetupChanged(Loaded(scoped.setup.epoch, Status, Ok(first))),
  )
  let (other, _) = step(
    stale,
    SetupChanged(Loaded(reading.setup.epoch, Status, Ok(second))),
  )
  let (blank, _) = step(other, SetupChanged(Go(Catalog)))
  let (reload, _) = step(blank, SetupChanged(SelectProject(one.id)))
  let (restored, _) = step(
    reload,
    SetupChanged(Loaded(reload.setup.epoch, Status, Ok(first))),
  )
  let (editor, _) = step(restored, SetupChanged(Go(Catalog)))
  let (_, fx) = step(editor, SetupChanged(Association(Preview)))
  @expect.expect_all(s => {
    s.expect(back.setup.draft.product).to_equal("Moonbase")
    s.expect(overview.setup.screen).to_equal(None)
    s.expect(stale.setup.pending).to_be_true()
    s.expect(stale.setup.report).to_equal(None)
    s.expect(other.today_project).to_equal(Some(one.id))
    s.expect(other.setup_project_id()).to_equal(Some(two.id))
    s.expect(blank.setup.draft.product).to_equal("")
    s.expect(editor.setup.draft.product).to_equal("Moonbase")
    s
    .expect(
      fx
      .iter()
      .any(e => {
        e is Call(GuidedSetup(_, req)) &&
        req.project == Some(one.id) &&
        req.workspace == Some(main.id) &&
        req.action is PreviewCreation(_)
      }),
    )
    .to_be_true()
  })
}

///|
test "discovery from Setup focuses Today, isolates the read and keeps the editor" {
  let view = home_view()
  view.send(SetupChanged(Begin(Repository)))
  view.send(SetupChanged(Edit(Path("/work/pending"))))
  let (reading, fx) = step(view.model, DiscoverActivity(id(2)))
  let (tracked, _) = step(reading, ReturnToTracked)
  let (editor, _) = step(tracked, HomeSubTabMoved(Setup))
  @expect.expect_all(s => {
    s.expect(reading.home_view).to_equal(Today)
    s.expect(reading.discovery).to_equal(Some(id(2)))
    s.expect(fx.contains(Focus(HomeSubTab(Today)))).to_be_true()
    s.expect(editor.discovery).to_equal(None)
    s.expect(editor.setup.draft.path).to_equal("/work/pending")
  })
}

///|
test "leaving a repository preview keeps inputs but never restores consent or an old reply" {
  let home = home_view().model
  let (editor, _) = step(
    home,
    RepositoryChanged(Begin(Starter("sample"), "source")),
  )
  let (waiting, _) = step(editor, RepositoryChanged(Preview))
  let (reviews, _) = step(waiting, HomeSubTabMoved(MyReviews))
  let (resumed, _) = step(reviews, HomeSubTabMoved(Setup))
  let (late, _) = step(
    resumed,
    RepositoryChanged(
      Reply(waiting.repository_epoch, Ok(sample_repository_report())),
    ),
  )
  let (_, fx) = step(late, RepositoryChanged(Apply))
  @expect.expect_all(s => {
    s.expect(reviews.repository).to_equal(None)
    s
    .expect(late.repository.map(d => d.target))
    .to_equal(Some(Starter("sample")))
    s.expect(late.repository.map(d => d.phase)).to_equal(Some(Editing))
    s
    .expect(fx.iter().any(e => e is Call(RepositorySetup(_, _))))
    .to_equal(false)
  })
}

///|
test "reconnection keeps the editing workspace until that project is removed" {
  let home = home_view().model
  let project = project(2, "/work/docs")
  let peer = sample_workspace(3, "peer", "/work/peer")
  let report = {
    ..home.setup.report.unwrap(),
    project: Some(project),
    workspace: Some(peer),
  }
  let (tab, _) = step(home, HomeSubTabMoved(Setup))
  let (reading, _) = step(tab, SetupChanged(SelectProject(project.id)))
  let (loaded, _) = step(
    reading,
    SetupChanged(Loaded(reading.setup.epoch, Status, Ok(report))),
  )
  let (editor, _) = step(loaded, SetupChanged(Go(Catalog)))
  let (draft, _) = step(editor, SetupChanged(Edit(Product("Iteration"))))
  let (lost, _) = step(draft, ConnectionChanged(Reconnecting))
  let (refresh, fx) = step(lost, ConnectionChanged(Connected))
  let (resumed, _) = step(
    refresh,
    SetupChanged(Loaded(refresh.setup.epoch, Status, Ok(report))),
  )
  let (removed, _) = step(resumed, ProjectsListed([]))
  @expect.expect_all(s => {
    s
    .expect(
      fx
      .iter()
      .any(e => {
        e is Call(GuidedSetup(_, req)) &&
        req.project == Some(project.id) &&
        req.workspace == Some(peer.id)
      }),
    )
    .to_be_true()
    s.expect(resumed.setup.draft.product).to_equal("Iteration")
    s.expect(resumed.setup.screen).to_equal(Some(Catalog))
    s.expect(removed.setup_project_id()).to_equal(None)
    s.expect(removed.setup.report).to_equal(None)
  })
}

///|
test "narrow Cancel prefers the original repository control before a tab fallback" {
  let model = { ..home_view().model, window: Small, }
  let (setup, _) = step(model, HomeSubTabMoved(Setup))
  let (repo, _) = step(
    setup,
    RepositoryChanged(Begin(Existing(""), "mc-existing-repository")),
  )
  let (back, effects) = step(repo, RepositoryChanged(Cancel))
  @expect.expect_all(s => {
    s.expect(back.home_view).to_equal(Setup)
    s
    .expect(effects)
    .to_equal([
      FocusElementId("mc-existing-repository"),
      KeepFocusOn(HomeSubTab(Setup)),
    ])
  })
}

///|
test "applying repository setup preserves the current and parked catalog drafts" {
  let start = home_view().model
  let one = project(1, "/code/research")
  let two = project(2, "/work/docs")
  let main = sample_workspace(1, "main", one.path)
  let peer = sample_workspace(2, "docs", two.path)
  let base = start.setup.report.unwrap()
  let first = { ..base, project: Some(one), workspace: Some(main), }
  let second = { ..base, project: Some(two), workspace: Some(peer), }
  let (scoped, _) = step(start, TodayProjectChosen(Some(one.id)))
  let (loaded, _) = step(
    scoped,
    SetupChanged(Loaded(scoped.setup.epoch, Status, Ok(first))),
  )
  let (opening, _) = step(loaded, HomeSubTabMoved(Setup))
  assert_true(opening.setup.pending)
  let (tab, _) = step(
    opening,
    SetupChanged(Loaded(opening.setup.epoch, Status, Ok(first))),
  )
  let (catalog, _) = step(tab, SetupChanged(Go(Catalog)))
  let (draft, _) = step(catalog, SetupChanged(Edit(Product("Moonbase"))))
  let (reading, _) = step(draft, SetupChanged(SelectProject(two.id)))
  let (other, _) = step(
    reading,
    SetupChanged(Loaded(reading.setup.epoch, Status, Ok(second))),
  )
  let (editor, _) = step(other, SetupChanged(Go(Catalog)))
  let (edited, _) = step(editor, SetupChanged(Edit(Product("Orbit"))))
  for
    (project, workspace, report, expected) in [
      (one, main, first, "Moonbase"),
      (two, peer, second, "Orbit"),
    ] {
    let result = {
      ..sample_repository_report(),
      applied: true,
      open: Some({ project: project.id, workspace: workspace.id, }),
    }
    let (applied, _) = edited.open_repository(result)
    let (pending, _) = applied.read_setup(
      WorkspaceRoute(project.id, workspace.id),
    )
    let (refreshed, _) = step(
      pending,
      SetupChanged(Loaded(pending.setup.epoch, Status, Ok(report))),
    )
    let (reopened, _) = step(refreshed, HomeSubTabMoved(Setup))
    let (ready, _) = step(
      reopened,
      SetupChanged(Loaded(reopened.setup.epoch, Status, Ok(report))),
    )
    let (restored, _) = step(ready, SetupChanged(Go(Catalog)))
    assert_eq(restored.setup.draft.product, expected)
    assert_false(restored.setup.draft.phase is Confirm)
  }
}

///|
test "Delivery discovery keeps Home review state and never focuses Home controls" {
  let model = {
    ..home_view().model,
    strip: Delivery,
    home_view: MyReviews,
    review_draft_note: "Unsent",
  }
  let (reading, open) = step(model, DiscoverActivity(id(2)))
  let (tracked, close) = step(reading, ReturnToTracked)
  let (home, _) = step(tracked, ActionChosen(SelectStripItem(Home)))
  @expect.expect_all(s => {
    s.expect(reading.discovery).to_equal(Some(id(2)))
    s.expect(tracked.discovery).to_equal(None)
    s.expect(open.contains(Focus(HomeSubTab(Today)))).to_be_false()
    s.expect(close.contains(Focus(HomeSubTab(Today)))).to_be_false()
    s.expect(home.home_view).to_equal(MyReviews)
    s.expect(home.review_draft_note).to_equal("Unsent")
  })
}

///|
test "a Home command leaves the config editor with its draft intact" {
  let model = {
    ..home_view().model,
    main_surface: ConfigEditorSurface(User),
    config_editor_drafts: [(User, "draft")],
  }
  let (setup, fx) = step(model, ActionChosen(SetHomeView(Setup)))
  @expect.expect_all(s => {
    s.expect(setup.main_surface).to_equal(PerspectiveSurface)
    s.expect(setup.config_editor_drafts).to_equal(model.config_editor_drafts)
    s.expect(fx.contains(Focus(HomeSubTab(Setup)))).to_be_true()
  })
}

///|
test "a parked selection refreshes to the permitted sources for that checkout" {
  let start = home_view().model
  let p = project(1, "/code/research")
  let ws = sample_workspace(1, "main", p.path)
  let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
  let visibleProduct : @app.SetupProduct = {
    name: "Research",
    source: Some({ target, bundle: "kb", document: "/product.md", }),
  }
  let old : @app.SetupProduct = {
    name: "Private title",
    source: Some({
      target: { ..target, project: id(2), },
      bundle: "kb",
      document: "/private.md",
    }),
  }
  let token = {
    ..old.source.unwrap(),
    bundle: "",
    document: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  }
  let masked : @app.SetupProduct = {
    name: "Unavailable source",
    source: Some(token),
  }
  let denied = {
    ..start.setup.report.unwrap(),
    project: Some(p),
    workspace: Some(ws),
    data: {
      ..@app.SetupData::empty(),
      products: [{ project: Some(p.id), product: masked, component: None, }],
    },
    associations: {
      writable: true,
      unavailable: [token],
      nodes: [
        {
          item: visibleProduct,
          kind: Product,
          targets: [],
          problems: [],
          revision: "1",
        },
      ],
    },
  }
  let draft = {
    ..start.setup.draft,
    association: {
      ..AssociationDraft::initial(),
      links: [old, visibleProduct],
    },
  }
  let place = setup_report_place(denied)
  let parked = { ..start.setup, place, screen: Some(Catalog), draft, }
    .remember_step()
    .change_place(ProjectRoute(id(2)))
  let (pending, _) = { ..start, setup: parked, }.read_setup(
    place,
    page=Some(Catalog),
  )
  let (loaded, _) = step(
    pending,
    SetupChanged(Loaded(pending.setup.epoch, Status, Ok(denied))),
  )
  assert_eq(loaded.setup.draft.association.links, [visibleProduct, masked])
  assert_eq(loaded.setup.edits[0].1.association.links, [visibleProduct, masked])
}

///|
test "Back cannot discard the result of an in-flight Studio write" {
  let start = home_view().model
  let p = project(1, "/code/research")
  let ws = sample_workspace(1, "main", p.path)
  let target : @app.WorkspaceRef = { project: p.id, workspace: ws.id, }
  let product : @app.SetupProduct = {
    name: "Research",
    source: Some({ target, bundle: "kb", document: "/product.md", }),
  }
  let report = {
    ..start.setup.report.unwrap(),
    project: Some(p),
    workspace: Some(ws),
    catalog: [product],
  }
  let d = {
    ..start.setup.draft,
    product: product.name,
    bundle: "kb",
    document: "/product.md",
    association: { ..AssociationDraft::initial(), kind: Product, },
  }
  let review : @app.ReviewedCreation = {
    catalog: report.associations,
    target,
    draft: d.creation().draft,
    index_text: None,
    component: None,
    document: None,
    preview: Available(
      markdown="...",
      target_bundle="kb",
      target_path="/product.md",
      findings=[],
      additional_files=[],
    ),
  }
  let draft = {
    ..d,
    association: { ..d.association, page: ReviewFiles(review), },
  }
  let setup = {
    ..start.setup,
    screen: Some(Catalog),
    draft,
    report: Some(report),
    place: setup_report_place(report),
  }
  let (writing, _) = step(
    { ..start, home_view: Setup, setup, },
    SetupChanged(Association(WriteFiles)),
  )
  assert_true(writing.setup.pending)
  let (held, _) = step(writing, SetupChanged(Close))
  assert_eq(held.setup.screen, Some(Catalog))
  let (away, _) = step(held, HomeSubTabMoved(Today))
  let (saved, _) = step(
    away,
    SetupChanged(Loaded(away.setup.epoch, CreateFiles(review), Ok(report))),
  )
  let (back, _) = step(saved, HomeSubTabMoved(Setup))
  assert_eq(back.setup.draft.association.links, [product])
  assert_eq(back.setup.draft.association.written, ["kb/product.md"])
  assert_true(back.setup.draft.association.page is ChooseLinks)
}
