///|
test "setup submits all edits even if the next render has not run" {
  let draft = Setup::initial().draft
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    project: None,
    workspace: None,
    notice: None,
    catalog: [],
    discovery: "",
  }
  let catalog = draft.edit(Product("Observatory")).edit(Component("Lens"))
  guard catalog.submission(Catalog, report) is Product(product) else {
    fail("expected a product")
  }
  assert_eq(product.product.name, "Observatory")
  assert_eq(product.component, Some("Lens"))
  let linked = { ..report, data: { ..report.data, products: [product], }, }
  let owner = draft
    .edit(Name("Research"))
    .edit(Relationship("Owns this product"))
  guard owner.submission(People, linked) is Record(link) else {
    fail("expected an owner")
  }
  assert_eq(link.summary(), "Research owns Observatory")
}
