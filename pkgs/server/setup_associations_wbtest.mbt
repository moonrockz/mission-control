///|
async fn App::rejects_association(
  self : App,
  request : @app.SetupRequest,
  action : @app.SetupAction,
) -> Bool noraise {
  ignore(self.public_setup({ ..request, action, })) catch {
    Refusal(_) => return true
  }
  false
}

///|
async test "Project associations preserve owned legacy Products, labels and unrelated records across versions" {
  with_workspace_app("legacy-links", setup_assist_workspace, (app, ws, _) => {
    let path = app.folder.file("setup.json")
    let request : @app.SetupRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Status,
    }
    let product : @app.SetupProduct = { name: "Moonbase", source: None, }
    let link : @app.ProductLink = {
      project: request.project,
      product,
      component: Some("Old label"),
    }
    let owner : @app.PartyLink = {
      party: { kind: Team, name: "Research", identifier: None, },
      relation: Some(Owns(product)),
    }
    let other : @app.ProductLink = {
      ..link,
      project: Some(@app.ProjectId("urn:mc:proj:elsewhere")),
      product: { name: "Other", source: None, },
    }
    let id = app.new_account_id()
    for version in [1, 2, 3] {
      let legacy = {
        ..@app.SetupData::empty(),
        version: if version == 1 {
          1
        } else {
          2
        },
        products: [link, other],
        records: [owner],
        persona: Some("architect"),
      }
      let bytes = if version == 3 {
        ToJson::to_json(SetupFile::{
          version,
          setup: legacy,
          account_id: id.to_string(),
          github_history: [],
          github_store: None,
        }).stringify()
      } else {
        ToJson::to_json(legacy).stringify()
      }
      write_private(path, bytes)
      let report = app.public_setup(request)
      @expect.expect(report.project_complete()).to_be_true()
      @expect.expect(@fs.read_file(path).text()).to_equal(bytes)
      let review = report.review_links([]).unwrap()
      ignore(app.public_setup({ ..request, action: ConfirmLinks(review), }))
      let reopened = app.public_setup(request)
      let stored = read_stored_setup(path)
      @expect.expect_all(s => {
        s.expect(reopened.project_complete()).to_be_false()
        s.expect(reopened.links().is_empty()).to_be_true()
        s.expect(stored.data.records).to_equal([owner])
        s
        .expect(stored.data.products)
        .to_equal([{ ..link, project: None, }, other])
        s.expect(stored.data.persona).to_equal(legacy.persona)
        if version == 3 {
          s.expect(stored.account_id).to_equal(Some(id))
        }
      })
      @expect.expect(app.rejects_association(request, ConfirmLinks(review))).to_be_true()
    }
    let unknown = "{\"version\":2,\"products\":[],\"records\":[],\"skipped\":[],\"associations\":[]}"
    write_private(path, unknown)
    @expect.expect(app.rejects_association(request, Persona("engineer"))).to_be_true()
    @expect.expect(@fs.read_file(path).text()).to_equal(unknown)
  })
}

///|
async test "Project associations enforce separate permissions, protect denied details and reject changes of owner" {
  with_workspace_app(
    "setup-rights",
    root => {
      setup_assist_workspace(root)
      write_workspace_file(
        root, "kb/other.md", "---\ntype: Product\ntitle: Other\n---\n",
      )
      write_workspace_file(
        root, "kb/private.md", "---\ntype: Component\ntitle: Secret\nproduct: /other.md\n---\n",
      )
    },
    (app, ws, root) => {
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Status,
      }
      let report = app.public_setup(request)
      let plugin = report.catalog
        .iter()
        .find_first(p => p.name == "Secret")
        .unwrap()
      let stale = report.review_links([plugin]).unwrap()
      write_workspace_file(
        root, "kb/private.md", "---\ntype: Component\ntitle: Secret\nproduct: /products/moonbase/product.md\n---\n",
      )
      @expect.expect(app.rejects_association(request, ConfirmLinks(stale))).to_be_true()
      let path = app.folder.file("setup.json")
      @expect.expect(@fs.exists(path)).to_be_false()
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
        ws.workspace.to_string(),
        "config-db",
      ])
      let fresh = app.public_setup(request)
      let review = fresh.review_links([plugin]).unwrap()
      @expect.expect(app.rejects_association(request, ConfirmLinks(review))).to_be_true()
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
        ws.workspace.to_string(),
      ])
      let draft = @app.setup_product_draft("No", None, "kb", "/no.md", None)
      @expect.expect(
        app.rejects_association(
          request,
          PreviewCreation({ draft, component: None, }),
        ),
      ).to_be_true()
      let saved = app.public_setup({ ..request, action: ConfirmLinks(review), })
      @expect.expect(saved.project_complete()).to_be_true()
      let detach = saved.review_links([]).unwrap()
      let original = @fs.read_file(path).text()
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        ws.workspace.to_string(),
      ])
      let blocked = app.public_setup(request)
      let text = ToJson::to_json(blocked).stringify()
      @expect.expect_all(s => {
        s.expect(text.contains("Secret")).to_be_false()
        s.expect(text.contains("/private.md")).to_be_false()
        s.expect(blocked.links().length()).to_equal(1)
        s.expect(blocked.project_complete()).to_be_false()
        s
        .expect(
          blocked.resolve_products(blocked.links().map(l => l.product)).paths[0]
          .label()
          .contains("unavailable"),
        )
        .to_be_true()
      })
      @expect.expect(app.rejects_association(request, ConfirmLinks(detach))).to_be_true()
      @expect.expect(@fs.read_file(path).text()).to_equal(original)
    },
  )
}

///|
async test "Project associations create only reviewed files and can retry linking after Config DB failure" {
  with_workspace_app("setup-create", setup_assist_workspace, (app, ws, root) => {
    let request : @app.SetupRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Status,
    }
    let original = app.public_setup(request)
    let product = original.catalog[0]
    let source = product.source.unwrap()
    let suite = {
      ..@app.setup_product_draft("Tools", None, "kb", "/tools.md", None),
      kind: Suite,
      member_products: [
        {
          title: product.name,
          bundle_label: source.bundle,
          document_path: source.document,
        },
      ],
    }
    let preview = app.public_setup({
      ..request,
      action: PreviewCreation({ draft: suite, component: None, }),
    })
    let created = app.public_setup({
      ..request,
      action: CreateFiles(preview.creation.unwrap()),
    })
    @expect.expect(created.links().is_empty()).to_be_true()
    let member_path = @core.FolderPath(root, machine_platform()).join_tree(
      @app.TreePath("kb/products/moonbase/product.md"),
    )
    @expect.expect(@fs.read_file(member_path.to_string()).text()).to_equal(
      setup_assist_charter,
    )
    let owner = created.catalog
    .iter()
    .find_first(p => p.name == "Tools")
    .unwrap().source.unwrap()
    let draft = {
      ..@app.setup_product_draft("Editor", None, "kb", "/editor.md", None),
      kind: Component,
      parent_product: Some({
        title: "Tools",
        bundle_label: owner.bundle,
        document_path: owner.document,
      }),
    }
    let inspected = app.public_setup({
      ..request,
      action: PreviewCreation({ draft, component: None, }),
    })
    let files = app.public_setup({
      ..request,
      action: CreateFiles(inspected.creation.unwrap()),
    })
    @expect.expect(files.links().is_empty()).to_be_true()
    let plugin = files.catalog
      .iter()
      .find_first(p => p.name == "Editor")
      .unwrap()
    let review = files.review_links([plugin]).unwrap()
    let broken = { ..app, replace_setup: (_, _) => raise Refusal("No space"), }
    @expect.expect(broken.rejects_association(request, ConfirmLinks(review))).to_be_true()
    let reopened = app.public_setup(request)
    @expect.expect(reopened.links().is_empty()).to_be_true()
    @expect.expect(reopened.catalog.contains(plugin)).to_be_true()
    let saved = app.public_setup({
      ..request,
      action: ConfirmLinks(reopened.review_links([plugin]).unwrap()),
    })
    @expect.expect(saved.resolve_products([plugin]).products).to_equal([product])
  })
}

///|
async test "Project associations use the recorded workspace even when the current catalog has an identical document" {
  with_workspace_app("setup-source", setup_assist_workspace, (app, ws, _) => {
    with_folder("other-checkout-", root => {
      setup_assist_workspace(root)
      let added = app.add_project({ path: root, title: None, caption: None, })
      guard app.list_workspaces(added.project.id) is Populated(set) else {
        fail("No other workspace")
      }
      let other : @app.WorkspaceRef = {
        project: added.project.id,
        workspace: set.default_id(),
      }
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Status,
      }
      let original = app.public_setup(request)
      let item = original.catalog[0]
      let source = { ..item.source.unwrap(), target: other, }
      let external = { ..item, source: Some(source), }
      let link : @app.ProductLink = {
        project: Some(ws.project),
        product: external,
        component: Some("Private label"),
      }
      let team : @app.PartyLink = {
        party: { kind: Team, name: "Research", identifier: None, },
        relation: Some(Owns(external)),
      }
      let path = app.folder.file("setup.json")
      let data = {
        ..@app.SetupData::empty(),
        products: [link],
        records: [team],
      }
      write_private(path, ToJson::to_json(data).stringify())
      let first = app.public_setup(request)
      @expect.expect(first.project_complete()).to_be_true()
      @expect.expect(first.linked_projects(item).is_empty()).to_be_true()
      @expect.expect(first.linked_projects(external).length()).to_equal(1)
      let before = first.review_links([item]).unwrap()
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        other.workspace.to_string(),
      ])
      let restricted = app.public_setup(request)
      let text = ToJson::to_json(restricted).stringify()
      @expect.expect_all(s => {
        s.expect(restricted.project_complete()).to_be_false()
        s.expect(restricted.catalog).to_equal([item])
        s.expect(text.contains("Private label")).to_be_false()
        s.expect(text.contains(other.workspace.to_string())).to_be_false()
        s.expect(text.contains(other.project.to_string())).to_be_false()
      })
      @expect.expect(app.rejects_association(request, ConfirmLinks(before))).to_be_true()
      let masked = restricted.links()[0].product
      let colleague : @app.Party = {
        name: "Casey",
        kind: Individual,
        identifier: None,
      }
      let directory = restricted.data.review_directory(colleague, [])
      let edited = app.public_setup({ ..request, action: Directory(directory), })
      @expect.expect(edited.data.has_party(colleague)).to_be_true()
      @expect.expect(read_setup(path).records[0]).to_equal(team)
      for proposal in [masked, external] {
        @expect.expect(
          app.rejects_association(
            request,
            Record({ party: colleague, relation: Some(Owns(proposal)), }),
          ),
        ).to_be_true()
      }
      let refreshed = restricted.refresh_selection([external, item])
      @expect.expect(refreshed).to_equal([item, masked])
      // The original report represents the same checkout after access returns.
      @expect.expect(first.refresh_selection(refreshed)).to_equal([
        item, external,
      ])
      @expect.expect(first.refresh_selection([item])).to_equal([item])
      let review = restricted.review_links(refreshed).unwrap()
      let saved = app.public_setup({ ..request, action: ConfirmLinks(review), })
      @expect.expect(saved.project_complete()).to_be_true()
      @expect.expect(read_setup(path).products[0]).to_equal(link)
      let remove = saved.review_links([item]).unwrap()
      ignore(app.public_setup({ ..request, action: ConfirmLinks(remove), }))
      @expect.expect(read_setup(path).records).to_equal([
        team,
        { party: colleague, relation: None, },
      ])
      @expect.expect(read_setup(path).products[0]).to_equal({
        ..link,
        project: None,
      })
    })
  })
}
