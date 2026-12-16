///|
fn setup_review(target : @app.RepositoryTarget) -> @app.RepositorySetupRequest {
  {
    target,
    options: { product: true, knowledge: true, workflow: true, },
    confirm: None,
  }
}

///|
async fn App::confirm_repository(
  self : App,
  target : @app.RepositoryTarget,
) -> @app.RepositorySetupReport raise Refusal {
  let request = setup_review(target)
  let review = self.repository_setup(request)
  self.repository_setup({ ..request, confirm: Some(review.digest), })
}

///|
async test "repository setup keeps dirty work, refuses stale plans and resumes missing additions" {
  with_workspace_app(
    "existing",
    async fn(root) {
      init_repository(root)
      write_workspace_file(root, "README.md", "base")
      run_git(root, ["add", "README.md"])
      run_git(root, ["commit", "-qm", "initial"])
      write_workspace_file(root, "README.md", "staged")
      run_git(root, ["add", "README.md"])
      write_workspace_file(root, "README.md", "unstaged")
      write_workspace_file(root, ".env", "untracked")
      write_workspace_file(
        root, ".mission-control/dictionary/extended.ttl", "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n<urn:local:Guide> rdfs:subClassOf <urn:local:Article> .\n",
      )
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let before = app.projects.to_file_text()
      let preview = app.repository_setup(request)
      assert_false(preview.applied)
      assert_eq(preview.conflicts, [])
      assert_true(preview.add.contains("kb/product.md"))
      assert_false(
        preview.add.contains(".mission-control/dictionary/local.ttl"),
      )
      assert_eq(app.projects.to_file_text(), before)
      assert_false(@fs.exists(below(root, "kb")))
      write_workspace_file(
        root, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Existing\n---\n",
      )
      ignore(
        refusal_of(() => {
          ignore(
            app.repository_setup({ ..request, confirm: Some(preview.digest), }),
          )
        }),
      )
      assert_false(@fs.exists(below(root, "kb/product.md")))
      let result = app.confirm_repository(request.target)
      assert_eq(result.open, Some(ws))
      let again = app.repository_setup(request)
      assert_eq(again.add, [])
      assert_eq(again.conflicts, [])
      assert_eq(@fs.read_file(below(root, "README.md")).text(), "unstaged")
      assert_eq(@fs.read_file(below(root, ".env")).text(), "untracked")
      assert_true(
        @fs.read_file(below(root, ".mission-control/dictionary/extended.ttl"))
        .text()
        .contains("subClassOf"),
      )
      let (_, staged, _) = @process.collect_output(
        "git",
        ["show", ":README.md"],
        cwd=root,
      )
      let (_, committed, _) = @process.collect_output(
        "git",
        ["show", "HEAD:README.md"],
        cwd=root,
      )
      assert_eq(staged.text(), "staged")
      assert_eq(committed.text(), "base")
    },
  )
}

///|
async test "repository setup blocks parent redirects and preserves the destination" {
  with_workspace_app("no-redirect", fn(_) { () }, async fn(app, ws, root) {
    let target = below(root, "outside")
    @fs.mkdir(target)
    guard file_link(target, below(root, "kb")) else { return }
    let request = setup_review(Registered(ws.project, Some(ws.workspace)))
    let preview = app.repository_setup(request)
    assert_false(preview.conflicts.is_empty())
    ignore(
      refusal_of(() => {
        ignore(
          app.repository_setup({ ..request, confirm: Some(preview.digest), }),
        )
      }),
    )
    assert_eq(names_in(target), [])
  })
}

///|
async test "repository setup creates isolated demos, resets one and retains all user files on exit" {
  with_workspace_app(
    "origin",
    async fn(dir) { write_workspace_file(dir, ".env", "private") },
    async fn(app, ws, root) {
      ignore(
        refusal_of(() => ignore(app.confirm_repository(ResetDemo(ws.project)))),
      )
      ignore(
        refusal_of(() => ignore(app.confirm_repository(ExitDemo(ws.project)))),
      )
      let copied = app.confirm_repository(
        DemoCopy(ws.project, Some(ws.workspace)),
      )
      guard copied.open is Some(first) else { fail("missing demo") }
      assert_true(app.is_demo(first.project))
      assert_false(@fs.exists(below(copied.path, ".env")))
      assert_eq(@fs.read_file(below(root, ".env")).text(), "private")
      write_workspace_file(copied.path, "my-changes.md", "keep me")
      let other = app.confirm_repository(Demo("other-demo"))
      guard other.open is Some(second) else { fail("missing second demo") }
      let reset = app.confirm_repository(ResetDemo(first.project))
      guard reset.open is Some(fresh) else { fail("missing fresh demo") }
      assert_not_eq(fresh.project, first.project)
      assert_false(@fs.exists(below(reset.path, "my-changes.md")))
      assert_eq(
        @fs.read_file(below(copied.path, "my-changes.md")).text(),
        "keep me",
      )
      assert_true(app.is_demo(second.project))
      let exit = app.confirm_repository(ExitDemo(fresh.project))
      assert_eq(exit.open, None)
      assert_false(app.is_demo(fresh.project))
      assert_true(app.is_demo(second.project))
      assert_true(@fs.exists(below(reset.path, "README.md")))
      assert_true(app.projects.entries().iter().any(p => p.id == ws.project))
    },
    fixture_timeout_ms=60000,
  )
}

///|
async test "setup recognizes a declared Product subclass and preserves the original document and owner" {
  let custom = "---\ntype: Local Product\ntitle: Accounts\nowner: Business team\ndescription: A product\n---\n# Accounts\n"
  with_workspace_app(
    "custom-product",
    async fn(root) {
      write_workspace_file(
        root, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\nx-mission-control:\n  use: [product]\n---\n# Catalog\n",
      )
      write_workspace_file(root, "kb/accounts.md", custom)
      write_workspace_file(
        root,
        ".mission-control/dictionary/app.ttl",
        (
          #|@prefix mc: <urn:mc:vocab#> .
          #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
          #|<https://acme.example/terms#LocalProduct> rdfs:label "Local Product" ; rdfs:subClassOf mc:Product .
          #|
        ),
      )
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let preview = app.repository_setup(request)
      assert_true(preview.detected.product)
      assert_true(preview.keep.iter().any(row => row.contains("Business team")))
      assert_false(preview.add.contains("kb/product.md"))
      ignore(app.confirm_repository(request.target))
      assert_eq(suites_and_products(app.list_products(ws)), ([], ["Accounts"]))
      assert_eq(@fs.read_file(below(root, "kb/accounts.md")).text(), custom)
      assert_false(@fs.exists(below(root, "kb/product.md")))
    },
  )
}

///|
async test "a changed workspace policy blocks setup before writes" {
  with_workspace_app("access", fn(_) { () }, async fn(app, ws, root) {
    let request = setup_review(Registered(ws.project, Some(ws.workspace)))
    let preview = app.repository_setup(request)
    app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
      ws.workspace.to_string(),
    ])
    ignore(
      refusal_of(() => {
        ignore(
          app.repository_setup({ ..request, confirm: Some(preview.digest), }),
        )
      }),
    )
    app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
      ws.workspace.to_string(),
    ])
    ignore(refusal_of(() => ignore(app.repository_setup(request))))
    assert_false(@fs.exists(below(root, "kb")))
  })
}

///|
async test "a partial setup resumes after an interrupted write to an empty dictionary" {
  if test_platform() is Windows {
    println(
      "skip: POSIX directory write bits require the unprivileged Linux or macOS interruption test",
    )
    return
  }
  with_workspace_app(
    "resume",
    async fn(root) {
      @fs.mkdir(below(root, ".mission-control"))
      @fs.mkdir(below(root, ".mission-control/dictionary"))
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let dir = below(root, ".mission-control/dictionary")
      @fs.chmod(dir, 0o555)
      let err = try {
        ignore(app.confirm_repository(request.target))
        None
      } catch {
        Refusal(reason) => Some(reason)
      }
      @fs.chmod(dir, 0o755)
      // A privileged test user may still have write access.
      if err is Some(reason) {
        assert_true(reason.contains("completed additions remain"))
        assert_true(@fs.exists(below(root, "kb/product.md")))
        write_workspace_file(root, "kb/product.md", "Keep this edit")
        let remaining = app.repository_setup(request)
        assert_true(
          remaining.add.contains(".mission-control/dictionary/local.ttl"),
        )
        assert_false(remaining.add.contains("kb/product.md"))
        assert_false(remaining.conflicts.is_empty())
        let retry = {
          ..request,
          options: { ..request.options, product: false, },
        }
        let retry_plan = app.repository_setup(retry)
        ignore(
          app.repository_setup({ ..retry, confirm: Some(retry_plan.digest), }),
        )
        assert_eq(
          @fs.read_file(below(root, "kb/product.md")).text(),
          "Keep this edit",
        )
      }
      assert_true(
        @fs.exists(below(root, ".mission-control/dictionary/local.ttl")),
      )
      assert_eq(
        app.repository_setup({
          ..request,
          options: { ..request.options, product: false, },
        }).add,
        [],
      )
    },
  )
}

///|
async test "re-registering another repository at the demo path does not transfer ownership" {
  with_workspace_app(
    "replacement",
    fn(_) { () },
    async fn(app, _, _) {
      let demo = app.confirm_repository(Demo("replaced"))
      guard demo.open is Some(first) else { fail("missing demo") }
      ignore(app.confirm_repository(ExitDemo(first.project)))
      @fs.rename(demo.path, demo.path + "-saved")
      @fs.mkdir(demo.path)
      init_repository(demo.path)
      let replacement = app.add_project({
        path: demo.path,
        title: None,
        caption: None,
      })
      let before = app.projects.to_file_text()
      ignore(
        refusal_of(() => {
          ignore(app.confirm_repository(ResetDemo(replacement.project.id)))
        }),
      )
      ignore(
        refusal_of(() => {
          ignore(app.confirm_repository(ExitDemo(replacement.project.id)))
        }),
      )
      assert_eq(app.projects.to_file_text(), before)
      assert_true(@fs.exists(below(demo.path + "-saved", "README.md")))
    },
    fixture_timeout_ms=60000,
  )
}

///|
test "setup rejects Windows network shares before a filesystem probe" {
  for raw in ["\\\\host\\share\\project", "\\\\?\\UNC\\host\\share\\project"] {
    let path = @core.FolderPath(raw, Windows)
    let refused = try {
      require_local_setup_path(path)
      false
    } catch {
      Refusal(_) => true
    }
    assert_true(refused)
  }
}

///|
async test "replacing a plain registered folder invalidates a review" {
  with_workspace_app("plain", fn(_) { () }, async fn(app, ws, root) {
    let request = setup_review(Registered(ws.project, Some(ws.workspace)))
    let review = app.repository_setup(request)
    @fs.rename(root, root + "-saved")
    @fs.mkdir(root)
    ignore(
      refusal_of(() => {
        ignore(
          app.repository_setup({ ..request, confirm: Some(review.digest), }),
        )
      }),
    )
    assert_eq(names_in(root), [])
  })
}

///|
async test "a linked configuration layer blocks the catalog before any read" {
  with_workspace_app("config", fn(_) { () }, async fn(app, ws, root) {
    let request = setup_review(Registered(ws.project, Some(ws.workspace)))
    let redirected = root + "-other"
    @fs.write_file(redirected, "kb: {}")
    guard file_link(redirected, below(root, "mission-control.yaml")) else {
      return
    }
    let preview = app.repository_setup(request)
    assert_true(
      preview.conflicts.iter().any(p => p.contains("mission-control.yaml")),
    )
    ignore(
      refusal_of(() => {
        ignore(
          app.repository_setup({ ..request, confirm: Some(preview.digest), }),
        )
      }),
    )
    assert_eq(@fs.read_file(redirected).text(), "kb: {}")
    assert_false(@fs.exists(below(root, "kb")))
  })
}

///|
async test "setup preserves staged and unstaged deletions in an existing Git checkout" {
  with_workspace_app(
    "deleted",
    async fn(root) {
      init_repository(root)
      write_workspace_file(root, "kb/product.md", "Original")
      write_workspace_file(root, "kb/index.md", "Index")
      run_git(root, ["add", "kb"])
      run_git(root, ["commit", "-qm", "Initial"])
      run_git(root, ["rm", "-q", "kb/product.md"])
      @fs.remove(below(root, "kb/index.md"))
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let before = @fs.read_file(below(root, ".git/index")).binary()
      let preview = app.repository_setup(request)
      assert_true(
        preview.conflicts.iter().any(s => s.contains("kb/product.md")),
      )
      assert_true(preview.conflicts.iter().any(s => s.contains("kb/index.md")))
      ignore(
        refusal_of(() => {
          ignore(
            app.repository_setup({ ..request, confirm: Some(preview.digest), }),
          )
        }),
      )
      assert_eq(@fs.read_file(below(root, ".git/index")).binary(), before)
      assert_false(@fs.exists(below(root, "kb/product.md")))
      assert_false(@fs.exists(below(root, "kb/index.md")))
    },
  )
}

///|
async test "receipt collision during reset leaves the existing selection and registry intact" {
  with_workspace_app(
    "safe-reset",
    fn(_) { () },
    async fn(app, _, _) {
      let demo = app.confirm_repository(Demo("keep"))
      guard demo.open is Some(ws) else { fail("missing demo") }
      let before = app.projects.to_file_text()
      let setup = app.folder.file("setup.json")
      @fs.write_file(setup, "synthetic account data")
      let refusal = refusal_of(() => {
        ignore(
          app.guided_setup({
            action: Register(demo.path),
            project: None,
            workspace: None,
          }),
        )
      })
      assert_true(refusal.contains("demo"))
      assert_eq(@fs.read_file(setup).text(), "synthetic account data")
      let plan = app.repository_plan(setup_review(ResetDemo(ws.project)))
      let proof = app.receipt_path(plan.destination.root)
      @fs.write_file(proof, "keep")
      ignore(refusal_of(() => ignore(app.apply_repository(plan))))
      assert_eq(@fs.read_file(proof).text(), "keep")
      assert_eq(app.projects.to_file_text(), before)
      assert_eq(read_projects(app.folder).to_file_text(), before)
      assert_true(@fs.exists(below(plan.report.path, "README.md")))
    },
    fixture_timeout_ms=60000,
  )
}

///|
async test "a forgotten primary root requires workspace registration before setup writes" {
  with_workspace_app("forgotten", async fn(root) { init_repository(root) }, async fn(
    app,
    plain,
    root,
  ) {
    ignore(app.remove_project(plain.project))
    let added = app.add_project({ path: root, title: None, caption: None, })
    guard added.target is WorkspaceRoot(workspace) else {
      fail("Expected a primary checkout")
    }
    let ws : @app.WorkspaceRef = { project: added.project.id, workspace, }
    ignore(
      app.forget_workspace({
        workspace: ws,
        revision: app.entry_of(ws.project).membership_revision(),
      }),
    )
    let before = app.projects.to_file_text()
    let message = refusal_of(() => {
      ignore(app.repository_setup(setup_review(Existing(root))))
    })
    assert_true(message.contains("Add this workspace"))
    assert_eq(app.projects.to_file_text(), before)
    assert_false(@fs.exists(below(root, "kb")))
  })
}

///|
async test "unrelated documents and template directories need an explicit choice" {
  with_workspace_app(
    "occupied",
    async fn(root) {
      write_workspace_file(
        root, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Knowledge\n---\n",
      )
      write_workspace_file(
        root, "kb/product.md", "---\ntype: Article\ntitle: Research\n---\n",
      )
      @fs.mkdir(below(root, ".mission-control"))
      @fs.mkdir(below(root, ".mission-control/workflows"))
      @fs.mkdir(below(root, ".mission-control/workflows/local-review.yaml"))
    },
    async fn(app, ws, root) {
      let request = setup_review(Registered(ws.project, Some(ws.workspace)))
      let result = app.repository_setup(request)
      assert_true(result.conflicts.iter().any(p => p.contains("kb/product.md")))
      assert_true(
        result.conflicts.iter().any(p => p.contains("local-review.yaml")),
      )
      let skip = {
        ..request,
        options: { ..request.options, product: false, workflow: false, },
      }
      assert_eq(app.repository_setup(skip).conflicts, [])
      assert_true(
        @fs.read_file(below(root, "kb/product.md")).text().contains("Research"),
      )
    },
  )
}
