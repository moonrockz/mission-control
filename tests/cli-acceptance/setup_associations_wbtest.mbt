///|
fn SetupFixture::live_catalog(self : SetupFixture) -> Unit {
  let report = self.offer.report
  let nodes = report.catalog.map(item => @app.AssociationNode::{
    item,
    kind: Product,
    targets: [],
    problems: [],
    revision: "current",
  })
  self.offer = {
    ..self.offer,
    report: { ..report, associations: { ..report.associations, nodes, }, },
  }
}

///|
fn SetupFixture::linked_catalog(self : SetupFixture) -> Unit {
  self.live_catalog()
  let report = self.offer.report
  let product = report.associations.nodes[0]
  let info = report.overviews[0]
  let suite = {
    ..product,
    kind: Suite,
    item: {
      name: "Studio",
      source: Some({ ..info.source, document: "/suite.md", }),
    },
    targets: [product.item],
  }
  let editor = {
    ..product,
    kind: Component,
    item: {
      name: "Editor",
      source: Some({ ..info.source, document: "/component.md", }),
    },
    targets: [suite.item],
  }
  self.offer = {
    ..self.offer,
    picks: ["product-1", "product-2"],
    report: {
      ..report,
      data: { ..report.data, persona: Some("architect"), },
      associations: { ..report.associations, nodes: [product, suite, editor], },
      catalog: [product.item, suite.item, editor.item],
      overviews: [
        info,
        { ..info, source: suite.item.source.unwrap(), },
        { ..info, source: editor.item.source.unwrap(), },
      ],
    },
  }
}

///|
async test "Project setup · search and kind filters preserve selections until explicit review" {
  let f = SetupFixture()
  f.linked_catalog()
  let report = f.offer.report
  let draft = ["3", "9", "6", "4", "8", "5", "moon", "6", "2", "8", "1"]
  f.run([..draft, "n", ""])
  @expect.expect(f.actions).to_equal([])
  f.run([..draft, "y"])
  @expect.expect_all(s => {
    s
    .expect(f.actions)
    .to_equal([
      ConfirmLinks(
        report
        .review_links([report.catalog[1], report.catalog[2], report.catalog[0]])
        .unwrap(),
      ),
    ])
    s.expect(f.output.contains("Direct links · 3")).to_be_true()
    s.expect(f.output.contains("Products · 1")).to_be_true()
    s.expect(f.output.contains("Project setup · Complete")).to_be_true()
    s
    .expect(
      f.output.contains(
        report.resolve_products([report.catalog[2]]).paths[0].label(),
      ),
    )
    .to_be_true()
    s.expect(f.requests).to_equal([])
  })
  f.run(["3", "8", "9", "10", "1", "y"])
  @expect.expect(f.offer.report.links().length()).to_equal(0)
  @expect.expect(f.output.contains("Project setup · Incomplete")).to_be_true()
}

///|
async test "Assist setup · accepted Studio suggestions reach one editable review without an implicit write" {
  let f = SetupFixture()
  f.linked_catalog()
  let report = f.offer.report
  let answers = ["9", "1", "1", "3", "3", "4", "3", "1", "1", "1"]
  f.run(answers)
  @expect.expect(f.actions).to_equal([])
  f.run([..answers, "y"])
  @expect.expect_all(s => {
    s.expect(f.output.contains("Select a suggestion")).to_be_true()
    s.expect(f.output.contains("kb/suite.md")).to_be_true()
    s.expect(f.output.contains("kb/component.md")).to_be_true()
    s
    .expect(f.actions)
    .to_equal([
      ConfirmLinks(
        report.review_links([report.catalog[1], report.catalog[2]]).unwrap(),
      ),
    ])
  })
}

///|
async test "Project setup · refusing a stale review keeps selections through a Studio rename" {
  let f = SetupFixture()
  f.linked_catalog()
  let prior = f.offer.report.associations
  let document = prior.nodes[0]
  let renamed = {
    ..document,
    item: { ..document.item, name: "New name", },
    revision: "updated",
  }
  let suite = { ..prior.nodes[1], targets: [renamed.item], }
  f.concurrent_catalog = Some({
    ..prior,
    nodes: [renamed, suite, prior.nodes[2]],
  })
  f.run(["3", "8", "9", "1", "y", "7", "1", "y"])
  @expect.expect_all(s => {
    s.expect(f.output.contains("The catalog changed")).to_be_true()
    s.expect(f.output.contains("[x] Product · New name")).to_be_true()
    s.expect(f.actions.length()).to_equal(1)
    s
    .expect(f.offer.report.links().map(l => l.product))
    .to_equal([renamed.item, suite.item])
    s.expect(f.requests).to_equal([])
  })
}
