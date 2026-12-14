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
