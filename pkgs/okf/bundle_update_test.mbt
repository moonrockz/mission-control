///|
priv struct TestDeriveProfile {}

///|
impl @okf.Profile for TestDeriveProfile with fn name(_) {
  "test-derive"
}

///|
impl @okf.Profile for TestDeriveProfile with fn treats_as_asset(_, path) {
  path.name() == "raw.md"
}

///|
impl @okf.Profile for TestDeriveProfile with fn derive_metadata(_, doc) {
  if doc.path().name() == "derived.md" {
    Some(
      @okf.Fields([
        ("type", @okf.Value::Scalar("Note")),
        ("title", @okf.Value::Scalar("Derived Note")),
      ]),
    )
  } else {
    None
  }
}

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
test "Bundle::update handles added and removed documents and profiles" {
  let root = @okf.StoreDir("docs")
  let label = @okf.BundleLabel("team/docs")
  let options = @okf.Options::default().update(nested_logs=@okf.RootOnly)
  let profiles : Array[&@okf.Profile] = [
    TestDeriveProfile::{ } as &@okf.Profile,
  ]
  let initial_set = @okf.DocumentSet::of_texts([
    ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("docs/keep.md", "---\ntype: Concept\ntitle: Keep\n---\n"),
    ("docs/remove.md", "---\ntype: Concept\ntitle: Remove\n---\n"),
    ("docs/derived.md", "# No frontmatter\n"),
    ("docs/raw.md", "# Treated as asset\n"),
    ("docs/sub/log.md", "# Nested log\n"),
    ("docs/.hidden.md", "# Hidden\n"),
    ("outside.md", "# Outside root\n"),
  ])
  let prior = @okf.load_bundle(
    initial_set,
    root~,
    label~,
    options~,
    profiles=profiles[:],
  )
  let next_set = initial_set
    .without(@okf.StorePath("docs/remove.md"))
    .with_entry({
      path: @okf.StorePath("docs/added.md"),
      content: @okf.FileContent::Text(
        "---\ntype: Concept\ntitle: Added\n---\n# Added\n",
      ),
    })
  let parsed : Array[String] = []
  let updated = prior.update(next_set, profiles=profiles[:], on_parse=path => {
    parsed.push(path.to_string())
  })
  let fresh = @okf.load_bundle(
    next_set,
    root~,
    label~,
    options~,
    profiles=profiles[:],
  )
  @expect.expect_all(s => {
    s.expect(parsed, label="parsed paths").to_equal(["docs/added.md"])
    s.expect(updated, label="updated equals fresh").to_equal(fresh)
    s
    .expect(updated.document(@okf.BundlePath("remove.md")), label="removed doc")
    .to_equal(None)
    s
    .expect(
      updated.document(@okf.BundlePath("derived.md")).map(d => d.is_derived()),
      label="derived doc kept",
    )
    .to_equal(Some(true))
    s
    .expect(updated.assets().map(p => p.to_string()), label="profile asset")
    .to_equal(["/raw.md"])
    s
    .expect(
      updated.ignored_logs().map(p => p.to_string()),
      label="ignored nested log",
    )
    .to_equal(["/sub/log.md"])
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
