// Unit tests for `mission-control product` CLI flag parsing (Task 4.1).

///|
test "product list parses optional project and --include-archived" {
  let r1 = @request.Request::parse(Product(List), [][:])
  guard r1 is ProductList({ project: None, include_archived: false, .. }) else {
    fail("expected ProductList default")
  }
  let r2 = @request.Request::parse(
    Product(List),
    ["demo", "--include-archived", "--include-baseline", "--format", "jsonl"][:],
  )
  guard r2
    is ProductList(
      {
        project: Some("demo"),
        include_archived: true,
        include_baseline: true,
        instance: { format: Jsonl, .. },
      },
    ) else {
    fail("expected ProductList with --include-archived and --include-baseline")
  }
}

///|
test "product create parses required flags, defaults, and repeatable options" {
  let r = @request.Request::parse(
    Product(Create),
    [
      "--kind", "product", "--title", "Eventing Scala", "--bundle", "kb/eventing-scala",
      "--version", "0.1.0", "--versioning-strategy", "semver", "--lifecycle", "experimental",
      "--charter", "Event sourcing runtime.", "--attr", "x-build=sbt-2", "--tag",
      "scala",
    ][:],
  )
  guard r is ProductCreate(req) else { fail("expected ProductCreate") }
  assert_eq(req.kind, Product)
  assert_eq(req.title, "Eventing Scala")
  assert_eq(req.bundle_dir, "kb/eventing-scala")
  assert_eq(req.document_path, "/product.md")
  assert_eq(req.bootstrap_bundle, true)
  assert_eq(req.version, Some("0.1.0"))
  assert_eq(req.versioning_strategy, Some(SemVer))
  assert_eq(req.lifecycle, Some(Experimental))
  assert_eq(req.charter, Some("Event sourcing runtime."))
  assert_eq(req.attributes, [("x-build", "sbt-2")])
  assert_eq(req.tags, ["scala"])

  // Omitting --bundle defaults to canonical workspace bundle `kb` with subfolder paths.
  let r_default = @request.Request::parse(
    Product(Create),
    ["--kind", "suite", "--title", "Acme Suite"][:],
  )
  guard r_default is ProductCreate(req_def) else {
    fail("expected ProductCreate default")
  }
  assert_eq(req_def.bundle_dir, "kb")
  assert_eq(req_def.document_path, "/suites/acme-suite/suite.md")

  let r_prod_default = @request.Request::parse(
    Product(Create),
    ["--kind", "product", "--title", "Billing Platform"][:],
  )
  guard r_prod_default is ProductCreate(req_prod) else {
    fail("expected ProductCreate default product")
  }
  assert_eq(req_prod.bundle_dir, "kb")
  assert_eq(req_prod.document_path, "/products/billing-platform/product.md")
}

///|
test "product update parses sparse flags without requiring unrelated options" {
  let r = @request.Request::parse(
    Product(Update),
    [
      "--bundle", "kb/billing", "--path", "/product.md", "--version", "2.2.0", "--attr",
      "x-tier=core", "--remove-attr", "x-old", "--format", "jsonl",
    ][:],
  )
  guard r is ProductUpdate(req) else { fail("expected ProductUpdate") }
  assert_eq(req.bundle_label, "kb/billing")
  assert_eq(req.document_path, "/product.md")
  assert_eq(req.version, Some("2.2.0"))
  assert_eq(req.title, None)
  assert_eq(req.owner, None)
  assert_eq(req.attributes_set, [("x-tier", "core")])
  assert_eq(req.attributes_remove, ["x-old"])
  assert_eq(req.instance.format, Jsonl)
}

///|
test "product archive, restore, bin, trash, and purge enforce flags and --yes guard" {
  let r_arch = @request.Request::parse(
    Product(Archive),
    [
      "--bundle", "kb/billing", "--path", "/product.md", "--note", "Retired", "--children",
      "detach",
    ][:],
  )
  guard r_arch
    is ProductArchive(
      {
        bundle_label: "kb/billing",
        document_path: "/product.md",
        note: Some("Retired"),
        children: Detach,
        ..
      },
    ) else {
    fail("expected ProductArchive")
  }

  let r_res_trash = @request.Request::parse(
    Product(Restore),
    ["--trash-id", "01jf2k00000000000000000001"][:],
  )
  guard r_res_trash
    is ProductRestore(
      { target: FromTrash(entry_id="01jf2k00000000000000000001"), .. },
    ) else {
    fail("expected ProductRestore FromTrash")
  }

  let r_res_arch = @request.Request::parse(
    Product(Restore),
    ["--bundle", "kb/billing", "--path", "/product.md"][:],
  )
  guard r_res_arch
    is ProductRestore(
      {
        target: FromArchive(
          bundle_label="kb/billing",
          document_path="/product.md",
        ),
        ..
      },
    ) else {
    fail("expected ProductRestore FromArchive")
  }

  let r_bin = @request.Request::parse(
    Product(Bin),
    ["--bundle", "kb/spike", "--path", "/product.md", "--children", "cascade"][:],
  )
  guard r_bin is ProductBin({ children: Cascade, .. }) else {
    fail("expected ProductBin")
  }

  let r_trash = @request.Request::parse(Product(Trash), ["demo"][:])
  guard r_trash is ProductTrash({ project: Some("demo"), .. }) else {
    fail("expected ProductTrash")
  }

  // Purge WITHOUT --yes MUST raise UsageError (exit code 2)!
  let missing_yes : Result[@request.Request, @request.UsageError] = Ok(
    @request.Request::parse(Product(Purge), ["--all"][:]),
  ) catch {
    err => Err(err)
  }
  assert_eq(missing_yes, Err(Needs("--all", "--yes")))

  let r_purge = @request.Request::parse(Product(Purge), ["--all", "--yes"][:])
  guard r_purge is ProductPurge({ target: All, .. }) else {
    fail("expected ProductPurge All")
  }
}
