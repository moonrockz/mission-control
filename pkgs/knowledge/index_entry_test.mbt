///|
test "a description made of a dash stays present in the index" {
  for text in ["-", "—"] {
    let entry = @okf.index_entry_markdown(
      "Moonbase",
      @okf.BundlePath::root_index(),
      @okf.BundlePath("/product.md"),
      FileDirectory,
      Some(text),
    )
    let description = @okf.parse_index_entry(entry).unwrap().description.unwrap()
    @expect.expect(@okf.normalize_description(description)).to_equal(text)
  }
}

///|
test "the suggested entry resolves from the named index without description drift" {
  let product = "---\ntype: Product\ntitle: Moonbase\ndescription: |\n  Plan a\n  mission.\n---\n"
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let cases : Array[(String, String, @okf.LinkBase, String)] = [
    (
      "index.md",
      "products/moonbase/product.md",
      FileDirectory,
      "products/moonbase/product.md",
    ),
    (
      "products/index.md",
      "products/moon base (v1)/product.md",
      FileDirectory,
      "moon%20base%20%28v1%29/product.md",
    ),
    (
      "kb/notes/index.md",
      "kb/products/100%20.md",
      FileDirectory,
      "../products/100%2520.md",
    ),
    (
      "products/index.md",
      "products/product.md",
      BundleRoot,
      "products/product.md",
    ),
  ]
  for (index, path, base, destination) in cases {
    let options = @okf.Options::default().update(link_base=base)
    let validate = (body : String) => {
      let set = @okf.DocumentSet::of_texts([(index, body), (path, product)])
      let bundle = @okf.load_bundle(set, options~)
      @knowledge.validate(
        @okf.Knowledge([bundle]),
        [@knowledge.advisory()],
        clock,
      )
    }
    let prose = "See [Moonbase](\{destination}).\n\n"
    let before = validate(prose)
    let finding = before
      .findings()
      .iter()
      .find_first(f => f.rule.to_string() == "concept-not-indexed")
      .unwrap()
    let hint = finding.hint.unwrap()
    let bullet = hint.split("\n").last().unwrap().to_owned()
    let after = validate(prose + bullet + "\n")
    @expect.expect_all(s => {
      s.expect(finding.severity).to_equal(Warning)
      s.expect(finding.subject.path_text()).to_equal(Some("/" + path))
      s.expect(hint.contains("`/\{index}`")).to_equal(true)
      s
      .expect(bullet)
      .to_equal("* [Moonbase](\{destination}) - Plan a mission.")
      for
        rule in [
          "concept-not-indexed", "index-description-drift", "link-broken",
        ] {
        s
        .expect(
          after.findings().iter().any(f => f.rule.to_string() == rule),
          label="\{rule} after adding \{bullet} to \{index}",
        )
        .to_equal(false)
      }
    })
  }
}
