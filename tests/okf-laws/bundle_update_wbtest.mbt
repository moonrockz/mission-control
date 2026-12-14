///|
test "Bundle::update reparses only modified document and matches load_bundle" {
  let initial_set = @okf.DocumentSet::of_texts([
    ("index.md", "---\nokf_version: \"0.3\"\ntitle: Test\n---\n# Test\n"),
    ("a.md", "---\ntype: Concept\ntitle: A\n---\n# A\n"),
    ("b.md", "---\ntype: Concept\ntitle: B\n---\n# B\n"),
    ("c.md", "---\ntype: Concept\ntitle: C\n---\n# C\n"),
    ("diagram.svg", "<svg/>"),
  ])
  let prior = @okf.load_bundle(initial_set)
  let next_set = initial_set.with_entry({
    path: @okf.StorePath("b.md"),
    content: @okf.FileContent::Text(
      "---\ntype: Concept\ntitle: B updated\n---\n# B updated\n",
    ),
  })
  let parsed : Array[String] = []
  let updated = prior.update(next_set, on_parse=path => {
    parsed.push(path.to_string())
  })
  let fresh = @okf.load_bundle(next_set)
  @expect.expect_all(s => {
    s.expect(parsed, label="parsed paths").to_equal(["b.md"])
    s.expect(updated, label="updated equals load_bundle").to_equal(fresh)
    s
    .expect(updated == prior, label="updated differs from prior")
    .to_equal(false)
  })
}

///|
test "Document and Bundle implement Eq and Debug" {
  let d1 = @okf.Document(
    @okf.BundlePath("a.md"),
    @okf.StorePath("a.md"),
    "---\ntype: Concept\n---\n# A\n",
  )
  let d2 = @okf.Document(
    @okf.BundlePath("a.md"),
    @okf.StorePath("a.md"),
    "---\ntype: Concept\n---\n# A\n",
  )
  let d3 = @okf.Document(
    @okf.BundlePath("a.md"),
    @okf.StorePath("a.md"),
    "---\ntype: Concept\n---\n# B\n",
  )
  @expect.expect_all(s => {
    s.expect(d1 == d2, label="same doc equal").to_equal(true)
    s.expect(d1 == d3, label="different doc unequal").to_equal(false)
    s
    .expect(@debug.to_string(d1).contains("a.md"), label="doc debug string")
    .to_equal(true)
  })
}
