///|
async fn association_status(ws : WorkspaceFixture) -> @app.SetupReport {
  let (server, target) = ensure_registered(ws)
  server.call(@app.guided_setup, {
    project: Some(target.project),
    workspace: Some(target.workspace),
    action: Status,
  })
}

///|
async fn save_associations(
  ws : WorkspaceFixture,
  paths : ArrayView[String],
) -> Unit {
  let report = association_status(ws)
  let selected = report.catalog.filter(i => {
    i.source is Some(s) && paths.contains(s.document)
  })
  @expect.expect(selected.length()).to_equal(paths.length())
  let review = report.review_links(selected).unwrap()
  let (server, target) = ensure_registered(ws)
  let saved = server.call(@app.guided_setup, {
    project: Some(target.project),
    workspace: Some(target.workspace),
    action: ConfirmLinks(review),
  })
  @expect.expect(saved.links().length()).to_equal(paths.length())
}

///|
async fn association_fixture(ws : WorkspaceFixture) -> Unit {
  write_text(
    ws.root,
    "mission-control.toml",
    "[kb]\ndisable = [\"product-invalid-suite\"]\n",
  )
  write_text(
    ws.root,
    ".mission-control/dictionary/catalog.ttl",
    (
      #|@prefix mc: <urn:mc:vocab#> .
      #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
      #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      #|<urn:sample:collection> a owl:Class ; rdfs:label "Collection" ; rdfs:subClassOf mc:ProductSuite .
      #|<urn:sample:plugin> a owl:Class ; rdfs:label "Plugin" ; rdfs:subClassOf mc:Component .
      #|<urn:sample:tool> a owl:Class ; rdfs:label "Tool" ; rdfs:subClassOf mc:Product .
      #|
    ),
  )
  write_text(
    ws.root,
    "kb/index.md",
    "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n",
  )
  write_text(
    ws.root,
    "kb/suite.md",
    "---\ntype: Collection\ntitle: Group\nproducts: [/one.md, /two.md, /missing.md]\n---\n",
  )
  write_text(
    ws.root,
    "kb/plugin.md",
    "---\ntype: Plugin\ntitle: Plugin\nproduct: /suite.md\n---\n",
  )
  write_text(
    ws.root,
    "kb/one.md",
    "---\ntype: Product\ntitle: Same title\n---\n",
  )
  write_text(ws.root, "kb/two.md", "---\ntype: Tool\ntitle: Same title\n---\n")
  let status = association_status(ws)
  @expect.expect(status.project_complete()).to_be_false()
  let (server, target) = ensure_registered(ws)
  guard server.call(@app.list_products, target) is Available(studio) else {
    fail("No Studio catalog")
  }
  @expect.expect(
    studio.findings.iter().any(f => f.rule == "product-invalid-suite"),
  ).to_be_false()
}

///|
async fn check_associations(ws : WorkspaceFixture) -> Unit {
  let report = association_status(ws)
  let resolved = report.resolve_products(report.links().map(l => l.product))
  @expect.expect_all(s => {
    s.expect(report.project_complete()).to_be_true()
    s.expect(resolved.products.length()).to_equal(2)
    s.expect(resolved.paths.filter(p => p.problem is None).length()).to_equal(5)
    s
    .expect(
      resolved.paths
      .iter()
      .any(p => p.problem is Some(msg) && msg.contains("missing.md")),
    )
    .to_be_true()
    for item in resolved.products {
      let paths = report.linked_projects(item)
      s.expect(paths.length()).to_equal(1)
      if paths is [entry] && item.source is Some(source) {
        s
        .expect(entry.paths.length())
        .to_equal(if source.document == "/one.md" { 3 } else { 2 })
      }
    }
  })
}

///|
async fn remove_members(ws : WorkspaceFixture) -> Unit {
  save_associations(ws, ["/suite.md", "/plugin.md"])
  write_text(
    ws.root,
    "kb/suite.md",
    "---\ntype: Collection\ntitle: Group\nproducts: []\n---\n",
  )
}

///|
async fn check_reopened_associations(ws : WorkspaceFixture) -> Unit {
  let report = association_status(ws)
  @expect.expect_all(s => {
    s.expect(report.project_complete()).to_be_false()
    s.expect(report.links().length()).to_equal(2)
    for link in report.links() {
      s.expect(report.linked_projects(link.product).length()).to_equal(1)
    }
    for item in report.catalog {
      if item.name == "Same title" {
        s.expect(report.linked_projects(item).is_empty()).to_be_true()
      }
    }
  })
}

///|
async test "Project associations in Studio and setup" {
  run_products_feature("associations.feature")
}
