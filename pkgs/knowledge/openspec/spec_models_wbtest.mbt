///|
/// The view and the text of a main spec with one requirement that has the name
/// `name`, at the path of the capability `okf/documents`.
fn kept_model_inputs(
  name : String,
  dialects : Array[&@ears.Dialect],
) -> (@view.ResourceView, @text.DocumentText) raise {
  let content = "# Spec\n\n## Requirements\n\n### Requirement: \{name}\nThe library SHALL read the file.\n\n#### Scenario: Read\n- **WHEN** a file is there\n- **THEN** the library reads it\n"
  let doc = @okf.Document(
    @okf.BundlePath("/specs/okf/documents/spec.md"),
    @okf.StorePath("openspec/specs/okf/documents/spec.md"),
    content,
  )
  let doc = match derived_fields(doc) {
    Some(fields) => doc.with_derived(fields)
    None => doc
  }
  standalone_view_and_text(doc, dialects[:])
}

///|
fn requirement_names(model : SpecModel) -> Array[String] {
  model.requirements.iter().map(r => r.name.to_string()).collect()
}

///|
test "the kept spec models give the model of a new projection for each view, text and capability" {
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let models = SpecModels(dialects)
  let documents = CapabilityPath("okf/documents")
  let bundles = CapabilityPath("okf/bundles")
  let (first_view, first_text) = kept_model_inputs("First name", dialects)
  let (second_view, second_text) = kept_model_inputs("Second name", dialects)
  let first = models.of_view(first_view, first_text, capability=documents)
  @expect.expect_all(s => {
    s
    .expect(first)
    .to_equal(
      SpecModel::of_view(
        first_view,
        first_text,
        capability=documents,
        dialects=dialects[:],
      ),
    )
    s.expect(requirement_names(first)).to_equal(["First name"])
    // The same inputs give the kept model, not a new projection.
    s
    .expect(
      physical_equal(
        models.of_view(first_view, first_text, capability=documents),
        first,
      ),
    )
    .to_equal(true)
    // A different text of the same file gives its own model.
    let second = models.of_view(second_view, second_text, capability=documents)
    s.expect(requirement_names(second)).to_equal(["Second name"])
    s
    .expect(second)
    .to_equal(
      SpecModel::of_view(
        second_view,
        second_text,
        capability=documents,
        dialects=dialects[:],
      ),
    )
    // A different capability gives its own model.
    s
    .expect(
      models.of_view(second_view, second_text, capability=bundles).capability,
    )
    .to_equal(bundles)
    // No capability gives the capability of the file.
    s
    .expect(models.of_view(second_view, second_text))
    .to_equal(
      SpecModel::of_view(second_view, second_text, dialects=dialects[:]),
    )
    // The model of the first text is still correct after the other ones.
    s
    .expect(models.of_view(first_view, first_text, capability=documents))
    .to_equal(first)
  })
}

///|
test "the kept spec models keep a fixed number of models for one document" {
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let models = SpecModels(dialects)
  let documents = CapabilityPath("okf/documents")
  @expect.expect_all(s => {
    for index in 0..<(kept_models_per_document + 3) {
      let name = "Name \{index}"
      let (view, text) = kept_model_inputs(name, dialects)
      s
      .expect(
        requirement_names(models.of_view(view, text, capability=documents)),
      )
      .to_equal([name])
    }
    // All the views are of one document, so the models have one path.
    s
    .expect(models.kept.values().map(kept => kept.length()).collect())
    .to_equal([kept_models_per_document])
  })
}

///|
test "the kept standalone views reuse equal documents, bound entries, and defer to context views" {
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let models = SpecModels(dialects)
  let make_raw_doc = (name : String) => {
    let content = "# Spec\n\n## Requirements\n\n### Requirement: \{name}\nThe library SHALL read the file.\n"
    @okf.Document(
      @okf.BundlePath("/specs/okf/documents/spec.md"),
      @okf.StorePath("openspec/specs/okf/documents/spec.md"),
      content,
    )
  }
  let make_doc = (name : String) => {
    let raw = make_raw_doc(name)
    match derived_fields(raw) {
      Some(fields) => raw.with_derived(fields)
      None => raw
    }
  }
  let doc1 = make_doc("First")
  let doc1_copy = make_doc("First")
  let doc1_raw = make_raw_doc("First")
  let doc2 = make_doc("Second")
  let bundle = @knowledge.load_bundle(
    @okf.DocumentSet([
      @okf.FileEntry::{ path: doc1.store_path(), content: Text(doc1.text()), },
    ]),
    root=@okf.StoreDir("openspec"),
    profiles=[OpenSpecProfile()],
  )
  let knowledge = @okf.Knowledge([bundle])
  let captured : Ref[@knowledge.ValidationContext?] = { val: None, }
  let capture_rule = @knowledge.Rule(
    @knowledge.RuleName("capture-context"),
    Info,
    ctx => {
      captured.val = Some(ctx)
      []
    },
  )
  ignore(
    @knowledge.validate(
      knowledge,
      [@knowledge.RuleSet("test", [capture_rule])],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
    ),
  )
  guard captured.val is Some(ctx_no_views) else {
    fail("validate did not invoke capture rule")
  }
  let (expected_v1, expected_t1) = standalone_view_and_text(doc1, dialects[:])
  let (v1_first, t1_first) = models.view_and_text_of(ctx_no_views, bundle, doc1)
  let (v1_second, t1_second) = models.view_and_text_of(
    ctx_no_views, bundle, doc1_copy,
  )
  let (v1_raw, _) = models.view_and_text_of(ctx_no_views, bundle, doc1_raw)
  let (v2, _) = models.view_and_text_of(ctx_no_views, bundle, doc2)
  let ctx_with_views = ctx_no_views.with_views((_, _) => v2)
  let (v_from_ctx, _) = models.view_and_text_of(ctx_with_views, bundle, doc1)
  @expect.expect_all(s => {
    s.expect(v1_first).to_equal(expected_v1)
    s.expect(t1_first).to_equal(expected_t1)
    // A freshly constructed equal Document hits the cache.
    s.expect(physical_equal(v1_second, v1_first)).to_equal(true)
    s.expect(physical_equal(t1_second, t1_first)).to_equal(true)
    // Same path and text with different derived metadata misses the cache.
    s.expect(physical_equal(v1_raw, v1_first)).to_equal(false)
    s.expect(v1_raw != v1_first).to_equal(true)
    s.expect(v2 != v1_first).to_equal(true)
    // Context views win over cached standalone views.
    s.expect(physical_equal(v_from_ctx, v2)).to_equal(true)
    for index in 0..<(kept_models_per_document + 2) {
      let _ = models.view_and_text_of(
        ctx_no_views,
        bundle,
        make_doc("Extra \{index}"),
      )
    }
    s
    .expect(
      models.standalone_views
      .values()
      .map(entries => entries.length())
      .collect(),
    )
    .to_equal([kept_models_per_document])
  })
}
