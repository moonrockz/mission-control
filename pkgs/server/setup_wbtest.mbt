///|
async test "setup can read a long catalog title after a rename and a persona save" {
  with_workspace_app(
    "setup-rename",
    async fn(root) {
      write_workspace_file(
        root, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Library\n---\n",
      )
      write_workspace_file(
        root, "kb/product.md", "---\ntype: Product\ntitle: Before\n---\n",
      )
    },
    async fn(app, ws, root) {
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Status,
      }
      let initial = app.guided_setup(request)
      guard initial.catalog is [product] else { fail("expected one product") }
      let link : @app.ProductLink = {
        product,
        component: Some("Reader"),
        project: request.project,
      }
      ignore(app.guided_setup({ ..request, action: Product(link), }))
      let team : @app.Party = {
        kind: Team,
        name: "Research",
        identifier: None,
      }
      ignore(
        app.guided_setup({
          ..request,
          action: Record({ party: team, relation: Some(Owns(product)), }),
        }),
      )
      let title = Array::make(81, "x").join("")
      write_workspace_file(
        root,
        "kb/product.md",
        "---\ntype: Product\ntitle: \{title}\n---\n",
      )
      let saved = app.guided_setup({ ..request, action: Persona("architect"), })
      let renamed = { ..product, name: title, }
      assert_eq(saved.data.products, [{ ..link, product: renamed, }])
      let stored = read_setup(app.folder.file("setup.json")) catch {
        Refusal(reason) => fail(reason)
      }
      assert_eq(stored, saved.data)
      assert_eq(
        stored.records[0].relation,
        Some(@app.PartyRelation::Owns(renamed)),
      )
      assert_eq(app.guided_setup(request).data.persona, Some("architect"))
    },
  )
}

///|
async test "setup reads version one unchanged and upgrades only on edit" {
  with_workspace_app(
    "setup-upgrade",
    async fn(root) { write_workspace_file(root, "README.md", "Legacy") },
    async fn(app, ws, _) {
      let path = app.folder.file("setup.json")
      let legacy =
        #|{"version":1,"persona":"architect","products":[{"product":{"name":"Legacy"},"component":"Reader"}],"skipped":[{"step":"people"}],"records":[{"party":{"kind":"Team","name":"Research"},"relation":{"Owns":{"name":"Legacy"}}}]}
      write_private(path, legacy)
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Status,
      }
      let report = app.guided_setup(request)
      assert_false(report.first_use)
      assert_eq(@fs.read_file(path).text(), legacy)
      let saved = app.guided_setup({
        ..request,
        action: Skip({ project: None, step: "later", }),
      })
      assert_eq(saved.data.version, 2)
      let reopened = read_setup(path)
      assert_eq(reopened.persona, Some("architect"))
      assert_eq(reopened.products, report.data.products)
      assert_eq(reopened.records, report.data.records)
      assert_eq(reopened.skipped[0], report.data.skipped[0])
      assert_eq(reopened.products[0].component, Some("Reader"))
      assert_eq(reopened.records[0].summary(), "Research owns Legacy")
      assert_false(app.guided_setup(request).first_use)
      let person : @app.Party = {
        kind: Individual,
        name: "Sam",
        identifier: None,
      }
      let lead : @app.PartyLink = {
        party: person,
        relation: Some(
          Holds({
            role: DirectorOfEngineering,
            group: reopened.records[0].party,
          }),
        ),
      }
      ignore(
        app.guided_setup({
          ..request,
          action: Directory(reopened.review_directory(person, [lead])),
        }),
      )
      for key in ["team-lead", "product-director"] {
        ignore(app.guided_setup({ ..request, action: Persona(key), }))
        let restored = read_setup(path)
        assert_eq(restored.persona, Some(key))
        assert_true(restored.records.contains(lead))
      }
      // Remove the new values before going back to a previous client.
      ignore(
        app.guided_setup({
          ..request,
          action: Directory(read_setup(path).review_directory(person, [lead])),
        }),
      )
      ignore(app.guided_setup({ ..request, action: Persona("architect"), }))
      let rolled_back = read_setup(path)
      assert_eq(rolled_back.persona, reopened.persona)
      assert_eq(rolled_back.records.length(), 2)
      assert_true(rolled_back.records.contains(reopened.records[0]))
      assert_true(
        rolled_back.records.contains({ party: person, relation: None, }),
      )
    },
  )
}

///|
async test "Studio files and link match review and a changed review cannot write" {
  with_workspace_app(
    "setup-product",
    async fn(root) { write_workspace_file(root, "README.md", "Sample") },
    async fn(app, ws, root) {
      let draft = @app.setup_product_draft(
        "Research",
        None,
        "kb",
        "/product.md",
        None,
      )
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: PreviewCreation({ draft, component: Some("Reader"), }),
      }
      let report = app.guided_setup(request)
      guard report.creation is Some(review) &&
        review.preview is Available(markdown~, ..) else {
        fail("expected Studio preview")
      }
      let moved = {
        ..review,
        target: {
          ..ws,
          workspace: @app.WorkspaceId("urn:mc:ws:other-00000001"),
        },
      }
      assert_true(
        (Some(app.guided_setup({ ..request, action: CreateReviewed(moved), })) catch {
          _ => None
        })
        is None,
      )
      let child = review.document.unwrap()
      let stale = {
        ..review,
        document: Some({ ..child, markdown: "different", }),
      }
      assert_true(
        (Some(app.guided_setup({ ..request, action: CreateReviewed(stale), })) catch {
          _ => None
        })
        is None,
      )
      let different = { ..review, draft: { ..draft, title: "Changed", }, }
      assert_true(
        (Some(
          app.guided_setup({ ..request, action: CreateReviewed(different), }),
        ) catch {
          _ => None
        })
        is None,
      )
      assert_false(
        @fs.exists(
          @core.FolderPath(root, machine_platform()).child("kb").to_string(),
        ),
      )
      let saved = app.guided_setup({
        ..request,
        action: CreateReviewed(review),
      })
      assert_eq(saved.links().length(), 1)
      assert_eq(
        @fs.read_file(
          @core.FolderPath(root, machine_platform())
          .child("kb")
          .child("product.md")
          .to_string(),
        ).text(),
        markdown,
      )
      assert_eq(
        @fs.read_file(
          @core.FolderPath(root, machine_platform())
          .child("kb")
          .child("index.md")
          .to_string(),
        ).text(),
        review.index_text.unwrap(),
      )
      let reopened = app.guided_setup({ ..request, action: Status, })
      assert_eq(reopened.overviews[0].components, ["Reader"])
      assert_eq(
        @fs.read_file(
          @core.FolderPath(root, machine_platform())
          .child("kb")
          .child("components")
          .child("reader.md")
          .to_string(),
        ).text(),
        child.markdown,
      )
      assert_eq(reopened.choices().length(), 1)
      assert_eq(reopened.catalog[0], saved.links()[0].product)
    },
  )
}
