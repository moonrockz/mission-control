///|
priv struct TestDeriveProfile {}

///|
impl @knowledge.Profile for TestDeriveProfile with fn name(_) {
  "test-derive"
}

///|
impl @knowledge.Profile for TestDeriveProfile with fn treats_as_asset(_, path) {
  path.name() == "raw.md"
}

///|
impl @knowledge.Profile for TestDeriveProfile with fn derive_metadata(_, doc) {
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
test "Bundle::update handles added and removed documents and profiles" {
  let root = @okf.StoreDir("docs")
  let label = @okf.BundleLabel("team/docs")
  let options = @okf.Options::default().update(nested_logs=@okf.RootOnly)
  let profiles : Array[&@knowledge.Profile] = [
    TestDeriveProfile::{ } as &@knowledge.Profile,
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
  let prior = @knowledge.load_bundle(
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
  let updated = @knowledge.update_bundle(
    prior,
    next_set,
    profiles=profiles[:],
    on_parse=path => parsed.push(path.to_string()),
  )
  let fresh = @knowledge.load_bundle(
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
test "a changed document without frontmatter derives metadata again" {
  let profiles : Array[&@knowledge.Profile] = [TestDeriveProfile::{ }]
  let original = @okf.DocumentSet::of_texts([
    ("derived.md", "# First draft\n"),
    ("keep.md", "---\ntype: Note\n---\n"),
  ])
  let bundle = @knowledge.load_bundle(original, profiles=profiles[:])
  let changed = original.with_entry({
    path: @okf.StorePath("derived.md"),
    content: Text("# New draft\n"),
  })
  let parsed = []
  let updated = @knowledge.update_bundle(
    bundle,
    changed,
    profiles=profiles[:],
    on_parse=path => parsed.push(path.to_string()),
  )
  let fresh = @knowledge.load_bundle(changed, profiles=profiles[:])
  let doc = updated.document(@okf.BundlePath("derived.md")).unwrap()
  @expect.expect_all(s => {
    s.expect(parsed, label="parsed paths").to_equal(["derived.md"])
    s.expect(doc.is_derived(), label="derived again").to_equal(true)
    s.expect(updated, label="matches a fresh load").to_equal(fresh)
  })
}
