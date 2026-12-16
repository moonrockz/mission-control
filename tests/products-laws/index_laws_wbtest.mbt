///|
test "law: the planned entry resolves once to the raw product path" {
  let loaded : @server_core.LoadedWorkspaceProducts = {
    knowledge: @okf.Knowledge([]),
    bundles: [],
    label_map: {},
    access_map: {},
    file_paths: {},
    text_fingerprints: {},
    writable_bundles: [],
    disabled_rules: [],
    severity_overrides: [],
    policy_config: @server_core.parse_workspace_policy_config([]),
    problems: [],
    types: @types.TypeIndex::empty(),
  }
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let segment = dice.pick([
        "deep space", "cost%20", "#section", "(launch)", "火星", "a+b",
      ])
      let path = "/products/\{segment}/product-\{seeds.c}.md"
      let description = dice.pick([Some("A lunar outpost."), None])
      let draft = @app.setup_product_draft(
        "Moonbase",
        description,
        "kb",
        path,
        None,
      )
      let (preview, index) = @server_core.preview_product_draft_with_index(
        loaded,
        Create(draft),
      )
      guard preview is Available(markdown~, ..) && index is Some(text) else {
        fail("Expected product and index")
      }
      let bundle = @okf.load_bundle(
        @okf.DocumentSet::of_texts([
          ("index.md", text),
          (path[1:].to_owned(), markdown),
        ]),
      )
      let entries = bundle.index_entries_for(@okf.BundlePath(path))
      @expect.expect(entries.length()).to_equal(1)
      @expect.expect_all(s => {
        s.expect(entries[0].1.text).to_equal("Moonbase")
        s.expect(entries[0].1.description).to_equal(description)
        s
        .expect(entries[0].1.destination.has_prefix("products/"))
        .to_equal(true)
      })
    },
    count=60U,
    max_size=16U,
    seed=0x50524419UL,
  )
}
