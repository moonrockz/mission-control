///|
async fn read_setup(path : String) -> @app.SetupData raise Refusal {
  read_stored_setup(path).data
}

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
      write_private(
        app.folder.file("setup.json"),
        ToJson::to_json({ ..initial.data, products: [link], }).stringify(),
      )
      @expect.expect(app.rejects_association(request, Product(link))).to_be_true()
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
      let before = app.guided_setup(request).review_links([product]).unwrap()
      let title = Array::make(81, "x").join("")
      write_workspace_file(
        root,
        "kb/product.md",
        "---\ntype: Product\ntitle: \{title}\n---\n",
      )
      let saved = app.guided_setup({ ..request, action: Persona("architect"), })
      let renamed = { ..product, name: title, }
      @expect.expect(app.rejects_association(request, ConfirmLinks(before))).to_be_true()
      let refreshed = saved.review_links([product]).unwrap()
      @expect.expect(refreshed.selected).to_equal([renamed])
      let confirmed = app.public_setup({
        ..request,
        action: ConfirmLinks(refreshed),
      })
      @expect.expect(confirmed.links()).to_equal([{ ..link, product: renamed, }])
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
      let id = read_stored_setup(path).account_id.unwrap()
      assert_false(ToJson::to_json(saved).stringify().contains(id.to_string()))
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
      assert_eq(read_stored_setup(path).account_id, Some(id))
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
async test "concurrent first saves keep both edits and one private account across restart" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let request : @app.SetupRequest = {
      project: None,
      workspace: None,
      action: Status,
    }
    ignore(case.app.guided_setup(request))
    assert_false(@fs.exists(path))
    @async.with_task_group(group => {
      let preference = group.spawn(() => {
        case.app.guided_setup({ ..request, action: Persona("architect"), })
      })
      let skip = group.spawn(() => {
        case.app.guided_setup({
          ..request,
          action: Skip({ project: None, step: "teams", }),
        })
      })
      ignore(preference.wait())
      ignore(skip.wait())
    })
    let saved = read_stored_setup(path)
    assert_true(saved.account_id is Some(_))
    assert_eq(saved.data.persona, Some("architect"))
    assert_eq(saved.data.skipped, [{ project: None, step: "teams", }])
    let bytes = @fs.read_file(path).text()
    @async.with_task_group(group => {
      let reopened = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder_state),
        machine=FakeMachine::FakeMachine() as &Machine,
        now=case.app.now,
        random=_ => None,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
      )
      assert_eq(reopened.guided_setup(request).data, saved.data)
      assert_eq(@fs.read_file(path).text(), bytes)
      ignore(reopened.guided_setup({ ..request, action: Persona("engineer"), }))
      let updated = read_stored_setup(path)
      assert_eq(updated.account_id, saved.account_id)
      assert_eq(updated.data.persona, Some("engineer"))
      assert_eq(updated.data.skipped, saved.data.skipped)
    })
  })
}

///|
async test "failure before first replacement preserves the exact legacy file" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder_state),
        machine=FakeMachine::FakeMachine() as &Machine,
        now=case.app.now,
        random=_ => None,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
      )
      for version in [1, 2] {
        let original = ToJson::to_json({ ..@app.SetupData::empty(), version, }).stringify()
        write_private(path, original)
        let failure = try {
          ignore(
            app.guided_setup({
              project: None,
              workspace: None,
              action: Persona("architect"),
            }),
          )
          None
        } catch {
          Refusal(message) => Some(message)
        }
        assert_eq(
          failure,
          Some("Cannot generate an Account ID. No setup changes were saved."),
        )
        assert_eq(@fs.read_file(path).text(), original)
        assert_eq(read_stored_setup(path).account_id, None)
      }
    })
  })
}

///|
async test "Account upgrades v2 links on edit only and refuses damaged or future files" {
  with_workspace_app(
    "setup-personal-account",
    async fn(root) { write_workspace_file(root, "README.md", "Personal") },
    async fn(app, ws, _) {
      let path = app.folder.file("setup.json")
      let person : @app.Party = {
        kind: Individual,
        name: "Sam",
        identifier: None,
      }
      let identity : @app.GitHubIdentity = {
        id: "9007199254740993",
        login: "sam",
      }
      let legacy = @core.link_personal_identity(
        @app.SetupData::empty(),
        LinkNew({ person, identity, }),
        identity,
      )
      let original = ToJson::to_json(legacy).stringify()
      write_private(path, original)
      let request : @app.SetupRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Status,
      }
      assert_eq(app.guided_setup(request).data, legacy)
      assert_eq(@fs.read_file(path).text(), original)
      ignore(app.guided_setup({ ..request, action: Persona("architect"), }))
      let stored = read_stored_setup(path)
      assert_true(stored.account_id is Some(_))
      assert_eq(stored.data.account, legacy.account)
      assert_eq(stored.data.records, legacy.records)
      assert_eq(stored.data.persona, Some("architect"))
      for
        broken in [
          "{\"version\":4}",
          "{\"version\":3,\"account_id\":\"bad\",\"setup\":" + original + "}",
        ] {
        write_private(path, broken)
        let result = Some(
          app.guided_setup({ ..request, action: Persona("engineer"), }),
        ) catch {
          Refusal(_) => None
        }
        assert_true(result is None)
        assert_eq(@fs.read_file(path).text(), broken)
      }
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
        (Some(app.guided_setup({ ..request, action: CreateFiles(moved), })) catch {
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
        (Some(app.guided_setup({ ..request, action: CreateFiles(stale), })) catch {
          _ => None
        })
        is None,
      )
      let different = { ..review, draft: { ..draft, title: "Changed", }, }
      assert_true(
        (Some(app.guided_setup({ ..request, action: CreateFiles(different), })) catch {
          _ => None
        })
        is None,
      )
      assert_false(
        @fs.exists(
          @core.FolderPath(root, machine_platform()).child("kb").to_string(),
        ),
      )
      let created = app.guided_setup({ ..request, action: CreateFiles(review), })
      @expect.expect(created.links().is_empty()).to_be_true()
      let saved = app.guided_setup({
        ..request,
        action: ConfirmLinks(
          created.review_links([created.catalog[0]]).unwrap(),
        ),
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
      assert_eq(reopened.choices().length(), 2)
      assert_eq(reopened.catalog[0], saved.links()[0].product)
    },
  )
}
